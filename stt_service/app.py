"""
Smart Student AI — realtime STT worker.

Hosts tarteel-ai/whisper-base-ar-quran behind the tiny protocol the PHP
router (site_smart/stt.php) and the Flutter app speak:

    POST /stt   raw float32 PCM (16 kHz mono, little-endian)
                headers: X-Sample-Rate: 16000, X-Audio-Format: pcm_f32
    POST /stt   multipart/form-data  file=<wav|mp3|ogg|webm>
    POST /stt   {"audio_base64": "...", "format": "pcm_f32|pcm_s16|wav",
                 "sample_rate": 16000}
    GET  /health
    GET  /        (browser demo with live VAD, ported from the original app.py)

The model is loaded once at boot; inference is serialised with a lock because
a single Whisper pipeline is not thread-safe.
"""

import base64
import io
import json
import os
import subprocess
import tempfile
import threading
import time

import numpy as np
from flask import Flask, jsonify, request, Response

MODEL_ID = os.environ.get("STT_MODEL", "tarteel-ai/whisper-base-ar-quran")
TOKEN = os.environ.get("STT_TOKEN", "").strip()
MAX_BYTES = int(os.environ.get("STT_MAX_BYTES", str(6 * 1024 * 1024)))
MAX_SECONDS = float(os.environ.get("STT_MAX_SECONDS", "30"))
TARGET_RATE = 16000
STARTED = time.time()

app = Flask(__name__)
app.config["MAX_CONTENT_LENGTH"] = MAX_BYTES + 2 * 1024 * 1024
_lock = threading.Lock()
_pipe = None
_load_error = None


def _load_model():
    """Load the Whisper pipeline in the background so /health answers early."""
    global _pipe, _load_error
    try:
        import torch
        from transformers import pipeline

        device = 0 if torch.cuda.is_available() else -1
        _pipe = pipeline(
            "automatic-speech-recognition",
            model=MODEL_ID,
            device=device,
        )
        app.logger.info("Loaded %s (device=%s)", MODEL_ID, device)
    except Exception as exc:  # pragma: no cover - depends on the host
        _load_error = f"{type(exc).__name__}: {exc}"
        app.logger.exception("Model load failed")


threading.Thread(target=_load_model, daemon=True).start()


def _cors(resp: Response | None = None) -> Response:
    resp = resp or Response()
    resp.headers["Access-Control-Allow-Origin"] = "*"
    resp.headers["Access-Control-Allow-Headers"] = (
        "Content-Type, Authorization, X-Sample-Rate, X-Audio-Format, X-Language"
    )
    resp.headers["Access-Control-Allow-Methods"] = "GET, POST, OPTIONS"
    return resp


@app.after_request
def _after(resp: Response) -> Response:
    return _cors(resp)


@app.route("/stt", methods=["OPTIONS"])
def options():
    return ("", 204)


def _authorized() -> bool:
    if not TOKEN:
        # Refuse to run open by default; explicit opt-in for local dev only.
        return os.environ.get("STT_ALLOW_UNAUTH", "0") == "1"
    header = request.headers.get("Authorization", "")
    return header == f"Bearer {TOKEN}"


def _decode_file(data: bytes):
    """Decode any audio container to mono float32 @ 16 kHz."""
    try:
        import soundfile as sf

        audio, rate = sf.read(io.BytesIO(data), dtype="float32", always_2d=False)
    except Exception:
        audio, rate = _decode_with_ffmpeg(data)
    if audio is None:
        return None, None
    if getattr(audio, "ndim", 1) > 1:
        audio = audio.mean(axis=1)
    return _resample(np.asarray(audio, dtype=np.float32), int(rate))


def _decode_with_ffmpeg(data: bytes):
    with tempfile.NamedTemporaryFile(suffix=".bin", delete=False) as tmp:
        tmp.write(data)
        path = tmp.name
    try:
        proc = subprocess.run(
            [
                "ffmpeg", "-nostdin", "-v", "error", "-i", path,
                "-f", "f32le", "-ac", "1", "-ar", str(TARGET_RATE), "-",
            ],
            capture_output=True,
            check=True,
        )
        return np.frombuffer(proc.stdout, dtype=np.float32).copy(), TARGET_RATE
    except Exception:
        return None, None
    finally:
        try:
            os.unlink(path)
        except OSError:
            pass


