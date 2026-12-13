<?php
declare(strict_types=1);

/**
 * Download relay for release assets.
 *
 * The app fetches release assets from GitHub. Some school/corporate networks
 * block or break that host while smart.chrif.net stays reachable, so this
 * endpoint streams the exact same bytes through the site.
 *
 * Usage: download.php?url=<percent-encoded GitHub release asset URL>
 * Only GitHub release assets of this repository are accepted.
 */

$url = isset($_GET['url']) && is_string($_GET['url']) ? $_GET['url'] : '';
$parts = parse_url($url);
$scheme = strtolower((string) ($parts['scheme'] ?? ''));
$host = strtolower((string) ($parts['host'] ?? ''));
$path = (string) ($parts['path'] ?? '');
$allowed = $scheme === 'https'
    && $host === 'github.com'
    && str_starts_with($path, '/m9cherif/smart3/releases/download/')
    && preg_match('/\.(apk|exe|delta)$/i', $path) === 1;

if (!$allowed || !function_exists('curl_init')) {
    http_response_code(400);
    header('Content-Type: text/plain; charset=utf-8');
    echo 'Invalid download link.';
    exit;
}

@ini_set('zlib.output_compression', 'Off');
@ini_set('output_buffering', 'Off');
set_time_limit(0);
while (ob_get_level() > 0) {
    ob_end_clean();
}

$status = 0;
$lengthSent = false;
$started = false;

$ch = curl_init($url);
if ($ch === false) {
    http_response_code(502);
    header('Content-Type: text/plain; charset=utf-8');
    echo 'Upstream unavailable.';
    exit;
}

curl_setopt_array($ch, [
    CURLOPT_FOLLOWLOCATION => true,
    CURLOPT_MAXREDIRS => 5,
    CURLOPT_CONNECTTIMEOUT => 15,
    CURLOPT_TIMEOUT => 600,
    CURLOPT_ENCODING => '',
    CURLOPT_HTTPHEADER => ['User-Agent: SmartStudentAI-Updater/1.0'],
    CURLOPT_HEADERFUNCTION => function ($ch, string $header) use (&$status, &$lengthSent): int {
        if (preg_match('~^HTTP/\S+\s+(\d{3})~', $header, $m)) {
            $status = (int) $m[1];
            if ($status >= 200 && $status < 300) {
                http_response_code($status);
                header('Content-Type: application/octet-stream');
                header('X-Content-Type-Options: nosniff');
                header('Cache-Control: no-store');
            }
            return strlen($header);
        }
        if (stripos($header, 'content-length:') === 0
            && $status >= 200 && $status < 300 && !$lengthSent) {
            $len = trim(substr($header, 15));
            if ($len !== '' && ctype_digit($len)) {
                header('Content-Length: ' . $len);
                $lengthSent = true;
            }
        }
        return strlen($header);
    },
    CURLOPT_WRITEFUNCTION => function ($ch, string $chunk) use (&$status, &$started): int {
        if ($status < 200 || $status >= 300) {
            return strlen($chunk);
        }
        $started = true;
        echo $chunk;
        @flush();
        return strlen($chunk);
    },
]);

curl_exec($ch);
$error = curl_error($ch);
curl_close($ch);

if (!$started) {
    http_response_code($status >= 400 ? $status : 502);
    header('Content-Type: text/plain; charset=utf-8');
    echo $error !== '' ? 'Upstream download failed.' : 'Asset unavailable.';
}
