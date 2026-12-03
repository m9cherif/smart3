---
title: Smart Student STT (Tarteel Whisper)
colorFrom: blue
colorTo: green
sdk: docker
app_port: 7860
pinned: false
license: mit
---

# Smart Student AI - realtime STT worker

Runs `tarteel-ai/whisper-base-ar-quran` behind the protocol used by the
Smart Student AI router (`site_smart/stt.php`).

- `POST /stt` raw float32 PCM (`X-Audio-Format: pcm_f32`, `X-Sample-Rate: 16000`)
- `POST /stt` multipart (`file=<wav|mp3|ogg|webm>`)
- `POST /stt` JSON `{"audio_base64": "...", "format": "pcm_f32|pcm_s16|wav"}`
- `GET /health` model status
- `GET /` browser demo with live VAD

Environment: `STT_TOKEN` (optional bearer), `STT_MODEL`, `PORT` (default 7860).
