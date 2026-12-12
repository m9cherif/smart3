<?php
/**
 * Smart Student AI — Realtime Speech-to-Text Router
 *
 * One endpoint, many STT providers, automatic failover:
 *
 *   POST /stt   raw float32 PCM (16 kHz mono, little-endian)
 *               Content-Type: application/octet-stream
 *               X-Sample-Rate: 16000
 *   POST /stt   multipart/form-data  (file=<wav|mp3|ogg>, language=ar|en|fr)
 *   POST /stt   {"audio_base64":"...","format":"pcm_f32|pcm_s16|wav",
 *                "sample_rate":16000,"language":"ar"}
 *   GET  /stt?action=providers
 *   GET  /stt?action=health
 *   GET  /stt?action=ping
 *
 * The Tarteel Whisper model (tarteel-ai/whisper-base-ar-quran) is the
 * Arabic-first provider; multilingual Whisper backends lead for en/fr.
 */

declare(strict_types=1);

error_reporting(E_ALL);
ini_set('display_errors', '0');
ini_set('log_errors', '1');

$CONFIG = require __DIR__ . '/config.php';
require_once __DIR__ . '/stt_registry.php';

header('Access-Control-Allow-Origin: *');
header('Access-Control-Allow-Headers: Content-Type, Authorization, X-Requested-With, X-Router-Token, X-Sample-Rate, X-Audio-Format, X-Language');
header('Access-Control-Allow-Methods: GET, POST, OPTIONS');
header('Access-Control-Max-Age: 86400');
header('X-Content-Type-Options: nosniff');

if (($_SERVER['REQUEST_METHOD'] ?? 'GET') === 'OPTIONS') {
    http_response_code(204);
    exit;
}

@set_time_limit(120);
ignore_user_abort(true);

$RUNTIME = __DIR__ . '/runtime';
if (!is_dir($RUNTIME)) {
    @mkdir($RUNTIME, 0755, true);
}

$STT = $CONFIG['stt'] ?? [];
$MAX_BYTES = (int) ($STT['max_bytes'] ?? 6 * 1024 * 1024);
$MAX_SECONDS = (int) ($STT['max_seconds'] ?? 30);
$BUDGET = (int) ($STT['max_total_seconds'] ?? 45);
$COOLDOWN = (int) ($STT['health_ttl'] ?? $CONFIG['health_ttl'] ?? 600);
$STARTED = microtime(true);

/* ------------------------------------------------------------------ */
/* Helpers                                                            */
/* ------------------------------------------------------------------ */

function stt_json(array $data, int $code = 200): void
{
    http_response_code($code);
    header('Content-Type: application/json; charset=utf-8');
    header('X-Router-Latency-Ms: ' . (int) round((microtime(true) - $GLOBALS['STARTED']) * 1000));
    echo json_encode($data, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES);
    exit;
}

function stt_error(string $message, int $code = 400, string $type = 'invalid_request_error'): void
{
    stt_json(['ok' => false, 'error' => ['message' => $message, 'type' => $type]], $code);
}

function stt_log(string $runtime, array $entry): void
{
    $entry['time'] = gmdate('c');
    @file_put_contents(
        $runtime . '/stt.log',
        json_encode($entry, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES) . "\n",
        FILE_APPEND | LOCK_EX
    );
}

/**
 * Per-IP + global fixed-window rate limit. Returns true when limited.
 * Protects the shared free-tier quota from public abuse.
 */
