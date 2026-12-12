<?php
/**
 * Smart Student AI — Keyless OCR router
 *
 *   POST /ocr   { image_base64 | url, mime?, language? }  -> best text
 *   GET  /ocr?action=providers                            -> provider list
 *   GET  /ocr?action=ping                                 -> health
 *
 * The router fans out to several *free* OCR engines that need no account,
 * token or API key from the caller, scores every result and returns the
 * highest-quality text together with which engine won.
 *
 * Providers
 *   1. OCR.space "helloworld" demo key, engine 2 (neural, multilingual)
 *   2. OCR.space engine 1 (classic, sometimes better on clean scans)
 *   3. Local Tesseract CLI (only when the binary is installed on the host)
 *   4. Groq vision (server-side key from keys.php) — last-resort insurance
 *
 * Nothing in this file requires the app to hold a key.
 */

declare(strict_types=1);

error_reporting(E_ALL);
ini_set('display_errors', '0');
ini_set('log_errors', '1');

$CONFIG = require __DIR__ . '/config.php';

header('Access-Control-Allow-Origin: *');
header('Access-Control-Allow-Headers: Content-Type, Authorization, X-Requested-With');
header('Access-Control-Allow-Methods: GET, POST, OPTIONS');
header('Access-Control-Max-Age: 86400');
header('X-Content-Type-Options: nosniff');
header('Content-Type: application/json; charset=utf-8');

if (($_SERVER['REQUEST_METHOD'] ?? 'GET') === 'OPTIONS') {
    http_response_code(204);
    exit;
}

@set_time_limit(90);
ignore_user_abort(true);

const OCR_MAX_BYTES      = 12 * 1024 * 1024; // 12 MB of base64 payload
const OCR_TOTAL_BUDGET   = 55.0;            // seconds across all providers
const OCR_GOOD_ENOUGH    = 420.0;           // score that ends the search early
const OCR_MAX_CHARS      = 200000;

/* ------------------------------------------------------------------ */
/* Helpers                                                            */
/* ------------------------------------------------------------------ */

function o_json(array $data, int $code = 200): void
{
    http_response_code($code);
    echo json_encode($data, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES);
    exit;
}

function o_error(string $message, int $code = 400, string $type = 'invalid_request_error'): void
{
    o_json(['ok' => false, 'error' => ['message' => $message, 'type' => $type]], $code);
}

function o_body(): array
{
    $raw = file_get_contents('php://input');
    if ($raw === false || trim($raw) === '') {
        return is_array($_POST) ? $_POST : [];
    }
    $decoded = json_decode($raw, true);
    if (is_array($decoded)) {
        return $decoded;
    }
    // Allow classic form posts too.
    parse_str($raw, $form);
    return is_array($form) ? $form : [];
}

function o_str(array $src, string $key, string $default = ''): string
{
    return isset($src[$key]) && is_scalar($src[$key]) ? trim((string) $src[$key]) : $default;
}

function o_runtime_dir(): string
{
    $dir = __DIR__ . '/runtime';
    if (!is_dir($dir)) {
        @mkdir($dir, 0755, true);
    }
    return $dir;
}

/** Simple per-IP hourly quota so the public endpoint cannot be abused. */
function o_rate_limited(string $bucket, int $limit, int $window = 3600, ?string $keyOverride = null): bool
{
    $ip = $keyOverride ?? (string) ($_SERVER['REMOTE_ADDR'] ?? 'unknown');
    $file = o_runtime_dir() . '/ocr_rate.json';
    $fh = @fopen($file, 'c+');
    if (!$fh) {
        return false; // never block when the filesystem is not writable
    }
    try {
        @flock($fh, LOCK_EX);
        $raw = stream_get_contents($fh);
        $data = json_decode((string) $raw, true);
        if (!is_array($data)) {
            $data = [];
        }
        $now = time();
        // Drop stale buckets (each bucket keeps its own window).
        foreach ($data as $k => $v) {
            $span = (int) ($v['window'] ?? $window);
            if (!is_array($v) || ($now - (int) ($v['start'] ?? 0)) > $span) {
                unset($data[$k]);
            }
        }
        $key = $bucket . ':' . $ip;
        if (!isset($data[$key]) || ($now - (int) $data[$key]['start']) > $window) {
            $data[$key] = ['start' => $now, 'count' => 0, 'window' => $window];
        }
        $data[$key]['count'] = (int) $data[$key]['count'] + 1;
        $count = (int) $data[$key]['count'];
        @ftruncate($fh, 0);
        @rewind($fh);
        @fwrite($fh, json_encode($data));
        @fflush($fh);
        return $count > $limit;
    } finally {
        @flock($fh, LOCK_UN);
        @fclose($fh);
    }
}

