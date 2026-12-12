"""Tarteel Realtime — Kaggle T4 x2 Whisper streaming server.

Browser --PCM16/16kHz--> WebSocket --> VAD --> rolling-window Whisper --> partial/final JSON.

Designed to run inside a Kaggle notebook with GPU T4 x2 and a free
cloudflared quick tunnel. On boot it publishes its wss:// URL to
https://tarteel.chrif.net/api/tunnel.php so the static site picks it up.
"""
from __future__ import annotations

import asyncio
import json
import os
import re
import secrets
import subprocess
import sys
import traceback
import threading
import time
import urllib.request
from collections import deque
from pathlib import Path

import numpy as np
from fastapi import FastAPI, WebSocket
from fastapi.responses import JSONResponse

MODEL_ID = os.environ.get("STT_MODEL", "tarteel-ai/whisper-base-ar-quran")
PORT = int(os.environ.get("STT_PORT", "8000"))
HOST = os.environ.get("STT_HOST", "0.0.0.0")
SR = 16000
WS_KEY = os.environ.get("STT_KEY") or secrets.token_urlsafe(18)
PUBLISH_URL = os.environ.get("TARTEEL_PUBLISH_URL", "https://tarteel.chrif.net/api/tunnel.php")
PUBLISH_TOKEN = os.environ.get("TARTEEL_PUBLISH_TOKEN", "").strip()
CLOUDFLARED_BIN = os.environ.get("CLOUDFLARED_BIN", "/tmp/cloudflared")
CLOUDFLARED_PROTOCOL = os.environ.get("CLOUDFLARED_PROTOCOL", "http2")
CLOUDFLARED_ORIGIN = os.environ.get("CLOUDFLARED_ORIGIN", "")

# Streaming / VAD tuning
PRE_ROLL_S = 0.45
MAX_SEGMENT_S = 15.0
PARTIAL_WINDOW_S = 12.0
MIN_PARTIAL_S = 2.0
PARTIAL_EVERY_S = 0.80
FINAL_SILENCE_S = 0.35
MIN_SPEECH_S = 0.45
MIN_RMS = 0.0045


def log(*a):
    print(time.strftime("%H:%M:%S"), *a, flush=True)


class Worker:
    """One Whisper pipeline bound to one GPU (serialised, not thread-safe)."""

    def __init__(self, device: int):
        import torch
        from transformers import AutoModelForSpeechSeq2Seq, AutoProcessor

        try:
            torch.set_num_threads(int(os.environ.get("STT_TORCH_THREADS", "1")))
            torch.set_num_interop_threads(1)
        except Exception:
            pass

        self.device = device
        self.torch = torch
        self.lock = threading.Lock()
        self.processor = AutoProcessor.from_pretrained(MODEL_ID)
        self.model = AutoModelForSpeechSeq2Seq.from_pretrained(
            MODEL_ID,
            torch_dtype=torch.float16 if device >= 0 else torch.float32,
        )
        if device >= 0:
            self.model = self.model.to(f"cuda:{device}")
        self.model.eval()
        self.dtype = torch.float16 if device >= 0 else torch.float32
        self.name = f"cuda:{device}" if device >= 0 else "cpu"
        log(f"worker ready on {self.name}")

    def transcribe(self, audio: np.ndarray) -> tuple[str, float, float]:
        t0 = time.perf_counter()
        with self.lock:
            inputs = self.processor(audio, sampling_rate=SR, return_tensors="pt")
            feats = inputs.input_features.to(self.device, dtype=self.dtype) if self.device >= 0 \
                else inputs.input_features
            with self.torch.inference_mode():
                ids = self.model.generate(
                    feats,
                    max_new_tokens=180,
                    num_beams=1,
                    do_sample=False,
                )
            text = self.processor.batch_decode(ids, skip_special_tokens=True)[0]
            text = re.sub(r"<\|[^|]*\|>", "", text).strip()
        dt = time.perf_counter() - t0
        dur = max(len(audio) / SR, 1e-6)
        return text, dt, dt / dur


class FasterWorker:
    """CPU engine using faster-whisper (CTranslate2 int8) — very low latency."""

    def __init__(self, model_dir: str):
        from faster_whisper import WhisperModel

        self.lock = threading.Lock()
        self.name = "cpu-ct2"
        self.model = WhisperModel(
            model_dir, device="cpu", compute_type="int8",
            cpu_threads=int(os.environ.get("STT_CT2_THREADS", "4")), num_workers=1,
        )
        log("faster-whisper ready on cpu (ct2 int8)")

    def transcribe(self, audio: np.ndarray) -> tuple[str, float, float]:
        t0 = time.perf_counter()
        with self.lock:
            segments, _info = self.model.transcribe(
                audio, language="ar", beam_size=1, best_of=1,
                without_timestamps=True, condition_on_previous_text=True,
                vad_filter=False,
            )
            text = "".join(seg.text for seg in segments)
        text = re.sub(r"\s+", " ", text).strip()
        dt = time.perf_counter() - t0
        dur = max(len(audio) / SR, 1e-6)
        return text, dt, dt / dur