def _resample(audio: np.ndarray, rate: int):
    if rate == TARGET_RATE or audio.size == 0:
        return audio, rate
    try:
        import librosa

        return librosa.resample(audio, orig_sr=rate, target_sr=TARGET_RATE), TARGET_RATE
    except Exception:
        # Linear fallback: good enough for speech segments.
        n = int(round(audio.size * TARGET_RATE / rate))
        if n <= 0:
            return np.zeros(0, dtype=np.float32), TARGET_RATE
        idx = np.linspace(0, audio.size - 1, n)
        return np.interp(idx, np.arange(audio.size), audio).astype(np.float32), TARGET_RATE


def _parse_request():
    """Return (audio float32 mono, sample_rate, language) or raise ValueError."""
    ctype = (request.content_type or "").lower()
    language = (request.headers.get("X-Language") or request.form.get("language") or "ar")[:2].lower()
    if language not in ("ar", "en", "fr"):
        language = "ar"

    if "multipart/form-data" in ctype:
        f = request.files.get("file") or request.files.get("audio")
        if f is None:
            raise ValueError('missing file field "file"')
        data = f.read(MAX_BYTES + 1)
        if not data or len(data) > MAX_BYTES:
            raise ValueError("empty or oversized audio")
        audio, rate = _decode_file(data)
        if audio is None:
            raise ValueError("could not decode audio")
        return audio, rate, language

    if "application/json" in ctype:
        payload = request.get_json(silent=True) or {}
        b64 = str(payload.get("audio_base64") or "")
        if not b64:
            raise ValueError("missing audio_base64")
        try:
            data = base64.b64decode(b64, validate=True)
        except Exception as exc:
            raise ValueError("invalid audio_base64") from exc
        if not data or len(data) > MAX_BYTES:
            raise ValueError("empty or oversized audio")
        fmt = str(payload.get("format") or "wav").lower()
        rate = int(payload.get("sample_rate") or TARGET_RATE)
        if fmt == "pcm_f32":
            return np.frombuffer(data, dtype="<f4").astype(np.float32), rate, language
        if fmt == "pcm_s16":
            return np.frombuffer(data, dtype="<i2").astype(np.float32) / 32768.0, rate, language
        audio, rate = _decode_file(data)
        if audio is None:
            raise ValueError("could not decode audio")
        return audio, rate, language

    data = request.get_data(cache=False)
    if not data or len(data) > MAX_BYTES:
        raise ValueError("empty or oversized audio")
    fmt = (request.headers.get("X-Audio-Format") or "pcm_f32").lower()
    rate = int(request.headers.get("X-Sample-Rate") or TARGET_RATE)
    if fmt == "pcm_s16":
        return np.frombuffer(data, dtype="<i2").astype(np.float32) / 32768.0, rate, language
    if fmt in ("wav", "audio"):
        audio, rate = _decode_file(data)
        if audio is None:
            raise ValueError("could not decode audio")
        return audio, rate, language
    return np.frombuffer(data, dtype="<f4").astype(np.float32), rate, language


def _transcribe(audio: np.ndarray, language: str) -> str:
    if _pipe is None:
        raise RuntimeError(_load_error or "model is still loading")
    audio = np.ascontiguousarray(audio, dtype=np.float32)
    if audio.size == 0:
        return ""
    peak = float(np.max(np.abs(audio)))
    if peak < 0.005:
        return ""
    kwargs = {}
    if language in ("ar", "en", "fr"):
        kwargs["language"] = language
        kwargs["task"] = "transcribe"
    with _lock:
        result = _pipe(
            {"raw": audio, "sampling_rate": TARGET_RATE},
            generate_kwargs=kwargs,
        )
    if isinstance(result, dict):
        return str(result.get("text", "")).strip()
    if isinstance(result, list) and result:
        return str(result[0].get("text", "")).strip()
    return ""


@app.route("/stt", methods=["POST"])
def stt():
    if not _authorized():
        return jsonify(ok=False, error={"message": "unauthorized"}), 401
    t0 = time.time()
    try:
        audio, rate, language = _parse_request()
    except ValueError as exc:
        return jsonify(ok=False, error={"message": str(exc)}), 400
    audio, _ = _resample(audio, rate)
    seconds = audio.size / TARGET_RATE
    if seconds > MAX_SECONDS + 1:
        return jsonify(ok=False, error={"message": f"audio too long (max {MAX_SECONDS:g}s)"}), 413
    if seconds < 0.2:
        return jsonify(ok=True, text="", no_speech=True, reason="too_short")
    try:
        text = _transcribe(audio, language)
    except Exception as exc:
        return jsonify(ok=False, error={"message": str(exc)}), 503
    return jsonify(
        ok=True,
        text=text,
        model=MODEL_ID,
        language=language,
        duration_s=round(seconds, 2),
        latency_ms=int((time.time() - t0) * 1000),
        no_speech=text == "",
    )