/** Normalises OCR output: unifies newlines, trims trailing spaces, collapses blanks. */
/**
 * Vision models sometimes get stuck repeating a phrase. Collapse runs of
 * the same adjacent words so a loop cannot flood the result.
 */
function o_collapse_repeats(string $text): string
{
    $words = preg_split('/\s+/u', trim($text), -1, PREG_SPLIT_NO_EMPTY) ?: [];
    $n = count($words);
    if ($n < 6) {
        return $text;
    }
    $out = [];
    $i = 0;
    while ($i < $n) {
        $matched = false;
        // Smallest repeating unit first, so a 2x-phrase run collapses to one.
        for ($len = 2; $len <= 10; $len++) {
            if ($i + 2 * $len > $n) {
                continue;
            }
            $unit = array_slice($words, $i, $len);
            $next = array_slice($words, $i + $len, $len);
            if ($unit === $next) {
                foreach ($unit as $w) {
                    $out[] = $w;
                }
                $i += $len;
                while ($i + $len <= $n && array_slice($words, $i, $len) === $unit) {
                    $i += $len;
                }
                $matched = true;
                break;
            }
        }
        if (!$matched) {
            $out[] = $words[$i];
            $i++;
        }
    }
    return implode(' ', $out);
}

/** True when the model output is a repetition loop rather than real text. */
function o_degenerate(string $text): bool
{
    $words = preg_split('/\s+/u', trim($text), -1, PREG_SPLIT_NO_EMPTY) ?: [];
    $count = count($words);
    if ($count >= 40) {
        $unique = count(array_unique($words));
        if ($unique / $count < 0.25) {
            return true;
        }
    }
    $lines = preg_split('/\n+/u', trim($text), -1, PREG_SPLIT_NO_EMPTY) ?: [];
    if (count($lines) >= 4) {
        $uniqueLines = count(array_unique(array_map(static fn(string $l): string => trim($l), $lines)));
        if ($uniqueLines / count($lines) < 0.5) {
            return true;
        }
    }
    return false;
}

function o_clean(string $text): string
{
    $text = str_replace(["\r\n", "\r", "\xC2\xA0"], ["\n", "\n", ' '], $text);
    $text = o_collapse_repeats($text);
    $text = preg_replace('/[ \t]+/u', ' ', $text) ?? $text;
    $text = preg_replace('/\n{3,}/u', "\n\n", $text) ?? $text;
    $text = trim($text);
    if (mb_strlen($text) > OCR_MAX_CHARS) {
        $text = mb_substr($text, 0, OCR_MAX_CHARS);
    }
    return $text;
}

/**
 * Quality score for an OCR result. Rewards real content (letters, words),
 * penalises symbol soup and replacement glyphs. Higher is better.
 */
function o_score(string $text, string $lang): float
{
    $text = trim($text);
    if ($text === '') {
        return 0.0;
    }
    $len = mb_strlen($text);
    $letters = (int) preg_match_all('/[\p{L}\p{N}\p{M}]/u', $text);
    $words = count(preg_split('/\s+/u', $text, -1, PREG_SPLIT_NO_EMPTY) ?: []);
    $letterRatio = $letters / max(1, $len);

    $score = min($len, 6000) * 0.35
        + min($words, 1200) * 0.9
        + $letterRatio * 260;

    if ($lang === 'ar') {
        $arabic = (int) preg_match_all('/\p{Arabic}/u', $text);
        $score += min($arabic, 3000) * 0.45;
    } elseif ($lang === 'fr' || $lang === 'en') {
        $latin = (int) preg_match_all('/[\p{Latin}]/u', $text);
        $score += min($latin, 3000) * 0.3;
    }

    // Garbage penalties.
    $bad = (int) preg_match_all('/[\x{FFFD}\x{0000}-\x{0008}\x{000B}\x{000C}\x{000E}-\x{001F}]/u', $text);
    $score -= $bad * 4;
    $symbols = (int) preg_match_all('/[^\p{L}\p{N}\p{P}\p{M}\s]/u', $text);
    $score -= (int) ($symbols * 0.6);

    return round(max(0, $score), 2);
}