function stt_rate_limited(string $runtime, string $bucket, int $perIp, int $global, int $window): bool
{
    $fh = @fopen($runtime . '/stt_rate.json', 'c+');
    if (!$fh) {
        return false; // never block when the filesystem is not writable
    }
    $limited = false;
    try {
        @flock($fh, LOCK_EX);
        $raw = stream_get_contents($fh);
        $data = json_decode((string) $raw, true);
        if (!is_array($data)) {
            $data = [];
        }
        $now = time();
        foreach ($data as $k => $v) {
            if (!is_array($v) || ($now - (int) ($v['start'] ?? 0)) > (int) ($v['window'] ?? $window)) {
                unset($data[$k]);
            }
        }
        $ip = (string) ($_SERVER['REMOTE_ADDR'] ?? 'unknown');
        $ipKey = $bucket . '|' . $ip;
        $limits = ['all' => $global, $ipKey => $perIp];
        foreach ($limits as $k => $cap) {
            if ((int) ($data[$k]['count'] ?? 0) >= $cap) {
                $limited = true;
                break;
            }
        }
        if (!$limited) {
            foreach ($limits as $k => $cap) {
                $entry = $data[$k] ?? ['count' => 0, 'start' => $now, 'window' => $window];
                $entry['count'] = (int) $entry['count'] + 1;
                $entry['window'] = $window;
                $data[$k] = $entry;
            }
        }
        ftruncate($fh, 0);
        rewind($fh);
        fwrite($fh, (string) json_encode($data));
        fflush($fh);
    } finally {
        @flock($fh, LOCK_UN);
        @fclose($fh);
    }
    return $limited;
}

/** Decode a 16-bit PCM WAV file. Returns [rate, pcm16le] or null. */
function stt_parse_wav(string $bytes): ?array
{
    if (strlen($bytes) < 44 || substr($bytes, 0, 4) !== 'RIFF' || substr($bytes, 8, 4) !== 'WAVE') {
        return null;
    }
    $pos = 12;
    $len = strlen($bytes);
    $rate = 0;
    $bits = 0;
    $channels = 1;
    while ($pos + 8 <= $len) {
        $chunkId = substr($bytes, $pos, 4);
        $chunkSize = unpack('V', substr($bytes, $pos + 4, 4))[1];
        $pos += 8;
        if ($pos + $chunkSize > $len) {
            break;
        }
        if ($chunkId === 'fmt ') {
            $fmt = unpack('vformat/vchannels/Vrate/Vbyterate/vblock/vbits', substr($bytes, $pos, 16));
            $rate = (int) $fmt['rate'];
            $channels = (int) $fmt['channels'];
            $bits = (int) $fmt['bits'];
        } elseif ($chunkId === 'data') {
            $pcm = substr($bytes, $pos, $chunkSize);
            if ($bits !== 16 || $channels !== 1) {
                return null;
            }
            return [$rate ?: 16000, $pcm];
        }
        $pos += $chunkSize + ($chunkSize % 2);
    }
    return null;
}

/** Build a minimal mono 16-bit PCM WAV from raw s16le bytes. */
function stt_wav_from_pcm16(string $pcm, int $rate): string
{
    $dataLen = strlen($pcm);
    $byteRate = $rate * 2;
    return 'RIFF' . pack('V', 36 + $dataLen) . 'WAVE'
        . 'fmt ' . pack('VvvVVvv', 16, 1, 1, $rate, $byteRate, 2, 16)
        . 'data' . pack('V', $dataLen) . $pcm;
}

/** Convert raw 32-bit float PCM to 16-bit PCM bytes. */
function stt_f32_to_pcm16(string $f32): string
{
    $count = intdiv(strlen($f32), 4);
    $out = '';
    for ($i = 0; $i < $count; $i++) {
        $v = unpack('g', $f32, $i * 4)[1];
        $v = max(-1.0, min(1.0, (float) $v));
        $out .= pack('v', (int) round($v * 32767));
    }
    return $out;
}

/** Convert raw 16-bit PCM to 32-bit float PCM. */
function stt_pcm16_to_f32(string $pcm): string
{
    $count = intdiv(strlen($pcm), 2);
    $out = '';
    for ($i = 0; $i < $count; $i++) {
        $v = unpack('v', $pcm, $i * 2)[1];
        if ($v >= 32768) {
            $v -= 65536;
        }
        $out .= pack('g', $v / 32768.0);
    }
    return $out;
}