class Pool:
    def __init__(self, workers: list[Worker]):
        self.workers = workers
        self.i = 0
        self.lock = threading.Lock()

    def next(self) -> Worker:
        with self.lock:
            w = self.workers[self.i % len(self.workers)]
            self.i += 1
            return w

    @property
    def summary(self) -> str:
        if not self.workers:
            return "CPU"
        names = [w.name.replace("cuda:", "T4:") for w in self.workers]
        return "T4×2" if len(self.workers) == 2 else names[0]


class Session:
    def __init__(self, ws, pool: Pool):
        self.ws = ws
        self.pool = pool
        self.worker = pool.next()
        self.chunks: list[np.ndarray] = []
        self.n = 0
        self.noise = 0.002
        self.voice_run = 0
        self.speaking = False
        self.last_voice = 0.0
        self.last_partial_at = 0.0
        self.last_partial_n = 0
        self.prev_text = ""
        self.seq = 0
        self.total_finals = 0

    def push(self, pcm16: bytes):
        arr = np.frombuffer(pcm16, dtype="<i2").astype(np.float32) / 32768.0
        if arr.size == 0:
            return
        self.chunks.append(arr)
        self.n += arr.size
        # while idle keep only a short pre-roll
        if not self.speaking:
            keep = int(PRE_ROLL_S * SR)
            while self.chunks and self.n - len(self.chunks[0]) >= keep:
                self.n -= len(self.chunks.pop(0))

    def tail(self, seconds: float) -> np.ndarray:
        want = min(self.n, int(seconds * SR))
        if want <= 0:
            return np.zeros(0, dtype=np.float32)
        return self.all()[-want:]

    def all(self) -> np.ndarray:
        if not self.chunks:
            return np.zeros(0, dtype=np.float32)
        return np.concatenate(self.chunks)

    def reset(self):
        self.chunks = []
        self.n = 0
        self.speaking = False
        self.voice_run = 0
        self.prev_text = ""
        self.last_partial_n = 0

    async def send(self, **msg):
        self.seq += 1
        msg.setdefault("seq", self.seq)
        try:
            await self.ws.send_json(msg)
        except Exception:
            pass

    async def run(self):
        await self.send(type="ready", model=MODEL_ID, gpus=self.pool.summary, key_hint=WS_KEY[:4])
        while True:
            await asyncio.sleep(0.10)
            now = time.monotonic()
            if self.n < int(0.30 * SR):
                continue

            rms = float(np.sqrt(np.mean(self.tail(0.25) ** 2) + 1e-12))
            thr = max(MIN_RMS, self.noise * 2.8)
            voiced = rms > thr
            if voiced:
                self.voice_run += 1
                self.last_voice = now
            else:
                self.voice_run = 0
                if not self.speaking:
                    self.noise = 0.995 * self.noise + 0.005 * rms

            if not self.speaking and self.voice_run >= 3:
                self.speaking = True
                await self.send(type="status", state="speech", rms=round(rms, 4))

            if not self.speaking:
                continue

            dur = self.n / SR
            if now - self.last_voice >= FINAL_SILENCE_S or dur >= MAX_SEGMENT_S:
                audio = self.all()
                if len(audio) >= int(MIN_SPEECH_S * SR):
                    text, dt, rtf = await asyncio.to_thread(self.worker.transcribe, audio)
                    if text:
                        self.total_finals += 1
                        await self.send(
                            type="final", text=text,
                            latency_ms=round(dt * 1000),
                            rtf=round(rtf, 3), duration_s=round(len(audio) / SR, 2),
                        )
                else:
                    await self.send(type="status", state="silence", rms=round(rms, 4))
                self.reset()
                continue

            if self.n >= int(MIN_PARTIAL_S * SR) and \
                    self.n - self.last_partial_n >= int(0.20 * SR) and \
                    now - self.last_partial_at >= PARTIAL_EVERY_S:
                window = self.tail(PARTIAL_WINDOW_S)
                text, dt, rtf = await asyncio.to_thread(self.worker.transcribe, window)
                self.last_partial_at = now
                self.last_partial_n = self.n
                if text and text != self.prev_text:
                    self.prev_text = text
                    await self.send(
                        type="partial", text=text,
                        latency_ms=round(dt * 1000),
                        rtf=round(rtf, 3),
                        window_s=round(len(window) / SR, 2),
                    )