/** HTTP POST helper returning [status, body, elapsedMs, curlError]. */
function o_http(string $url, array $fields, int $timeout, array $headers = [], ?string $jsonBody = null): array
{
    if (!function_exists('curl_init')) {
        return [0, '', 0, 'cURL is not available on this host'];
    }
    $start = microtime(true);
    $ch = curl_init($url);
    $opts = [
        CURLOPT_RETURNTRANSFER => true,
        CURLOPT_TIMEOUT        => $timeout,
        CURLOPT_CONNECTTIMEOUT => min(10, $timeout),
        CURLOPT_FOLLOWLOCATION => true,
        CURLOPT_MAXREDIRS      => 2,
        CURLOPT_SSL_VERIFYPEER => true,
        CURLOPT_USERAGENT      => 'SmartStudentAI-OCR/1.0',
    ];
    if ($jsonBody !== null) {
        $opts[CURLOPT_POST] = true;
        $opts[CURLOPT_POSTFIELDS] = $jsonBody;
        $headers[] = 'Content-Type: application/json';
    } elseif ($fields) {
        $opts[CURLOPT_POST] = true;
        $opts[CURLOPT_POSTFIELDS] = http_build_query($fields);
    }
    if ($headers) {
        $opts[CURLOPT_HTTPHEADER] = $headers;
    }
    curl_setopt_array($ch, $opts);
    $body = curl_exec($ch);
    $status = (int) curl_getinfo($ch, CURLINFO_HTTP_CODE);
    $err = $body === false ? (curl_error($ch) ?: 'request failed') : null;
    curl_close($ch);
    return [$status, is_string($body) ? $body : '', (int) round((microtime(true) - $start) * 1000), $err];
}

/* ------------------------------------------------------------------ */
/* Providers                                                          */
/* ------------------------------------------------------------------ */

function o_lang_code(string $lang, bool $engine1 = false): string
{
    return match ($lang) {
        'ar' => 'ara',
        'fr' => 'fre',
        'en' => 'eng',
        default => $engine1 ? 'eng' : 'auto',
    };
}

/** OCR.space free endpoint (documented demo key, no signup needed). */
function o_ocrspace(string $dataUri, string $lang, int $engine, int $timeout, string $apiKey = 'helloworld'): array
{
    $fields = [
        'apikey'               => $apiKey !== '' ? $apiKey : 'helloworld',
        'base64Image'          => $dataUri,
        'language'             => o_lang_code($lang, $engine === 1),
        'isOverlayRequired'    => 'false',
        'detectOrientation'    => 'true',
        'scale'                => 'true',
        'OCREngine'            => (string) $engine,
    ];
    [$status, $body, $ms, $err] = o_http('https://api.ocr.space/parse/image', $fields, $timeout);
    if ($err !== null) {
        return ['ok' => false, 'error' => $err, 'ms' => $ms];
    }
    $decoded = json_decode($body, true);
    if (!is_array($decoded)) {
        return ['ok' => false, 'error' => 'OCR.space returned a non-JSON response (HTTP ' . $status . ')', 'ms' => $ms];
    }
    if (!empty($decoded['IsErroredOnProcessing'])) {
        $msg = $decoded['ErrorMessage'] ?? 'OCR.space could not read this image';
        if (is_array($msg)) {
            $msg = implode(' ', array_map('strval', $msg));
        }
        return ['ok' => false, 'error' => (string) $msg, 'ms' => $ms];
    }
    $parts = $decoded['ParsedResults'] ?? [];
    if (!is_array($parts)) {
        $parts = [];
    }
    $text = '';
    foreach ($parts as $part) {
        if (is_array($part) && isset($part['ParsedText'])) {
            $text .= (string) $part['ParsedText'] . "\n";
        }
    }
    return ['ok' => true, 'text' => o_clean($text), 'ms' => $ms];
}

/** Local Tesseract CLI, when the host happens to have it installed. */
function o_tesseract(string $binary, string $bytes, string $lang, int $timeout): array
{
    if (!function_exists('shell_exec') || !is_callable('shell_exec')) {
        return ['ok' => false, 'error' => 'shell_exec is disabled on this host', 'ms' => 0];
    }
    $start = microtime(true);
    $tmp = tempnam(sys_get_temp_dir(), 'ocr_');
    if ($tmp === false) {
        return ['ok' => false, 'error' => 'could not create a temp file', 'ms' => 0];
    }
    file_put_contents($tmp, $bytes);
    $langArg = match ($lang) {
        'ar' => 'ara+eng',
        'fr' => 'fra+eng',
        default => 'eng',
    };
    $cmd = escapeshellcmd($binary) . ' ' . escapeshellarg($tmp) . ' stdout -l ' . escapeshellarg($langArg)
        . ' --psm 3 2>/dev/null';
    $out = @shell_exec($cmd);
    @unlink($tmp);
    $ms = (int) round((microtime(true) - $start) * 1000);
    if (!is_string($out) || trim($out) === '') {
        return ['ok' => false, 'error' => 'Tesseract produced no text', 'ms' => $ms];
    }
    return ['ok' => true, 'text' => o_clean($out), 'ms' => $ms];
}