function stt_post(string $url, array $headers, string $body, int $timeout): array
{
    $ch = curl_init($url);
    curl_setopt_array($ch, [
        CURLOPT_POST           => true,
        CURLOPT_POSTFIELDS     => $body,
        CURLOPT_HTTPHEADER     => $headers,
        CURLOPT_RETURNTRANSFER => true,
        CURLOPT_TIMEOUT        => $timeout,
        CURLOPT_CONNECTTIMEOUT => 6,
        CURLOPT_FOLLOWLOCATION => false,
        CURLOPT_USERAGENT      => 'SmartStudentSTT/1.0',
    ]);
    $resp = curl_exec($ch);
    $err = curl_error($ch);
    $code = (int) curl_getinfo($ch, CURLINFO_HTTP_CODE);
    curl_close($ch);
    return [$code, is_string($resp) ? $resp : '', $err];
}

function stt_multipart(array $fields, string $fileField, string $filename, string $mime, string $data): array
{
    $boundary = '----stt' . bin2hex(random_bytes(12));
    $body = '';
    foreach ($fields as $name => $value) {
        $body .= "--{$boundary}\r\n"
            . "Content-Disposition: form-data; name=\"{$name}\"\r\n\r\n"
            . $value . "\r\n";
    }
    $body .= "--{$boundary}\r\n"
        . "Content-Disposition: form-data; name=\"{$fileField}\"; filename=\"{$filename}\"\r\n"
        . "Content-Type: {$mime}\r\n\r\n"
        . $data . "\r\n"
        . "--{$boundary}--\r\n";
    return [$body, 'multipart/form-data; boundary=' . $boundary];
}

/* ------------------------------------------------------------------ */
/* Input                                                              */
/* ------------------------------------------------------------------ */

$method = strtoupper($_SERVER['REQUEST_METHOD'] ?? 'GET');
$action = strtolower((string) ($_GET['action'] ?? ''));

if ($method === 'GET') {
    $providers = stt_providers($CONFIG);
    if ($action === 'providers') {
        stt_json([
            'ok' => true,
            'router' => 'smart-student-stt',
            'version' => '1.0.0',
            'providers' => array_map('stt_provider_public', $providers),
        ]);
    }
    if ($action === 'ping' || $action === 'health') {
        $state = stt_state_load($RUNTIME);
        $now = time();
        $rows = [];
        foreach ($providers as $p) {
            $s = $state[$p['id']] ?? [];
            $cooling = isset($s['fail_until']) && (int) $s['fail_until'] > $now;
            $rows[] = stt_provider_public($p) + [
                'status' => $cooling ? 'cooling' : (isset($s['last_success']) ? 'ok' : 'ready'),
                'last_success' => $s['last_success'] ?? null,
                'last_error' => $s['last_error'] ?? null,
                'last_latency_ms' => $s['last_latency_ms'] ?? null,
                'fail_until' => $cooling ? (int) $s['fail_until'] : null,
            ];
        }
        stt_json([
            'status' => 'ok',
            'router' => 'smart-student-stt',
            'version' => '1.0.0',
            'time' => gmdate('c'),
            'providers' => $rows,
        ]);
    }
    stt_json([
        'name' => 'Smart Student AI — Realtime STT Router',
        'version' => '1.0.0',
        'usage' => 'POST /stt with raw float32 PCM (16 kHz mono) or multipart audio',
        'endpoints' => ['/stt', '/stt?action=providers', '/stt?action=health'],
        'model' => 'tarteel-ai/whisper-base-ar-quran',
    ]);
}

if ($method !== 'POST') {
    stt_error('Method not allowed.', 405);
}