@app.route("/health", methods=["GET"])
def health():
    state = "ok" if _pipe is not None else ("error" if _load_error else "loading")
    return jsonify(
        status=state,
        model=MODEL_ID,
        error=_load_error,
        uptime_s=int(time.time() - STARTED),
    )


DEMO = """<!doctype html><html lang="ar" dir="rtl"><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>Smart STT · Tarteel Whisper</title>
<style>
 body{font-family:system-ui,sans-serif;background:#EAF1FB;color:#14213D;margin:0;padding:24px}
 .card{max-width:760px;margin:auto;background:#fff;border:2px solid #14213D;border-radius:16px;
       box-shadow:6px 6px 0 #FFE45C;padding:20px}
 h1{font-size:20px;margin:0 0 4px} p{color:#4A5878;margin:4px 0 16px}
 button{background:#2456C9;color:#fff;border:2px solid #14213D;border-radius:12px;
        padding:10px 18px;font-size:15px;cursor:pointer}
 button.stop{background:#E0493F} #out{white-space:pre-wrap;min-height:90px;margin-top:16px;
        background:#F7FAFF;border:1.5px solid #D5E3F6;border-radius:12px;padding:12px}
 #meter{height:8px;background:#D5E3F6;border-radius:4px;overflow:hidden;margin-top:12px}
 #meter i{display:block;height:100%;width:0;background:#177A4C}
</style>
<div class="card">
 <h1>Realtime Arabic STT</h1>
 <p>Tarteel Whisper base AR-Quran · silence detection cuts every phrase.</p>
 <button id="go">Start</button> <span id="st"></span>
 <div id="meter"><i></i></div>
 <div id="out"></div>
</div>
<script>
let ctx, proc, src, on=false, buf=[], quiet=0, voiced=false, sent=0;
const out=document.getElementById('out'), st=document.getElementById('st');
document.getElementById('go').onclick=async()=>{
  if(on){on=false; proc&&proc.disconnect(); src&&src.disconnect(); ctx&&ctx.close();
    document.getElementById('go').textContent='Start'; st.textContent='stopped'; return;}
  ctx=new AudioContext({sampleRate:16000}); await ctx.resume();
  const stream=await navigator.mediaDevices.getUserMedia({audio:true});
  src=ctx.createMediaStreamSource(stream);
  proc=ctx.createScriptProcessor(4096,1,1);
  proc.onaudioprocess=e=>{
    if(!on) return;
    const d=e.inputBuffer.getChannelData(0);
    let sum=0; for(let i=0;i<d.length;i++) sum+=d[i]*d[i];
    const rms=Math.sqrt(sum/d.length);
    document.querySelector('#meter i').style.width=Math.min(100,rms*400)+'%';
    if(rms>0.01){ voiced=true; quiet=0; }
    else if(voiced){ quiet+=d.length; }
    if(!voiced) return;
    buf.push(new Float32Array(d));
    const total=buf.reduce((n,a)=>n+a.length,0);
    if(quiet>12000 || total>16000*15){ cut(); }
  };
  src.connect(proc); proc.connect(ctx.destination);
  on=true; document.getElementById('go').textContent='Stop';
  document.getElementById('go').className='stop'; st.textContent='listening…';
};
async function cut(){
  const total=buf.reduce((n,a)=>n+a.length,0);
  if(!total){ return; }
  const all=new Float32Array(total); let o=0;
  for(const a of buf){ all.set(a,o); o+=a.length; }
  buf=[]; quiet=0; voiced=false;
  const body=total>8000?all.slice(8000):all;
  st.textContent='transcribing…';
  try{
    const r=await fetch('/stt',{method:'POST',body:body,
      headers:{'Content-Type':'application/octet-stream','X-Audio-Format':'pcm_f32','X-Sample-Rate':'16000'}});
    const j=await r.json();
    if(j.text){ out.textContent+=(out.textContent?' ':'')+j.text; }
    st.textContent=j.error?('error: '+j.error.message):'listening…';
  }catch(err){ st.textContent='error: '+err; }
}
</script></html>"""


@app.route("/", methods=["GET"])
def index():
    return Response(DEMO, mimetype="text/html")


if __name__ == "__main__":
    app.run(host="0.0.0.0", port=int(os.environ.get("PORT", "8000")), threaded=True)