/** Prompt shared by every vision call. */
function o_vision_prompt(string $lang): string
{
    $langName = match ($lang) {
        'ar' => 'Arabic',
        'fr' => 'French',
        'en' => 'English',
        default => 'the original language',
    };
    $prompt = 'Read this image and return ONLY the text it contains, exactly as written, preserving line breaks and order. '
        . 'Do not translate, summarise, correct, modernise or add commentary. '
        . 'The text is most likely in ' . $langName . '.';
    if ($lang === 'ar' || $lang === 'auto') {
        $prompt .= ' If the text is Arabic, it may be from the Quran: keep every harakah/tashkeel '
            . '(fatha, damma, kasra, sukun, shadda, tanween, maddah, hamza forms) and every '
            . 'Quranic mark exactly as printed, including the ayah end marks (۝ ۞) and their '
            . 'numbers, which stay on the same line as their verse. Never strip, add or move '
            . 'diacritics, never replace Uthmani spelling with modern spelling, and do not merge '
            . 'or split lines unless the printed page does. Read right-to-left in line order.';
    }
    return $prompt;
}

/**
 * One vision request for one image region. Models are tried in order; a
 * repetition loop is rejected and, when time allows, retried warmer.
 */
function o_groq_tile(string $dataUri, string $lang, string $apiKey, int $timeout, array $models, int $maxTokens = 450): array
{
    $started = microtime(true);
    $errors = [];
    $fallback = null;
    $quotaHit = false;
    $prompt = o_vision_prompt($lang);

    $attempt = static function (string $model, float $temperature) use ($dataUri, $prompt, $apiKey, $timeout, $started, $maxTokens): array {
        $remaining = $timeout - (microtime(true) - $started);
        if ($remaining < 4) {
            return ['ok' => false, 'error' => 'time budget exhausted'];
        }
        $payload = json_encode([
            'model' => $model,
            'temperature' => $temperature,
            'frequency_penalty' => 0.3,
            'presence_penalty' => 0.2,
            'max_tokens' => $maxTokens,
            'messages' => [[
                'role' => 'user',
                'content' => [
                    ['type' => 'text', 'text' => $prompt],
                    ['type' => 'image_url', 'image_url' => ['url' => $dataUri]],
                ],
            ]],
        ], JSON_UNESCAPED_SLASHES);
        [$status, $body, , $err] = o_http(
            'https://api.groq.com/openai/v1/chat/completions',
            [],
            (int) max(4, min($remaining, 30)),
            ['Authorization: Bearer ' . $apiKey],
            is_string($payload) ? $payload : null
        );
        if ($err !== null) {
            return ['ok' => false, 'error' => $err];
        }
        $decoded = json_decode($body, true);
        $text = $decoded['choices'][0]['message']['content'] ?? '';
        if (!is_string($text) || trim($text) === '') {
            $apiError = $decoded['error']['message'] ?? ('HTTP ' . $status . ' with no text');
            return ['ok' => false, 'error' => (string) $apiError, 'status' => $status];
        }
        return ['ok' => true, 'text' => o_clean($text), 'raw' => $text];
    };

    foreach ($models as $model) {
        $r = $attempt($model, 0.0);
        if ($r['ok']) {
            if (!o_degenerate($r['raw'])) {
                return ['ok' => true, 'text' => $r['text'], 'model' => $model, 'ms' => (int) round((microtime(true) - $started) * 1000)];
            }
            $errors[] = $model . ': repetitive output';
            if ($fallback === null) {
                $fallback = $r['text'];
            }
            continue;
        }
        $errors[] = $model . ': ' . (string) $r['error'];
        if (($r['status'] ?? 0) === 401) {
            break;
        }
        // 429 is a shared per-minute quota: other models would fail too.
        if (($r['status'] ?? 0) === 429) {
            $quotaHit = true;
            break;
        }
    }

    // A warmer sample often breaks a repetition loop; try the best model once,
    // but never spend quota after a 429 already answered this minute.
    if (!$quotaHit && $models !== [] && ($timeout - (microtime(true) - $started)) > 8) {
        $r = $attempt($models[0], 0.5);
        if ($r['ok'] && !o_degenerate($r['raw'])) {
            return ['ok' => true, 'text' => $r['text'], 'model' => $models[0] . ' (retry)', 'ms' => (int) round((microtime(true) - $started) * 1000)];
        }
        if ($r['ok'] && $fallback === null) {
            $fallback = $r['text'];
        }
    }

    if (is_string($fallback) && trim($fallback) !== '') {
        return ['ok' => true, 'text' => $fallback, 'model' => 'fallback', 'warning' => 'repetitive output collapsed'];
    }
    return ['ok' => false, 'error' => 'vision failed: ' . implode(' | ', $errors), 'ms' => (int) round((microtime(true) - $started) * 1000)];
}

/** Split a tall page into overlapping horizontal bands, so no single call
 *  has to describe the whole page (which is where repetition loops start). */