$contentType = strtolower((string) ($_SERVER['CONTENT_TYPE'] ?? ''));
$language = strtolower(substr((string) ($_SERVER['HTTP_X_LANGUAGE'] ?? ($_POST['language'] ?? 'ar')), 0, 2));
if (!in_array($language, ['ar', 'en', 'fr'], true)) {
    $language = 'ar';
}

$wav = '';
$pcm16 = '';
$f32 = '';
$rawMode = false;
$rate = (int) ($_SERVER['HTTP_X_SAMPLE_RATE'] ?? 16000);
if ($rate <= 0 || $rate > 96000) {
    $rate = 16000;
}

if (str_contains($contentType, 'multipart/form-data')) {
    $file = $_FILES['file'] ?? $_FILES['audio'] ?? null;
    if (!is_array($file) || ($file['error'] ?? 1) !== 0 || empty($file['tmp_name'])) {
        stt_error('Missing audio file (field "file").');
    }
    $bytes = @file_get_contents($file['tmp_name']);
    if (!is_string($bytes) || $bytes === '') {
        stt_error('Empty audio file.');
    }
    if (strlen($bytes) > $MAX_BYTES) {
        stt_error('Audio too large.', 413);
    }
    $parsed = stt_parse_wav($bytes);
    $wav = $bytes;
    if ($parsed !== null) {
        $rate = (int) $parsed[0];
        $pcm16 = $parsed[1];
        $f32 = stt_pcm16_to_f32($pcm16);
    }
    $language = strtolower(substr((string) ($_POST['language'] ?? $language), 0, 2)) ?: $language;
} elseif (str_contains($contentType, 'application/json')) {
    $raw = file_get_contents('php://input');
    $input = is_string($raw) ? json_decode($raw, true) : null;
    if (!is_array($input)) {
        stt_error('Invalid JSON body.');
    }
    $b64 = (string) ($input['audio_base64'] ?? '');
    if ($b64 === '' || strlen($b64) > (int) ceil($MAX_BYTES * 4 / 3) + 64) {
        stt_error('Missing or oversized audio_base64.');
    }
    $bytes = base64_decode($b64, true);
    if (!is_string($bytes) || $bytes === '') {
        stt_error('Invalid audio_base64.');
    }
    $format = strtolower((string) ($input['format'] ?? 'wav'));
    $rate = max(8000, min(48000, (int) ($input['sample_rate'] ?? $rate)));
    $language = strtolower(substr((string) ($input['language'] ?? $language), 0, 2)) ?: $language;
    if ($format === 'pcm_f32') {
        $rawMode = true;
        $f32 = $bytes;
        $pcm16 = stt_f32_to_pcm16($f32);
        $wav = stt_wav_from_pcm16($pcm16, $rate);
    } elseif ($format === 'pcm_s16') {
        $rawMode = true;
        $pcm16 = $bytes;
        $f32 = stt_pcm16_to_f32($pcm16);
        $wav = stt_wav_from_pcm16($pcm16, $rate);
    } else {
        $parsed = stt_parse_wav($bytes);
        if ($parsed === null) {
            stt_error('Unsupported audio format (send WAV or pcm_f32).');
        }
        $wav = $bytes;
        $rate = (int) $parsed[0];
        $pcm16 = $parsed[1];
        $f32 = stt_pcm16_to_f32($pcm16);
    }
} else {
    /* Raw body: float32 PCM by default (app.py protocol). */
    $bytes = file_get_contents('php://input');
    if (!is_string($bytes) || $bytes === '') {
        stt_error('Empty audio body.');
    }
    if (strlen($bytes) > $MAX_BYTES) {
        stt_error('Audio too large.', 413);
    }
    $fmt = strtolower((string) ($_SERVER['HTTP_X_AUDIO_FORMAT'] ?? 'pcm_f32'));
    $rawMode = true;
    if ($fmt === 'pcm_s16') {
        $pcm16 = $bytes;
        $f32 = stt_pcm16_to_f32($pcm16);
        $wav = stt_wav_from_pcm16($pcm16, $rate);
    } else {
        $f32 = $bytes;
        $pcm16 = stt_f32_to_pcm16($f32);
        $wav = stt_wav_from_pcm16($pcm16, $rate);
    }
}