def make_app(state) -> "FastAPI":
    from fastapi import FastAPI, WebSocket
    from fastapi.responses import JSONResponse

    app = FastAPI(title="Tarteel Realtime")
    app.state.ready = state["ready"]
    app.state.error = state["error"]
    app.state.pool = None

    def snapshot():
        pool = app.state.pool
        workers = [w.name for w in pool.workers] if pool else []
        gpus = pool.summary if pool else ""
        return {
            "ok": app.state.ready.is_set() and app.state.error is None,
            "ready": app.state.ready.is_set(),
            "error": app.state.error,
            "model": MODEL_ID,
            "workers": workers,
            "gpus": gpus,
            "ts": time.time(),
        }

    @app.get("/health")
    async def health():
        return snapshot()

    @app.get("/")
    async def root():
        snap = snapshot()
        return JSONResponse({"service": "tarteel-realtime", "ws": "/ws", "model": MODEL_ID,
                             "gpus": snap["gpus"], "ready": snap["ready"], "error": snap["error"]})

    @app.websocket("/ws")
    async def ws_endpoint(ws: WebSocket):
        got = ws.query_params.get("key")
        log("WS handshake", "key=ok" if got == WS_KEY else "key=rejected")
        if got != WS_KEY:
            await ws.close(code=4401)
            return
        await ws.accept()
        waited = 0.0
        while not app.state.ready.is_set():
            if app.state.error:
                await ws.send_json({"type": "error", "message": app.state.error})
                await ws.close()
                return
            if waited >= 300:
                await ws.send_json({"type": "error", "message": "model still loading"})
                await ws.close()
                return
            await ws.send_json({"type": "status", "state": "loading"})
            await asyncio.sleep(2.0)
            waited += 2.0

        session = Session(ws, app.state.pool)
        task = asyncio.create_task(session.run())
        try:
            while True:
                msg = await ws.receive()
                if msg.get("type") == "websocket.disconnect":
                    break
                if msg.get("bytes"):
                    session.push(msg["bytes"])
                elif msg.get("text"):
                    try:
                        data = json.loads(msg["text"])
                    except Exception:
                        continue
                    if data.get("type") == "ping":
                        await ws.send_json({"type": "pong", "t": data.get("t")})
                    elif data.get("type") == "stop":
                        audio = session.all()
                        if len(audio) >= int(MIN_SPEECH_S * SR):
                            text, dt, rtf = await asyncio.to_thread(session.worker.transcribe, audio)
                            if text:
                                await session.send(type="final", text=text,
                                                   latency_ms=round(dt * 1000),
                                                   rtf=round(rtf, 3),
                                                   duration_s=round(len(audio) / SR, 2))
                        session.reset()
        except Exception:
            pass
        finally:
            task.cancel()
            try:
                await ws.close()
            except Exception:
                pass

    return app


def load_workers() -> list[Worker]:
    import torch
    from concurrent.futures import ThreadPoolExecutor

    n = torch.cuda.device_count()
    log(f"CUDA devices: {n}")
    if n <= 0:
        ct2 = os.environ.get("STT_CT2_DIR", "")
        try:
            if ct2 and Path(ct2).joinpath("model.bin").exists():
                return [FasterWorker(ct2)]
        except Exception as e:
            log("faster-whisper load failed:", e)
        return [Worker(-1)]
    devs = list(range(min(n, 2)))
    with ThreadPoolExecutor(max_workers=len(devs)) as ex:
        workers = list(ex.map(Worker, devs))
    return workers


STATUS_URL = PUBLISH_URL.replace("tunnel.php", "status.php")


def publish_event(event: str, detail: str = "", gpus: str = ""):
    if not PUBLISH_TOKEN:
        return
    try:
        body = json.dumps({"event": event, "detail": detail, "gpus": gpus}).encode()
        req = urllib.request.Request(
            STATUS_URL, data=body, method="POST",
            headers={"Content-Type": "application/json", "X-Tarteel-Token": PUBLISH_TOKEN},
        )
        with urllib.request.urlopen(req, timeout=15) as r:
            log("event", event, r.status)
    except Exception as e:
        log("event failed:", event, e)