function o_tile_data_uris(string $bytes, string $mime, int $maxTiles = 3): array
{
    $make = static function ($img, int $w, int $h, int $y, int $th): ?string {
        $tile = imagecreatetruecolor($w, $th);
        if ($tile === false) {
            return null;
        }
        imagecopy($tile, $img, 0, 0, 0, $y, $w, $th);
        ob_start();
        imagejpeg($tile, null, 90);
        $out = ob_get_clean();
        imagedestroy($tile);
        if (!is_string($out) || $out === '') {
            return null;
        }
        return 'data:image/jpeg;base64,' . base64_encode($out);
    };

    if (function_exists('imagecreatefromstring')) {
        $src = @imagecreatefromstring($bytes);
        if ($src !== false) {
            $w = imagesx($src);
            $h = imagesy($src);
            if ($h < 1100 || $w < 200) {
                imagedestroy($src);
                return [];
            }
            $tiles = min($maxTiles, max(2, (int) floor($h / 1000)));
            $overlap = (int) round($h * 0.06);
            $tileH = (int) ceil(($h + ($tiles - 1) * $overlap) / $tiles);
            $out = [];
            for ($i = 0; $i < $tiles; $i++) {
                $y = max(0, $i * ($tileH - $overlap));
                $th = min($tileH, $h - $y);
                if ($th < 120) {
                    break;
                }
                $uri = $make($src, $w, $h, $y, $th);
                if ($uri !== null) {
                    $out[] = $uri;
                }
                if ($y + $th >= $h) {
                    break;
                }
            }
            imagedestroy($src);
            return $out;
        }
    }

    if (class_exists('Imagick')) {
        try {
            $img = new Imagick();
            $img->readImageBlob($bytes);
            $w = $img->getImageWidth();
            $h = $img->getImageHeight();
            if ($h < 1100 || $w < 200) {
                return [];
            }
            $tiles = min($maxTiles, max(2, (int) floor($h / 1000)));
            $overlap = (int) round($h * 0.06);
            $tileH = (int) ceil(($h + ($tiles - 1) * $overlap) / $tiles);
            $out = [];
            for ($i = 0; $i < $tiles; $i++) {
                $y = max(0, $i * ($tileH - $overlap));
                $th = min($tileH, $h - $y);
                if ($th < 120) {
                    break;
                }
                $crop = clone $img;
                $crop->cropImage($w, $th, 0, $y);
                $crop->setImageFormat('jpeg');
                $crop->setImageCompressionQuality(90);
                $blob = $crop->getImageBlob();
                $crop->clear();
                if (is_string($blob) && $blob !== '') {
                    $out[] = 'data:image/jpeg;base64,' . base64_encode($blob);
                }
                if ($y + $th >= $h) {
                    break;
                }
            }
            $img->clear();
            return $out;
        } catch (Throwable $e) {
            return [];
        }
    }
    return [];
}

/** Join band results, dropping lines duplicated by the overlap. */
function o_merge_chunks(array $chunks): string
{
    $lines = [];
    foreach ($chunks as $chunk) {
        foreach (preg_split('/\n/u', trim($chunk)) ?: [] as $line) {
            $norm = trim(preg_replace('/\s+/u', ' ', $line) ?? $line);
            if ($norm === '') {
                continue;
            }
            $duplicate = false;
            for ($i = max(0, count($lines) - 2); $i < count($lines); $i++) {
                if ($lines[$i] === $norm) {
                    $duplicate = true;
                    break;
                }
            }
            if ($duplicate) {
                continue;
            }
            $lines[] = $norm;
        }
    }
    return implode("\n", $lines);
}

/** OCR a whole page: tiles when tall, one call otherwise. */
function o_groq_vision(string $bytes, string $mime, string $lang, string $apiKey, int $timeout, ?array $configModels = null): array
{
    if (trim($apiKey) === '') {
        return ['ok' => false, 'error' => 'no Groq key configured', 'ms' => 0];
    }
    $models = [
        'qwen/qwen3.8-27b',
        'meta-llama/llama-4-scout-17b-16e-instruct',
        'meta-llama/llama-4-maverick-17b-128e-instruct',
    ];
    if (is_array($configModels) && $configModels !== []) {
        $models = array_values(array_filter(array_map('strval', $configModels)));
    }

    $started = microtime(true);
    $deadline = $started + $timeout;
    $dataUri = 'data:' . $mime . ';base64,' . base64_encode($bytes);
    $tiles = o_tile_data_uris($bytes, $mime);
    if ($tiles === []) {
        $tiles = [$dataUri];
    }

    $chunks = [];
    $errors = [];
    $failedTiles = 0;
    foreach ($tiles as $index => $uri) {
        $remaining = $deadline - microtime(true);
        if ($remaining < 6) {
            $errors[] = 'tile ' . ($index + 1) . ': skipped, time budget exhausted';
            break;
        }
        $r = o_groq_tile($uri, $lang, $apiKey, (int) max(6, min($remaining, 40)), $models, 450);
        if ($r['ok']) {
            $chunks[] = (string) $r['text'];
        } else {
            $failedTiles++;
            $errors[] = 'tile ' . ($index + 1) . ': ' . (string) ($r['error'] ?? 'failed');
        }
    }

    if ($chunks === []) {
        return [
            'ok' => false,
            'error' => 'Groq vision failed: ' . implode(' | ', $errors),
            'ms' => (int) round((microtime(true) - $started) * 1000),
        ];
    }

    return [
        'ok' => true,
        'text' => o_merge_chunks($chunks),
        'ms' => (int) round((microtime(true) - $started) * 1000),
        'model' => 'qwen-tiles',
        'tiles' => count($tiles),
        'warning' => $failedTiles > 0 ? ($failedTiles . ' of ' . count($tiles) . ' page bands could not be read') : null,
    ];
}