$samples = intdiv(strlen($pcm16), 2);
if ($samples < (int) ($STT['min_samples'] ?? 3200)) {
    stt_json(['ok' => true, 'text' => '', 'no_speech' => true, 'reason' => 'too_short', 'provider' => null]);
}
$seconds = $samples / max(1, $rate);
if ($seconds > $MAX_SECONDS + 1) {
    stt_error('Audio too long (max ' . $MAX_SECONDS . 's).', 413);
}

/* Silence gate: never spend a provider call (or risk a Whisper
   "subscribe to the channel" hallucination) on a quiet segment. */
$sumSq = 0.0;
$limit = min($samples, (int) ($STT['silence_probe_samples'] ?? 24000));
for ($i = 0; $i < $limit; $i++) {
    $v = unpack('v', $pcm16, $i * 2)[1];
    if ($v >= 32768) {
        $v -= 65536;
    }
    $f = $v / 32768.0;
    $sumSq += $f * $f;
}
$rms = $limit > 0 ? sqrt($sumSq / $limit) : 0.0;
if ($rms < (float) ($STT['silence_rms'] ?? 0.006)) {
    stt_json([
        'ok' => true,
        'text' => '',
        'no_speech' => true,
        'reason' => 'silence',
        'provider' => null,
        'rms' => round($rms, 4),
    ]);
}

if (!empty($CONFIG['router_token'])) {
    $sent = (string) ($_SERVER['HTTP_X_ROUTER_TOKEN'] ?? '');
    if (!hash_equals((string) $CONFIG['router_token'], $sent)) {
        stt_error('Invalid router token.', 401, 'authentication_error');
    }
}

/* ---- rate limit (the router is reachable by anyone) --------------- */
if (stt_rate_limited($RUNTIME, 'stt', 20, 45, 60)) {
    header('Retry-After: 60');
    stt_error('Too many transcription requests. Please slow down and retry in a minute.', 429, 'rate_limit_error');
}

/* ------------------------------------------------------------------ */
/* Provider attempts                                                  */
/* ------------------------------------------------------------------ */

$providers = stt_chain(stt_providers($CONFIG), $language);
$state = stt_state_load($RUNTIME);
$now = time();
$deadline = $STARTED + $BUDGET;
$attempts = [];
$winner = null;
$text = '';

if (!$providers) {
    stt_error('No STT provider is configured.', 503, 'service_unavailable');
}