def publish(public_url: str):
    if not PUBLISH_TOKEN:
        log("no publish token; skipping website publish")
        return
    ws_url = public_url.replace("https://", "wss://", 1).rstrip("/") + f"/ws?key={WS_KEY}"
    body = json.dumps({"ws": ws_url, "model": MODEL_ID}).encode()
    req = urllib.request.Request(
        PUBLISH_URL, data=body, method="POST",
        headers={"Content-Type": "application/json", "X-Tarteel-Token": PUBLISH_TOKEN},
    )
    try:
        with urllib.request.urlopen(req, timeout=20) as r:
            log("published", r.status, r.read().decode()[:200])
    except Exception as e:
        log("publish failed:", e)


TUNNEL_PATTERNS = {
    "cloudflared": re.compile(r"https://[a-z0-9-]+\.trycloudflare\.com"),
    "pinggy": re.compile(
        r"https://[a-z0-9-]+\.(?:free\.pinggy\.net|run\.pinggy-free\.link|a\.free\.pinggy\.link|free\.pinggy\.link|pinggy\.link)"
    ),
    "localhost.run": re.compile(r"https://[a-z0-9-]+\.lhr\.life"),
    "serveo": re.compile(r"https://[a-z0-9-]+\.serveo\.net"),
}


class LogWatcher:
    def __init__(self, proc: subprocess.Popen, pattern: re.Pattern):
        self.proc = proc
        self.pattern = pattern
        self.tail: deque[str] = deque(maxlen=60)
        self.url: str | None = None
        self.done = False
        threading.Thread(target=self._read, daemon=True).start()

    def _read(self):
        try:
            for line in self.proc.stdout:
                clean = line.strip()[:300]
                if clean:
                    self.tail.append(clean)
                if not self.url:
                    m = self.pattern.search(clean)
                    if m:
                        self.url = m.group(0)
        except Exception:
            pass
        self.done = True

    def wait(self, timeout: float) -> str | None:
        deadline = time.time() + timeout
        while time.time() < deadline and not self.url and not self.done:
            time.sleep(0.25)
        return self.url

    def log(self, n=6) -> str:
        return " | ".join(list(self.tail)[-n:])[:1400]


def ensure_cloudflared() -> Path | None:
    bin_path = Path(CLOUDFLARED_BIN)
    if bin_path.exists():
        return bin_path
    urls = [
        "https://github.com/cloudflare/cloudflared/releases/download/2024.12.2/cloudflared-linux-amd64",
    ]
    expected = "5237675a5e806120729acc78c5be02f9db5f406717699587abfa72b49b39fe40"
    for u in urls:
        try:
            req = urllib.request.Request(u, headers={"User-Agent": "curl/8"})
            with urllib.request.urlopen(req, timeout=60) as r, open(bin_path, "wb") as f:
                f.write(r.read())
            import hashlib
            digest = hashlib.sha256(bin_path.read_bytes()).hexdigest()
            if digest != expected:
                bin_path.unlink(missing_ok=True)
                log("cloudflared checksum mismatch:", digest)
                continue
            bin_path.chmod(0o755)
            return bin_path
        except Exception as e:
            log("cloudflared download failed:", u, e)
    return None


def spawn_cloudflared(port: int) -> subprocess.Popen:
    bin_path = ensure_cloudflared()
    if bin_path is None:
        raise RuntimeError("cloudflared binary unavailable")
    try:
        ver = subprocess.run([str(bin_path), "--version"], capture_output=True, text=True, timeout=20)
        publish_event("cloudflared", (ver.stdout or ver.stderr).strip()[:200])
    except Exception:
        pass
    args = [str(bin_path), "tunnel", "--no-autoupdate"]
    if CLOUDFLARED_PROTOCOL:
        args += ["--protocol", CLOUDFLARED_PROTOCOL]
    origin = CLOUDFLARED_ORIGIN or f"http://127.0.0.1:{port}"
    args += ["--url", origin]
    return subprocess.Popen(
        args,
        stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, bufsize=1,
    )


SSH_HOSTS = {
    "pinggy": ("a.pinggy.io", ["-p", "443"]),
    "localhost.run": ("nokey@localhost.run", ["-R", "80:127.0.0.1:{port}"]),
    "serveo": ("serveo.net", ["-R", "80:127.0.0.1:{port}"]),
}


def spawn_ssh(port: int, name: str) -> subprocess.Popen:
    host, args = SSH_HOSTS[name]
    args = [a.replace("{port}", str(port)) for a in args]
    if name == "pinggy":
        args += [f"-R0:127.0.0.1:{port}"]
    cmd = [
        "ssh", "-T",
        "-o", "StrictHostKeyChecking=no",
        "-o", "UserKnownHostsFile=/dev/null",
        "-o", "ServerAliveInterval=30",
        "-o", "ServerAliveCountMax=3",
        "-o", "ExitOnForwardFailure=yes",
        *args, host,
    ]
    return subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, bufsize=1)