/**
 * Rewrites any supported image to a sane-size JPEG before OCR. This makes
 * HEIC camera shots, transparent PNGs and huge photos work with every
 * provider, and keeps upstream requests small.
 */
function o_normalize_image(string $bytes, string $mime): array
{
    $jpeg = 'image/jpeg';

    if (class_exists('Imagick')) {
        try {
            $img = new Imagick();
            $img->readImageBlob($bytes);
            $img->setImageBackgroundColor('white');
            if (method_exists($img, 'mergeImageLayers')) {
                $img = $img->mergeImageLayers(Imagick::LAYERMETHOD_FLATTEN);
            }
            $w = $img->getImageWidth();
            $h = $img->getImageHeight();
            if ($w > 0 && $h > 0 && max($w, $h) > 2200) {
                $img->thumbnailImage(2200, 2200, true);
            }
            $img->setImageFormat('jpeg');
            $img->setImageCompressionQuality(90);
            $out = $img->getImageBlob();
            if (is_string($out) && $out !== '') {
                return [$out, $jpeg];
            }
        } catch (Throwable $e) {
            // Fall through to GD.
        }
    }

    if (!function_exists('imagecreatefromstring')) {
        return [$bytes, $mime];
    }
    $src = @imagecreatefromstring($bytes);
    if ($src === false) {
        return [$bytes, $mime];
    }
    $w = imagesx($src);
    $h = imagesy($src);
    if ($w <= 0 || $h <= 0) {
        imagedestroy($src);
        return [$bytes, $mime];
    }
    $scale = min(1.0, 2200 / max($w, $h));
    $nw = max(1, (int) round($w * $scale));
    $nh = max(1, (int) round($h * $scale));
    $dst = imagecreatetruecolor($nw, $nh);
    $white = imagecolorallocate($dst, 255, 255, 255);
    imagefilledrectangle($dst, 0, 0, $nw, $nh, $white);
    imagecopyresampled($dst, $src, 0, 0, 0, 0, $nw, $nh, $w, $h);
    ob_start();
    imagejpeg($dst, null, 90);
    $out = ob_get_clean();
    imagedestroy($dst);
    imagedestroy($src);
    if (!is_string($out) || $out === '') {
        return [$bytes, $mime];
    }
    return [$out, $jpeg];
}

/** Provider catalogue, in priority order. */
function o_providers(array $config): array
{
    $groq = trim((string) ($config['keys']['groq'] ?? ''));
    if ($groq !== '') {
        // A vision model reads the photo directly. No OCR engine runs in
        // between, so nothing rewrites or degrades the recognised text.
        return [[
            'id' => 'groq-vision', 'label' => 'Groq vision (photo → model)',
            'tier' => 'server-key', 'timeout' => 50, 'priority' => 5,
            'key' => $groq,
        ]];
    }

    // No vision key: fall back to classic OCR engines.
    $p = [
        [
            'id' => 'ocrspace-neural', 'label' => 'OCR.space · Neural (engine 2)',
            'tier' => 'keyless', 'timeout' => 30, 'priority' => 10,
        ],
        [
            'id' => 'ocrspace-classic', 'label' => 'OCR.space · Classic (engine 1)',
            'tier' => 'keyless', 'timeout' => 30, 'priority' => 20,
        ],
    ];

    $tesseract = null;
    $canShell = function_exists('shell_exec') && is_callable('shell_exec')
        && function_exists('escapeshellarg');
    if ($canShell) {
        try {
            foreach (['/usr/bin/tesseract', '/usr/local/bin/tesseract', '/opt/homebrew/bin/tesseract'] as $candidate) {
                if (function_exists('is_executable') && @is_executable($candidate)) {
                    $tesseract = $candidate;
                    break;
                }
            }
        } catch (Throwable $e) {
            $tesseract = null;
        }
    }
    if ($tesseract !== null) {
        $p[] = [
            'id' => 'tesseract-local', 'label' => 'Tesseract (local CLI)',
            'tier' => 'keyless', 'timeout' => 25, 'priority' => 30, 'bin' => $tesseract,
        ];
    }

    $ocrKey = trim((string) ($config['keys']['ocrspace'] ?? ''));
    foreach ($p as &$provider) {
        if (str_starts_with((string) ($provider['id'] ?? ''), 'ocrspace-')) {
            $provider['key'] = $ocrKey;
        }
    }
    unset($provider);

    return $p;
}