foreach ($providers as $p) {
    if (microtime(true) >= $deadline) {
        break;
    }
    $s = $state[$p['id']] ?? [];
    if (isset($s['fail_until']) && (int) $s['fail_until'] > $now) {
        $attempts[] = ['id' => $p['id'], 'ok' => false, 'ms' => 0, 'skipped' => 'cooling'];
        continue;
    }
    $langOk = in_array($language, $p['languages'] ?? ['ar', 'en', 'fr'], true);
    if (!$langOk) {
        $attempts[] = ['id' => $p['id'], 'ok' => false, 'ms' => 0, 'skipped' => 'language'];
        continue;
    }

    $timeout = (int) min((int) $p['timeout'], max(5, (int) ($deadline - microtime(true))));
    $t0 = microtime(true);
    $body = '';
    $headers = [];
    $url = (string) $p['url'];

    if ($p['kind'] === 'tarteel') {
        if ($rawMode && $f32 !== '') {
            $body = $f32;
            $headers = ['Content-Type: application/octet-stream', 'X-Sample-Rate: ' . $rate, 'X-Audio-Format: pcm_f32'];
        } else {
            [$body, $ctype] = stt_multipart(
                ['language' => $language, 'sample_rate' => (string) $rate],
                'file',
                'audio.wav',
                'audio/wav',
                $wav
            );
            $headers = ['Content-Type: ' . $ctype];
        }
        if (!empty($p['key'])) {
            $headers[] = 'Authorization: Bearer ' . $p['key'];
        }
        [$code, $resp, $err] = stt_post($url, $headers, $body, $timeout);
    } elseif ($p['kind'] === 'hf') {
        $headers = ['Content-Type: audio/wav', 'Authorization: Bearer ' . $p['key']];
        [$code, $resp, $err] = stt_post($url, $headers, $wav, $timeout);
    } elseif ($p['kind'] === 'gemini') {
        $prompt = $language === 'ar'
            ? 'اكتب النص المنطوق في هذا المقطع بالعربية كما هو، دون تعليق أو ترجمة أو شرح.'
            : 'Transcribe the speech in this audio exactly as spoken. Return only the transcript.';
        $payload = [
            'contents' => [[
                'parts' => [
                    ['text' => $prompt],
                    ['inline_data' => ['mime_type' => 'audio/wav', 'data' => base64_encode($wav)]],
                ],
            ]],
            'generationConfig' => [
                'temperature' => 0,
                'thinkingConfig' => ['thinkingBudget' => 0],
            ],
        ];
        $headers = [
            'Content-Type: application/json',
            'x-goog-api-key: ' . $p['key'],
        ];
        [$code, $resp, $err] = stt_post($url, $headers, (string) json_encode($payload), $timeout);
    } elseif ($p['kind'] === 'cf') {
        $headers = ['Content-Type: audio/wav', 'Authorization: Bearer ' . $p['key']];
        [$code, $resp, $err] = stt_post($url, $headers, $wav, $timeout);
    } elseif ($p['kind'] === 'deepgram') {
        $dgModel = $language === 'ar' ? 'nova-2' : 'nova-3';
        $dgUrl = $url . (str_contains($url, '?') ? '&' : '?')
            . 'model=' . $dgModel . '&language=' . rawurlencode($language);
        $headers = ['Content-Type: audio/wav', 'Authorization: Token ' . $p['key']];
        [$code, $resp, $err] = stt_post($dgUrl, $headers, $wav, $timeout);
    } elseif ($p['kind'] === 'elevenlabs') {
        [$body, $ctype] = stt_multipart(
            ['model_id' => $p['model'], 'language_code' => $language],
            'file',
            'audio.wav',
            'audio/wav',
            $wav
        );
        $headers = ['Content-Type: ' . $ctype, 'xi-api-key: ' . $p['key']];
        [$code, $resp, $err] = stt_post($url, $headers, $body, $timeout);
    } else {
        $fields = [
            'model' => $p['model'],
            'language' => $language,
            'temperature' => '0',
            'response_format' => 'json',
        ];
        if ($language === 'ar') {
            $fields['prompt'] = 'السلام عليكم. هذا تسجيل صوتي بالعربية. اكتب النص بالرسم العربي فقط.';
        }
        [$body, $ctype] = stt_multipart($fields, 'file', 'audio.wav', 'audio/wav', $wav);
        $headers = [
            'Content-Type: ' . $ctype,
            'Authorization: Bearer ' . $p['key'],
        ];
        [$code, $resp, $err] = stt_post($url, $headers, $body, $timeout);
    }

    $ms = (int) round((microtime(true) - $t0) * 1000);
    $parsedText = '';
    $validJson = false;
    if ($err === '' && $code >= 200 && $code < 300) {
        $json = json_decode($resp, true);
        if (is_array($json)) {
            switch ($p['kind']) {
                case 'gemini':
                    $validJson = isset($json['candidates']);
                    foreach (($json['candidates'][0]['content']['parts'] ?? []) as $part) {
                        if (isset($part['text'])) {
                            $parsedText .= (string) $part['text'];
                        }
                    }
                    break;
                case 'cf':
                    $validJson = isset($json['result']);
                    $parsedText = (string) ($json['result']['text'] ?? '');
                    if (($json['success'] ?? true) === false) {
                        $err = 'cloudflare: ' . (string) ($json['errors'][0]['message'] ?? 'failed');
                    }
                    break;
                case 'deepgram':
                    $validJson = isset($json['results']);
                    $parsedText = (string) ($json['results']['channels'][0]['alternatives'][0]['transcript'] ?? '');
                    break;
                case 'elevenlabs':
                    $validJson = array_key_exists('text', $json);
                    $parsedText = (string) ($json['text'] ?? '');
                    break;
                default:
                    $validJson = array_key_exists('text', $json)
                        || (isset($json[0]) && is_array($json[0]) && array_key_exists('text', $json[0]));
                    $parsedText = (string) ($json['text'] ?? '');
                    if ($parsedText === '' && isset($json[0]['text'])) {
                        $parsedText = (string) $json[0]['text'];
                    }
            }
        }
    }
    $parsedText = trim(preg_replace('/\s+/u', ' ', $parsedText) ?? '');

    if ($err === '' && $code >= 200 && $code < 300 && ($validJson || $parsedText !== '')) {
        $state[$p['id']] = [
            'last_success' => gmdate('c'),
            'last_latency_ms' => $ms,
            'last_error' => null,
            'fail_until' => null,
        ];
        $attempts[] = ['id' => $p['id'], 'ok' => true, 'ms' => $ms, 'no_speech' => $parsedText === ''];
        $winner = $p;
        $text = $parsedText;
        break;
    }

    if ($err === '') {
        $jerr = json_decode($resp, true);
        $detail = '';
        if (is_array($jerr)) {
            $detail = (string) (
                $jerr['error']['message']
                ?? $jerr['error']
                ?? $jerr['err_msg']
                ?? $jerr['description']
                ?? $jerr['detail']['message']
                ?? $jerr['errors'][0]['message']
                ?? ''
            );
        }
        $err = 'http ' . $code . ($detail !== '' ? ': ' . $detail : ': ' . substr($resp, 0, 160));
    }
    $reason = $err;
    $state[$p['id']] = [
        'last_success' => $s['last_success'] ?? null,
        'last_latency_ms' => $ms,
        'last_error' => $reason,
        'fail_until' => $now + $COOLDOWN,
    ];
    $attempts[] = ['id' => $p['id'], 'ok' => false, 'ms' => $ms, 'error' => $reason];
    stt_log($RUNTIME, ['provider' => $p['id'], 'ok' => false, 'ms' => $ms, 'error' => $reason, 'seconds' => round($seconds, 2)]);
}

stt_state_save($RUNTIME, $state);

if ($winner === null) {
    stt_json([
        'ok' => false,
        'error' => ['message' => 'All STT providers failed.', 'type' => 'upstream_error'],
        'attempts' => $attempts,
        'x_router' => [
            'router' => 'smart-student-stt',
            'latency_ms' => (int) round((microtime(true) - $STARTED) * 1000),
            'providers_tried' => count($attempts),
        ],
    ], 502);
}

stt_log($RUNTIME, [
    'provider' => $winner['id'],
    'ok' => true,
    'ms' => end($attempts)['ms'] ?? 0,
    'seconds' => round($seconds, 2),
    'chars' => mb_strlen($text, 'UTF-8'),
]);

stt_json([
    'ok' => true,
    'text' => $text,
    'provider' => $winner['id'],
    'model' => $winner['model'],
    'language' => $language,
    'duration_s' => round($seconds, 2),
    'no_speech' => $text === '',
    'attempts' => $attempts,
    'x_router' => [
        'router' => 'smart-student-stt',
        'latency_ms' => (int) round((microtime(true) - $STARTED) * 1000),
        'providers_tried' => count($attempts),
    ],
]);