def kill_proc(proc):
    if proc is None:
        return
    try:
        proc.terminate()
    except Exception:
        pass


def acquire_tunnel(port: int):
    prefer = os.environ.get("STT_TUNNEL_PREFER", "").lower()
    names = ("pinggy", "localhost.run", "serveo")

    def ssh_attempt(name):
        try:
            proc = spawn_ssh(port, name)
        except Exception as e:
            publish_event("tunnel_provider_error", f"{name}: {e}"[:300])
            return None
        watcher = LogWatcher(proc, TUNNEL_PATTERNS[name])
        url = watcher.wait(45)
        if url:
            publish_event("tunnel_provider", name)
            return proc, url, name, watcher
        publish_event("tunnel_retry", f"{name}: {watcher.log()}")
        kill_proc(proc)
        return None

    def cf_attempt(i):
        try:
            proc = spawn_cloudflared(port)
        except Exception as e:
            publish_event("cloudflare_error", str(e)[:300])
            return None
        watcher = LogWatcher(proc, TUNNEL_PATTERNS["cloudflared"])
        url = watcher.wait(45)
        if url:
            publish_event("tunnel_provider", "cloudflared")
            return proc, url, "cloudflared", watcher
        publish_event("tunnel_retry", f"cloudflared {i}/3: {watcher.log()}")
        kill_proc(proc)
        return None

    if prefer == "ssh":
        for n in names:
            r = ssh_attempt(n)
            if r:
                return r

    for i in range(1, 4):
        r = cf_attempt(i)
        if r:
            return r
        time.sleep(10)

    if prefer != "ssh":
        for n in names:
            r = ssh_attempt(n)
            if r:
                return r

    return None, None, None, None

def public_health(url: str) -> bool:
    try:
        with urllib.request.urlopen(url.rstrip("/") + "/health", timeout=8) as r:
            return 200 <= r.status < 300
    except Exception:
        return False


def load_pool_async(app, state):
    try:
        publish_event("models_loading", MODEL_ID)
        workers = load_workers()
        pool = Pool(workers)
        app.state.pool = pool
        state["ready"].set()
        log("models ready:", pool.summary)
        publish_event("models", MODEL_ID, pool.summary)
    except Exception:
        tb = traceback.format_exc()
        state["error"] = tb[-800:]
        log(tb)
        publish_event("model_error", tb[-1400:])


def boot_worker(app, state):
    for _ in range(120):
        try:
            with urllib.request.urlopen(f"http://127.0.0.1:{PORT}/health", timeout=2):
                break
        except Exception:
            time.sleep(0.5)

    log("http up:", f"http://127.0.0.1:{PORT}")
    publish_event("http", f"port {PORT}")

    proc = url = provider = watcher = None
    if os.environ.get("STT_TUNNEL", "1") == "0":
        publish_event("tunnel", "skipped (local)")
    else:
        while not url:
            proc, url, provider, watcher = acquire_tunnel(PORT)
            if url:
                break
            publish_event("tunnel_wait", "no tunnel available; retrying in 45s")
            time.sleep(45)

    state["url"] = url
    if url:
        log("public URL:", url)
        publish(url)
        publish_event("tunnel", f"{provider} {url}")

    load_pool_async(app, state)

    if not url:
        while True:
            time.sleep(3600)

    fails = 0
    last_publish = time.time()
    while True:
        time.sleep(30)
        dead = proc is None or proc.poll() is not None or not public_health(url)
        fails = fails + 1 if dead else 0
        if fails >= 2:
            publish_event("tunnel_dead", f"{provider} {url}")
            kill_proc(proc)
            proc, new_url, provider, watcher = acquire_tunnel(PORT)
            if new_url:
                url = new_url
                state["url"] = url
                fails = 0
                log("new public URL:", url)
                publish(url)
                publish_event("tunnel", f"{provider} {url}")
            else:
                fails = 0
        if time.time() - last_publish > 300:
            publish(url)
            pool = app.state.pool
            publish_event("heartbeat", "", pool.summary if pool else "")
            last_publish = time.time()


def main():
    state = {"ready": threading.Event(), "error": None, "url": None}
    app = make_app(state)

    import uvicorn

    publish_event("boot", "python server starting")
    threading.Thread(target=boot_worker, args=(app, state), daemon=True).start()
    uvicorn.run(app, host=HOST, port=PORT, log_level="warning", ws="websockets-sansio", loop="asyncio")


if __name__ == "__main__":
    main()