function o_stats(array $entry): void
{
    $file = o_runtime_dir() . '/ocr_stats.json';
    $fh = @fopen($file, 'c+');
    if (!$fh) {
        return;
    }
    try {
        @flock($fh, LOCK_EX);
        $raw = stream_get_contents($fh);
        $data = json_decode((string) $raw, true);
        if (!is_array($data)) {
            $data = ['total' => 0, 'providers' => [], 'recent' => []];
        }
        $data['total'] = (int) ($data['total'] ?? 0) + 1;
        $id = (string) ($entry['provider'] ?? 'none');
        $data['providers'][$id] = (int) ($data['providers'][$id] ?? 0) + 1;
        $recent = is_array($data['recent'] ?? null) ? $data['recent'] : [];
        array_unshift($recent, $entry);
        $data['recent'] = array_slice($recent, 0, 25);
        @ftruncate($fh, 0);
        @rewind($fh);
        @fwrite($fh, json_encode($data, JSON_UNESCAPED_UNICODE));
        @fflush($fh);
    } finally {
        @flock($fh, LOCK_UN);
        @fclose($fh);
    }
}

/* ------------------------------------------------------------------ */
/* Dispatch                                                           */
/* ------------------------------------------------------------------ */

$method = strtoupper($_SERVER['REQUEST_METHOD'] ?? 'GET');
$action = strtolower(trim((string) ($_GET['action'] ?? '')));
$in = o_body();

if ($action === 'ping' || ($method === 'GET' && $action === '')) {
    o_json([
        'ok' => true,
        'service' => 'smart-student-ai-ocr',
        'providers' => array_map(
            static fn(array $p): array => ['id' => $p['id'], 'label' => $p['label'], 'tier' => $p['tier']],
            o_providers($CONFIG)
        ),
        'time' => gmdate('c'),
    ]);
}

if ($action === 'providers') {
    // Never expose provider secrets to clients; only routing metadata.
    $public = [];
    foreach (o_providers($CONFIG) as $p) {
        $public[] = [
            'id' => (string) $p['id'],
            'label' => (string) $p['label'],
            'tier' => (string) ($p['tier'] ?? 'keyless'),
            'timeout' => (int) ($p['timeout'] ?? 30),
            'priority' => (int) ($p['priority'] ?? 99),
        ];
    }
    o_json(['ok' => true, 'providers' => $public]);
}

if ($method !== 'POST') {
    o_error('Method not allowed. Use POST with image_base64 or url.', 405, 'method_not_allowed');
}

$dataUri = '';
$bytes = '';

$base64 = o_str($in, 'image_base64');
if ($base64 === '') {
    $base64 = o_str($in, 'base64');
}
if ($base64 === '') {
    $base64 = o_str($in, 'image');
}
$url = o_str($in, 'url');

$mime = o_str($in, 'mime', 'image/jpeg');
if (!preg_match('#^image/[a-z0-9.+-]+$#i', $mime)) {
    $mime = 'image/jpeg';
}

if ($base64 !== '') {
    // Accept both raw base64 and a full data: URI.
    if (str_starts_with($base64, 'data:')) {
        $dataUri = $base64;
        $comma = strpos($base64, ',');
        $base64 = $comma === false ? '' : substr($base64, $comma + 1);
        if (preg_match('#^data:([^;]+);#', $dataUri, $m)) {
            $mime = $m[1];
        }
    } else {
        $dataUri = 'data:' . $mime . ';base64,' . $base64;
    }
    if (strlen($base64) > OCR_MAX_BYTES) {
        o_error('Image is too large. Please use an image under 8 MB.', 413, 'payload_too_large');
    }
    $bytes = base64_decode(preg_replace('/\s+/', '', $base64) ?? '', true) ?: '';
    if ($bytes === '') {
        o_error('image_base64 is not valid base64.', 400, 'bad_image');
    }
} elseif ($url !== '') {
    // Remote URLs are refused: they turn OCR into an SSRF primitive.
    o_error('Image URLs are not supported. Send image_base64 instead.', 400, 'url_not_supported');
} else {
    o_error('Send an image: POST {"image_base64": "...", "language": "ar"}', 400, 'missing_image');
}

$info = @getimagesizefromstring($bytes);
if (!is_array($info) || (int) $info[0] < 1 || (int) $info[1] < 1) {
    o_error('That image could not be read.', 400, 'bad_image');
}
if ((int) $info[0] * (int) $info[1] > 40000000) {
    o_error('Image dimensions are too large.', 413, 'image_too_large');
}

// Normalise once so every provider gets a decodable, small JPEG.
[$bytes, $mime] = o_normalize_image($bytes, $mime);
$dataUri = 'data:' . $mime . ';base64,' . base64_encode($bytes);

$lang = strtolower(o_str($in, 'language', o_str($in, 'lang', 'auto')));
$lang = in_array($lang, ['ar', 'fr', 'en'], true) ? $lang : 'auto';

// Two different limits: strict per-IP OCR quota, plus a softer global guard.
if (o_rate_limited('ocr', 120)) {
    o_error('Too many OCR requests from this device. Please wait a while.', 429, 'rate_limited');
}
// Global guard so public abuse cannot exhaust the shared vision quota.
if (o_rate_limited('ocr_global', 20, 300, 'global')) {
    o_error('The OCR service is busy right now. Please try again in a few minutes.', 429, 'rate_limited');
}

$providers = o_providers($CONFIG);
usort($providers, static fn(array $a, array $b): int => $a['priority'] <=> $b['priority']);

$deadline = microtime(true) + OCR_TOTAL_BUDGET;
$candidates = [];
$errors = [];

foreach ($providers as $p) {
    $remaining = $deadline - microtime(true);
    if ($remaining < 4) {
        $errors[$p['id']] = 'skipped: time budget exhausted';
        break;
    }
    $timeout = (int) max(4, min((int) $p['timeout'], (int) floor($remaining)));
    $started = microtime(true);

    switch ($p['id']) {
        case 'ocrspace-neural':
            $r = o_ocrspace($dataUri, $lang, 2, $timeout, (string) ($p['key'] ?? ''));
            break;
        case 'ocrspace-classic':
            $r = o_ocrspace($dataUri, $lang, 1, $timeout, (string) ($p['key'] ?? ''));
            break;
        case 'tesseract-local':
            $r = o_tesseract((string) $p['bin'], $bytes, $lang, $timeout);
            break;
        case 'groq-vision':
            $r = o_groq_vision($bytes, $mime, $lang, (string) $CONFIG['keys']['groq'], $timeout, $CONFIG['keys']['groq_vision_models'] ?? null);
            break;
        default:
            continue 2;
    }

    $ms = (int) $r['ms'] ?? (int) round((microtime(true) - $started) * 1000);
    if (empty($r['ok'])) {
        $errors[$p['id']] = (string) ($r['error'] ?? 'failed');
        continue;
    }

    $text = (string) ($r['text'] ?? '');
    $score = o_score($text, $lang);
    $candidates[] = [
        'provider' => $p['id'],
        'label' => $p['label'],
        'tier' => $p['tier'],
        'score' => $score,
        'chars' => mb_strlen($text),
        'ms' => $ms,
        'text' => $text,
    ];

    // A strong keyless result is enough: stop paying for more requests.
    if ($score >= OCR_GOOD_ENOUGH && $p['tier'] === 'keyless') {
        break;
    }
    // Once two keyless engines agree on a plausible text, extra providers only
    // add latency (the server-keyed vision model is a last resort).
    if ($p['tier'] === 'keyless' && count($candidates) >= 2 && $score >= 220) {
        break;
    }
}

if (!$candidates) {
    o_stats([
        'provider' => 'none', 'score' => 0, 'chars' => 0,
        'lang' => $lang, 'at' => gmdate('c'), 'errors' => $errors,
    ]);
    o_json([
        'ok' => false,
        'error' => [
            'message' => 'Every OCR engine failed. Please try a clearer photo.',
            'type' => 'ocr_failed',
            'details' => $errors,
        ],
    ], 502);
}

usort($candidates, static fn(array $a, array $b): int => $b['score'] <=> $a['score']);
$best = $candidates[0];

o_stats([
    'provider' => $best['provider'], 'score' => $best['score'],
    'chars' => $best['chars'], 'lang' => $lang, 'at' => gmdate('c'),
    'tried' => array_column($candidates, 'provider'),
]);

o_json([
    'ok' => true,
    'text' => $best['text'],
    'provider' => $best['provider'],
    'provider_label' => $best['label'],
    'score' => $best['score'],
    'language' => $lang,
    'elapsed_ms' => array_sum(array_column($candidates, 'ms')),
    'candidates' => array_map(
        static fn(array $c): array => [
            'provider' => $c['provider'], 'score' => $c['score'],
            'chars' => $c['chars'], 'ms' => $c['ms'],
        ],
        $candidates
    ),
    'errors' => $errors,
    'tiles' => $r['tiles'] ?? null,
    'vision_model' => $r['model'] ?? null,
    'warning' => $r['warning'] ?? null,
]);