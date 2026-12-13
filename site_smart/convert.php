<?php
/**
 * Smart Student AI — Keyless document-to-text router
 *
 *   POST /convert   multipart/form-data: file=@document
 *                   or application/json: {filename, data_base64}
 *   GET  /convert?action=ping  -> health
 *
 * Supported: PDF (digital text), DOCX, ODT, legacy DOC (Word 97-2003).
 * No API key, no external service: everything runs on this host.
 */

declare(strict_types=1);

error_reporting(E_ALL);
ini_set('display_errors', '0');
ini_set('log_errors', '1');

header('Access-Control-Allow-Origin: *');
header('Access-Control-Allow-Headers: Content-Type, Authorization, X-Requested-With, X-Filename');
header('Access-Control-Allow-Methods: GET, POST, OPTIONS');
header('Access-Control-Max-Age: 86400');
header('X-Content-Type-Options: nosniff');
header('Content-Type: application/json; charset=utf-8');

if (($_SERVER['REQUEST_METHOD'] ?? 'GET') === 'OPTIONS') {
    http_response_code(204);
    exit;
}

@set_time_limit(60);
ignore_user_abort(true);

const CV_MAX_BYTES        = 20971520;   // 20 MB upload
const CV_MAX_XML_BYTES    = 62914560;   // 60 MB per XML part
const CV_MAX_TEXT_CHARS   = 400000;     // returned text cap
const CV_MAX_PDF_DECODED  = 134217728;  // 128 MB decoded streams in total

function cv_json(array $data, int $code = 200): void
{
    http_response_code($code);
    echo json_encode($data, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES);
    exit;
}

function cv_error(string $message, int $code = 400, string $type = 'bad_request'): void
{
    cv_json(['ok' => false, 'error' => ['message' => $message, 'type' => $type, 'code' => $code]], $code);
}

function cv_rate_limited(string $bucket, int $perIp, int $global, int $window): bool
{
    $fh = @fopen(__DIR__ . '/runtime/convert_rate.json', 'c+');
    if (!$fh) {
        return false;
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
        $limits = ['all' => $global, $bucket . '|' . $ip => $perIp];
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

function cv_utf8(string $s): string
{
    if ($s === '' || preg_match('//u', $s)) {
        return $s;
    }
    $fixed = @iconv('Windows-1252', 'UTF-8//IGNORE', $s);
    if (!is_string($fixed) || $fixed === '') {
        $fixed = @iconv('UTF-8', 'UTF-8//IGNORE', $s);
    }
    return is_string($fixed) ? $fixed : '';
}

function cv_reverse_utf8(string $s): string
{
    $chars = preg_split('//u', $s, -1, PREG_SPLIT_NO_EMPTY);
    if (!is_array($chars)) {
        return $s;
    }
    return implode('', array_reverse($chars));
}

function cv_fix_rtl(string $text): string
{
    $lines = preg_split('/\n/', $text) ?: [];
    foreach ($lines as $i => $line) {
        $rtl = preg_match_all('/[\x{0600}-\x{06FF}\x{0750}-\x{077F}\x{08A0}-\x{08FF}\x{FB50}-\x{FDFF}\x{FE70}-\x{FEFF}]/u', $line) ?: 0;
        $latin = preg_match_all('/[A-Za-z]/', $line) ?: 0;
        if ($rtl < 3 || $rtl < $latin * 2) {
            continue;
        }
        $rev = cv_reverse_utf8($line);
        $rev = preg_replace_callback('/[A-Za-z0-9\x{00C0}-\x{024F}]+/u', static function ($m) {
            return cv_reverse_utf8($m[0]);
        }, $rev) ?? $rev;
        $lines[$i] = $rev;
    }
    return implode("\n", $lines);
}

function cv_clean(string $t): string
{
    $t = cv_utf8($t);
    $t = str_replace(["\r\n", "\r"], "\n", $t);
    $t = preg_replace('/[\x00-\x08\x0B\x0C\x0E-\x1F\x7F]/u', '', $t) ?? $t;
    $t = preg_replace('/[ \t]+\n/', "\n", $t) ?? $t;
    $t = preg_replace('/\n{3,}/', "\n\n", $t) ?? $t;
    if (class_exists('Normalizer')) {
        $normalized = @Normalizer::normalize($t, Normalizer::FORM_KC);
        if (is_string($normalized) && $normalized !== '') {
            $t = $normalized;
        }
    }
    $t = trim($t);
    if ($t !== '' && mb_strlen($t, 'UTF-8') > CV_MAX_TEXT_CHARS) {
        $t = mb_substr($t, 0, CV_MAX_TEXT_CHARS, 'UTF-8');
    }
    return $t;
}

/* ---------------- DOCX / ODT ---------------- */

function cv_zip_text(string $tmp, string $kind): string
{
    $zip = new ZipArchive();
    if ($zip->open($tmp) !== true) {
        cv_error('That document is damaged or not a valid archive.', 400, 'bad_archive');
    }
    try {
        if ($zip->numFiles > 5000) {
            cv_error('Document contains too many parts.', 413, 'too_complex');
        }
        if ($kind === 'docx') {
            $entry = 'word/document.xml';
            if ($zip->locateName($entry) === false) {
                cv_error('This .docx has no readable document body.', 422, 'no_text');
            }
            $xml = cv_zip_read($zip, $entry);
            $t = str_replace(
                ['<w:tab/>', '<w:tab />', '<w:br/>', '<w:br />', '<w:cr/>', '<w:cr />', '</w:p>', '</w:tr>', '</w:tc>'],
                ["\t", "\t", "\n", "\n", "\n", "\n", "\n", "\n", "\t"],
                $xml
            );
            $t = preg_replace('/<w:instrText[^>]*>.*?<\/w:instrText>/s', '', $t) ?? $t;
            $t = strip_tags($t);
        } else {
            $entry = 'content.xml';
            if ($zip->locateName($entry) === false) {
                cv_error('This .odt has no readable document body.', 422, 'no_text');
            }
            $xml = cv_zip_read($zip, $entry);
            $t = str_replace(
                ['<text:tab/>', '<text:tab />', '<text:line-break/>', '<text:line-break />', '</text:p>', '</text:h>', '</table:table-cell>', '</table:table-row>', '<text:s/>'],
                ["\t", "\t", "\n", "\n", "\n", "\n", "\t", "\n", ' '],
                $xml
            );
            $t = strip_tags($t);
        }
    } finally {
        $zip->close();
    }
    return html_entity_decode($t ?? '', ENT_QUOTES | ENT_XML1, 'UTF-8');
}

function cv_zip_read(ZipArchive $zip, string $entry): string
{
    $stat = $zip->statName($entry);
    if (!is_array($stat) || (int) $stat['size'] > CV_MAX_XML_BYTES) {
        cv_error('Document body is too large.', 413, 'too_large');
    }
    $xml = $zip->getFromName($entry);
    if (!is_string($xml) || $xml === '') {
        cv_error('Document body is empty.', 422, 'no_text');
    }
    return $xml;
}

/* ---------------- PDF ---------------- */

function cv_ascii85(string $in): ?string
{
    $in = preg_replace('/\s+/', '', $in) ?? '';
    if (substr($in, 0, 2) === '<~') {
        $in = substr($in, 2);
    }
    $end = strpos($in, '~>');
    if ($end !== false) {
        $in = substr($in, 0, $end);
    }
    $out = '';
    $group = [];
    $len = strlen($in);
    for ($i = 0; $i < $len; $i++) {
        $c = $in[$i];
        if ($c === 'z' && $group === []) {
            $out .= "\x00\x00\x00\x00";
            continue;
        }
        $v = ord($c) - 33;
        if ($v < 0 || $v > 84) {
            return null;
        }
        $group[] = $v;
        if (count($group) === 5) {
            $n = (((($group[0] * 85 + $group[1]) * 85 + $group[2]) * 85 + $group[3]) * 85 + $group[4]);
            $out .= pack('N', $n & 0xFFFFFFFF);
            $group = [];
        }
    }
    $c = count($group);
    if ($c > 1) {
        while (count($group) < 5) {
            $group[] = 84;
        }
        $n = (((($group[0] * 85 + $group[1]) * 85 + $group[2]) * 85 + $group[3]) * 85 + $group[4]);
        $out .= substr(pack('N', $n & 0xFFFFFFFF), 0, $c - 1);
    }
    return $out;
}

function cv_pdf_unescape(string $s): string
{
    $out = '';
    $len = strlen($s);
    for ($i = 0; $i < $len; $i++) {
        $c = $s[$i];
        if ($c !== '\\') {
            $out .= $c;
            continue;
        }
        if (++$i >= $len) {
            break;
        }
        $e = $s[$i];
        switch ($e) {
            case 'n': $out .= "\n"; break;
            case 'r': $out .= "\r"; break;
            case 't': $out .= "\t"; break;
            case 'b': $out .= "\x08"; break;
            case 'f': $out .= "\x0C"; break;
            case '(': $out .= '('; break;
            case ')': $out .= ')'; break;
            case '\\': $out .= '\\'; break;
            case "\n": break;
            case "\r":
                if (($s[$i + 1] ?? '') === "\n") {
                    $i++;
                }
                break;
            default:
                if (preg_match('/[0-7]/', $e)) {
                    $oct = $e;
                    for ($k = 0; $k < 2; $k++) {
                        $nx = $s[$i + 1] ?? '';
                        if ($nx !== '' && preg_match('/[0-7]/', $nx)) {
                            $oct .= $nx;
                            $i++;
                        } else {
                            break;
                        }
                    }
                    $out .= chr(octdec($oct) & 0xFF);
                } else {
                    $out .= $e;
                }
        }
    }
    return $out;
}

function cv_utf16be_hex(string $hex): string
{
    $hex = preg_replace('/[^0-9A-Fa-f]/', '', $hex) ?? '';
    if ($hex === '') {
        return '';
    }
    if (strlen($hex) % 2) {
        $hex .= '0';
    }
    $raw = hex2bin($hex);
    if (!is_string($raw) || $raw === '') {
        return '';
    }
    $u = @iconv('UTF-16BE', 'UTF-8//IGNORE', $raw);
    return is_string($u) ? $u : cv_utf8($raw);
}

function cv_utf16be_add(string $hex, int $delta): string
{
    $hex = preg_replace('/[^0-9A-Fa-f]/', '', $hex) ?? '';
    if (strlen($hex) % 2) {
        $hex .= '0';
    }
    $raw = hex2bin($hex);
    if (!is_string($raw) || $raw === '') {
        return $hex;
    }
    $units = array_values(unpack('n*', $raw) ?: []);
    if ($units === []) {
        return $hex;
    }
    $units[count($units) - 1] = ($units[count($units) - 1] + $delta) & 0xFFFF;
    $out = '';
    foreach ($units as $u) {
        $out .= pack('n', $u);
    }
    return strtoupper(bin2hex($out));
}

function cv_score(string $s): float
{
    if ($s === '') {
        return -1000.0;
    }
    $letters = preg_match_all('/\p{L}/u', $s) ?: 0;
    $marks = preg_match_all('/\p{M}/u', $s) ?: 0;
    $spaces = preg_match_all('/\s/u', $s) ?: 0;
    $bad = preg_match_all('/[\p{Cc}\p{Co}\p{Cn}\p{Cf}]/u', $s) ?: 0;
    return $letters + 0.3 * $marks + 0.1 * $spaces - 4.0 * $bad;
}

function cv_map_apply(string $bytes, array $cmap, int $codeLen): ?string
{
    if ($codeLen < 1 || $codeLen > 4) {
        return null;
    }
    $len = strlen($bytes);
    if ($len === 0 || $len % $codeLen !== 0) {
        return null;
    }
    $out = '';
    for ($i = 0; $i < $len; $i += $codeLen) {
        $key = $codeLen . ':' . strtoupper(bin2hex(substr($bytes, $i, $codeLen)));
        if (!isset($cmap[$key])) {
            return null;
        }
        $out .= $cmap[$key];
    }
    return $out;
}

function cv_pdf_best_decode(string $bytes, array $cmaps, bool $isHex): string
{
    $candidates = [cv_utf8($bytes)];
    if ($isHex) {
        $candidates[] = cv_utf16be_hex($bytes);
    }
    foreach ($cmaps as $cmap) {
        foreach ($cmap['lens'] as $l) {
            $t = cv_map_apply($bytes, $cmap['map'], $l);
            if ($t !== null) {
                $candidates[] = $t;
            }
        }
    }
    $best = $candidates[0] ?? '';
    $bestScore = -1e9;
    foreach ($candidates as $c) {
        $score = cv_score($c);
        if ($score > $bestScore) {
            $bestScore = $score;
            $best = $c;
        }
    }
    return $best;
}

function cv_pdf_parse_cmap(string $s): ?array
{
    if (strpos($s, 'begincmap') === false) {
        return null;
    }
    $lens = [];
    if (preg_match('~begincodespacerange(.*?)endcodespacerange~s', $s, $cs)) {
        if (preg_match_all('~<([0-9A-Fa-f]+)>~', $cs[1], $mm)) {
            foreach ($mm[1] as $h) {
                $l = intdiv(strlen($h), 2);
                if ($l >= 1 && $l <= 4) {
                    $lens[$l] = true;
                }
            }
        }
    }
    if ($lens === []) {
        $lens = [1 => true, 2 => true];
    }
    $map = [];
    $budget = 200000;
    if (preg_match_all('~beginbfchar(.*?)endbfchar~s', $s, $blocks)) {
        foreach ($blocks[1] as $block) {
            if ($budget <= 0) {
                break;
            }
            if (preg_match_all('~<([0-9A-Fa-f]+)>\s*<([0-9A-Fa-f]*)>~', $block, $pairs, PREG_SET_ORDER)) {
                foreach ($pairs as $pair) {
                    $srcLen = strlen($pair[1]) / 2;
                    if ($srcLen < 1 || $srcLen > 4) {
                        continue;
                    }
                    $map[$srcLen . ':' . strtoupper($pair[1])] = cv_utf16be_hex($pair[2]);
                    if (--$budget <= 0) {
                        break 2;
                    }
                }
            }
        }
    }
    if ($budget > 0 && preg_match_all('~beginbfrange(.*?)endbfrange~s', $s, $blocks)) {
        foreach ($blocks[1] as $block) {
            if (!preg_match_all('~<([0-9A-Fa-f]+)>\s*<([0-9A-Fa-f]+)>\s*(<([0-9A-Fa-f]+)>|\[(.*?)\])~s', $block, $ranges, PREG_SET_ORDER)) {
                continue;
            }
            foreach ($ranges as $r) {
                $srcLen = strlen($r[1]) / 2;
                if ($srcLen < 1 || $srcLen > 4) {
                    continue;
                }
                $lo = hexdec($r[1]);
                $hi = hexdec($r[2]);
                if ($hi < $lo || $hi - $lo > 65535) {
                    continue;
                }
                if (($r[3][0] ?? '') === '<') {
                    $startHex = $r[4];
                    for ($code = $lo; $code <= $hi; $code++) {
                        $map[$srcLen . ':' . strtoupper(str_pad(dechex($code), $srcLen * 2, '0', STR_PAD_LEFT))]
                            = cv_utf16be_hex(cv_utf16be_add($startHex, $code - $lo));
                        if (--$budget <= 0) {
                            break 3;
                        }
                    }
                } else {
                    if (preg_match_all('~<([0-9A-Fa-f]*)>~', $r[5], $dst)) {
                        foreach ($dst[1] as $k => $d) {
                            $code = $lo + $k;
                            if ($code > $hi) {
                                break;
                            }
                            $map[$srcLen . ':' . strtoupper(str_pad(dechex($code), $srcLen * 2, '0', STR_PAD_LEFT))]
                                = cv_utf16be_hex($d);
                            if (--$budget <= 0) {
                                break 3;
                            }
                        }
                    }
                }
            }
        }
    }
    if ($map === []) {
        return null;
    }
    return ['lens' => array_keys($lens), 'map' => $map];
}

function cv_pdf_streams(string $bytes): Generator
{
    $off = 0;
    $decodedTotal = 0;
    $len = strlen($bytes);
    while ($off < $len && ($s = strpos($bytes, 'stream', $off)) !== false) {
        $objStart = 0;
        $lastEnd = strrpos(substr($bytes, 0, $s), 'endobj');
        if ($lastEnd !== false) {
            $objStart = $lastEnd + 6;
        }
        $dict = substr($bytes, $objStart, $s - $objStart);
        $start = $s + 6;
        if (substr($bytes, $start, 2) === "\r\n") {
            $start += 2;
        } elseif (($bytes[$start] ?? '') === "\n" || ($bytes[$start] ?? '') === "\r") {
            $start += 1;
        }
        $e = strpos($bytes, 'endstream', $start);
        if ($e === false) {
            break;
        }
        $data = substr($bytes, $start, $e - $start);
        $off = $e + 9;
        if ($data === '' || strlen($data) > 41943040) {
            continue;
        }
        $decoded = null;
        $flate = stripos($dict, 'FlateDecode') !== false;
        $a85 = stripos($dict, 'ASCII85Decode') !== false;
        if ($a85) {
            $decoded = cv_ascii85($data);
            $data = is_string($decoded) ? $decoded : $data;
            $decoded = null;
        }
        if ($flate) {
            $decoded = @gzuncompress($data);
            if ($decoded === false) {
                $decoded = @gzinflate($data);
            }
        }
        if ((!is_string($decoded) || $decoded === '') && $a85 === false
            && preg_match('/^[\x20-\x7E\r\n\t]{8,}$/', $data)) {
            $decoded = cv_ascii85($data);
        }
        if (!is_string($decoded) || $decoded === '') {
            continue;
        }
        $decodedTotal += strlen($decoded);
        if ($decodedTotal > CV_MAX_PDF_DECODED) {
            break;
        }
        yield $decoded;
    }
}

function cv_pdf_text_block(string $block, array $cmaps): string
{
    $block = preg_replace('/\b(?:Td|TD|T\*)\b/', "\n", $block) ?? $block;
    $lines = preg_split('/\n/', $block) ?: [];
    $out = [];
    foreach ($lines as $line) {
        if (!preg_match_all('/\((?:\\\\.|[^\\\\()])*\)|<[0-9A-Fa-f\s]+>/s', $line, $m)) {
            continue;
        }
        $parts = [];
        foreach ($m[0] as $tok) {
            if ($tok[0] === '(') {
                $parts[] = cv_pdf_best_decode(cv_pdf_unescape(substr($tok, 1, -1)), $cmaps, false);
            } else {
                $hex = preg_replace('/[^0-9A-Fa-f]/', '', $tok) ?? '';
                if (strlen($hex) % 2) {
                    $hex .= '0';
                }
                $raw = hex2bin($hex);
                if (is_string($raw) && $raw !== '') {
                    $parts[] = cv_pdf_best_decode($raw, $cmaps, true);
                }
            }
        }
        $txt = implode('', $parts);
        if (trim($txt) !== '') {
            $out[] = $txt;
        }
    }
    return implode("\n", $out);
}

function cv_pdf_scan(string $bytes): string
{
    $cmaps = [];
    foreach (cv_pdf_streams($bytes) as $decoded) {
        if (strpos($decoded, 'begincmap') === false) {
            continue;
        }
        $cmap = cv_pdf_parse_cmap($decoded);
        if ($cmap !== null) {
            $cmaps[] = $cmap;
        }
        if (count($cmaps) >= 64) {
            break;
        }
    }

    $out = [];
    foreach (cv_pdf_streams($bytes) as $decoded) {
        if (strpos($decoded, 'begincmap') !== false) {
            continue;
        }
        if (strpos($decoded, 'BT') === false && stripos($decoded, 'Tj') === false && stripos($decoded, 'TJ') === false) {
            continue;
        }
        if (preg_match_all('/BT(.*?)ET/s', $decoded, $blocks)) {
            foreach ($blocks[1] as $block) {
                $t = cv_pdf_text_block($block, $cmaps);
                if ($t !== '') {
                    $out[] = $t;
                }
            }
        }
    }
    return implode("\n", $out);
}

/* ---------------- Legacy DOC (Word 97-2003, OLE2) ---------------- */

function cv_ole_streams(string $bytes): ?array
{
    if (strlen($bytes) < 512 || strncmp($bytes, "\xD0\xCF\x11\xE0\xA1\xB1\x1A\xE1", 8) !== 0) {
        return null;
    }
    $ssz = 1 << (ord($bytes[0x1E]) | (ord($bytes[0x1F]) << 8));
    if ($ssz < 128 || $ssz > 65536) {
        return null;
    }
    $numFat = unpack('V', substr($bytes, 0x2C, 4))[1];
    $dirStart = unpack('V', substr($bytes, 0x30, 4))[1];
    $cutoff = unpack('V', substr($bytes, 0x38, 4))[1];
    $miniFatStart = unpack('V', substr($bytes, 0x3C, 4))[1];
    $miniFatCount = unpack('V', substr($bytes, 0x40, 4))[1];
    $difatStart = unpack('V', substr($bytes, 0x44, 4))[1];
    $difatCount = unpack('V', substr($bytes, 0x48, 4))[1];
    $sector = static function (int $id) use ($bytes, $ssz): string {
        return substr($bytes, 512 + $id * $ssz, $ssz);
    };
    $difat = [];
    for ($i = 0; $i < 109; $i++) {
        $v = unpack('V', substr($bytes, 0x4C + $i * 4, 4))[1];
        if ($v !== 0xFFFFFFFF) {
            $difat[] = $v;
        }
    }
    $next = $difatStart;
    for ($i = 0; $i < $difatCount && $next !== 0xFFFFFFFF && $next !== 0xFFFFFFFE; $i++) {
        $sec = $sector($next);
        for ($j = 0; $j < intdiv($ssz, 4) - 1; $j++) {
            $v = unpack('V', substr($sec, $j * 4, 4))[1];
            if ($v !== 0xFFFFFFFF) {
                $difat[] = $v;
            }
        }
        $next = unpack('V', substr($sec, $ssz - 4, 4))[1];
    }
    if (count($difat) > $numFat) {
        $difat = array_slice($difat, 0, $numFat);
    }
    $fat = [];
    foreach ($difat as $fs) {
        $sec = $sector($fs);
        for ($j = 0; $j < intdiv($ssz, 4); $j++) {
            $fat[] = unpack('V', substr($sec, $j * 4, 4))[1];
        }
    }
    $chain = static function (int $start, array $map): array {
        $ids = [];
        $seen = [];
        $id = $start;
        while ($id !== 0xFFFFFFFE && $id !== 0xFFFFFFFF && $id < count($map) && !isset($seen[$id])) {
            $seen[$id] = true;
            $ids[] = $id;
            $id = $map[$id];
        }
        return $ids;
    };
    $readChain = static function (int $start, int $size, array $map) use ($chain, $sector): string {
        if ($size <= 0) {
            return '';
        }
        $out = '';
        foreach ($chain($start, $map) as $id) {
            $out .= $sector($id);
            if (strlen($out) >= $size) {
                break;
            }
        }
        return substr($out, 0, $size);
    };
    $readMini = static function (int $start, int $size, array $miniFat, string $miniData) use ($chain): string {
        if ($size <= 0) {
            return '';
        }
        $out = '';
        foreach ($chain($start, $miniFat) as $id) {
            $out .= substr($miniData, $id * 64, 64);
            if (strlen($out) >= $size) {
                break;
            }
        }
        return substr($out, 0, $size);
    };
    $dir = $readChain($dirStart, 1 << 20, $fat);
    $entries = [];
    $rootStart = 0xFFFFFFFE;
    $rootSize = 0;
    for ($p = 0; $p + 128 <= strlen($dir); $p += 128) {
        $nameLen = unpack('v', substr($dir, $p + 0x40, 2))[1];
        $type = ord($dir[$p + 0x42]);
        if ($nameLen < 2 || $nameLen > 64 || $type === 0) {
            continue;
        }
        $name = @iconv('UTF-16LE', 'UTF-8//IGNORE', substr($dir, $p, $nameLen - 2));
        if (!is_string($name) || $name === '') {
            continue;
        }
        $start = unpack('V', substr($dir, $p + 0x74, 4))[1];
        $size = unpack('V', substr($dir, $p + 0x78, 4))[1];
        if ($type === 5) {
            $rootStart = $start;
            $rootSize = $size;
        } elseif ($type === 2) {
            $entries[$name] = ['start' => $start, 'size' => $size];
        }
    }
    $miniData = '';
    $miniFat = [];
    if ($rootStart !== 0xFFFFFFFE && $rootSize > 0) {
        $miniData = $readChain($rootStart, $rootSize, $fat);
        $mf = $miniFatCount > 0 ? $readChain($miniFatStart, max(1, $miniFatCount) * $ssz, $fat) : '';
        for ($i = 0; $i + 4 <= strlen($mf); $i += 4) {
            $miniFat[] = unpack('V', substr($mf, $i, 4))[1];
        }
    }
    $streams = [];
    foreach ($entries as $name => $m) {
        $isMini = $m['size'] < $cutoff && $name !== 'Root Entry';
        $streams[$name] = $isMini
            ? $readMini($m['start'], $m['size'], $miniFat, $miniData)
            : $readChain($m['start'], $m['size'], $fat);
    }
    return $streams;
}

function cv_doc_text(string $bytes): string
{
    $streams = cv_ole_streams($bytes);
    if ($streams === null) {
        cv_error('That .doc file is not a valid Word 97-2003 document.', 400, 'bad_doc');
    }
    $wd = $streams['WordDocument'] ?? '';
    if ($wd === '') {
        cv_error('This .doc has no WordDocument stream.', 422, 'no_text');
    }
    $flags = unpack('v', substr($wd, 0x0A, 2))[1] ?? 0;
    if (($flags & 0x0100) !== 0) {
        cv_error('This .doc is password-protected. Remove the password and retry.', 422, 'encrypted');
    }
    $fComplex = ($flags & 0x0004) !== 0;
    $fExtChar = ($flags & 0x1000) !== 0;
    $fcMin = unpack('V', substr($wd, 0x18, 4))[1] ?? 0;
    $fcMac = unpack('V', substr($wd, 0x1C, 4))[1] ?? 0;
    $tblName = ($flags & 0x0200) !== 0 ? '1Table' : '0Table';
    $tbl = $streams[$tblName] ?? '';
    $text = '';
    if ($fComplex && strlen($tbl) >= 0x01AC && $tbl !== '') {
        $fcClx = unpack('V', substr($wd, 0x01A2, 4))[1] ?? 0;
        $lcbClx = unpack('V', substr($wd, 0x01A6, 4))[1] ?? 0;
        $clx = substr($tbl, $fcClx, $lcbClx);
        $pos = 0;
        while ($pos < strlen($clx) && ord($clx[$pos]) === 0x01) {
            $cb = unpack('v', substr($clx, $pos + 1, 2))[1] ?? 0;
            $pos += 3 + $cb;
        }
        if (($clx[$pos] ?? '') === "\x02") {
            $lcb = unpack('V', substr($clx, $pos + 1, 4))[1] ?? 0;
            $plc = substr($clx, $pos + 5, $lcb);
            $n = intdiv(strlen($plc) - 4, 12);
            if ($n > 0 && $n < 200000) {
                $cps = [];
                for ($i = 0; $i <= $n; $i++) {
                    $cps[] = unpack('V', substr($plc, $i * 4, 4))[1];
                }
                for ($i = 0; $i < $n; $i++) {
                    $pcd = substr($plc, ($n + 1) * 4 + $i * 8, 8);
                    $fc = unpack('V', substr($pcd, 2, 4))[1] ?? 0;
                    $compressed = ($fc & 0x40000000) !== 0;
                    $addr = $compressed ? intdiv($fc & 0x3FFFFFFF, 2) : ($fc & 0x3FFFFFFF);
                    $chars = max(0, $cps[$i + 1] - $cps[$i]);
                    if ($chars <= 0) {
                        continue;
                    }
                    $raw = substr($wd, $addr, $compressed ? $chars : $chars * 2);
                    $text .= $compressed ? cv_utf8($raw) : (@iconv('UTF-16LE', 'UTF-8//IGNORE', $raw) ?: '');
                }
            }
        }
    }
    if (trim($text) === '' && $fcMac > $fcMin && $fcMac <= strlen($wd)) {
        $raw = substr($wd, $fcMin, $fcMac - $fcMin);
        $text = $fExtChar ? (@iconv('UTF-16LE', 'UTF-8//IGNORE', $raw) ?: '') : cv_utf8($raw);
    }
    return str_replace(["\r", "\x07"], ["\n", "\n"], $text);
}

/* ---------------- request handling ---------------- */

$method = $_SERVER['REQUEST_METHOD'] ?? 'GET';
if ($method === 'GET') {
    $action = (string) ($_GET['action'] ?? '');
    if ($action === 'ping' || $action === 'health') {
        cv_json(['ok' => true, 'service' => 'convert', 'formats' => ['pdf', 'docx', 'doc', 'odt'], 'max_bytes' => CV_MAX_BYTES]);
    }
    cv_error('POST a document to /convert.', 405, 'method_not_allowed');
}
if ($method !== 'POST') {
    cv_error('Method not allowed.', 405, 'method_not_allowed');
}
if (cv_rate_limited('convert', 20, 60, 60)) {
    cv_error('Too many conversions. Please wait a minute.', 429, 'rate_limited');
}

$name = '';
$bytes = '';
if (!empty($_FILES['file'])) {
    $f = $_FILES['file'];
    if (($f['error'] ?? UPLOAD_ERR_NO_FILE) !== UPLOAD_ERR_OK) {
        $code = in_array((int) $f['error'], [UPLOAD_ERR_INI_SIZE, UPLOAD_ERR_FORM_SIZE], true) ? 413 : 400;
        cv_error('Upload failed. Try a smaller file.', $code, 'upload_failed');
    }
    if (!is_uploaded_file((string) $f['tmp_name'])) {
        cv_error('Invalid upload.', 400, 'upload_failed');
    }
    if ((int) $f['size'] > CV_MAX_BYTES) {
        cv_error('File is too large (max 20 MB).', 413, 'too_large');
    }
    $name = (string) ($f['name'] ?? '');
    $bytes = (string) file_get_contents((string) $f['tmp_name']);
} else {
    $ctype = strtolower((string) ($_SERVER['CONTENT_TYPE'] ?? ''));
    if (strpos($ctype, 'application/octet-stream') !== false) {
        $raw = (string) file_get_contents('php://input');
        if ($raw === '' || strlen($raw) > CV_MAX_BYTES) {
            cv_error('File is too large (max 20 MB).', 413, 'too_large');
        }
        $bytes = $raw;
        $name = (string) ($_SERVER['HTTP_X_FILENAME'] ?? '');
    } else {
        $raw = (string) file_get_contents('php://input');
        if (strlen($raw) > (int) ceil(CV_MAX_BYTES * 4 / 3) + 4096) {
            cv_error('File is too large (max 20 MB).', 413, 'too_large');
        }
        $json = json_decode($raw, true);
        if (!is_array($json)) {
            cv_error('Send multipart/form-data (file) or JSON {filename, data_base64}.', 400, 'bad_request');
        }
        $name = (string) ($json['filename'] ?? $json['name'] ?? '');
        $b64 = (string) ($json['data_base64'] ?? $json['file_base64'] ?? '');
        if ($b64 === '') {
            cv_error('No file data received.', 400, 'missing_file');
        }
        if (strlen($b64) > (int) ceil(CV_MAX_BYTES * 4 / 3) + 4096) {
            cv_error('File is too large (max 20 MB).', 413, 'too_large');
        }
        $bytes = (string) base64_decode(preg_replace('/\s+/', '', $b64) ?? '', true);
    }
}
if ($bytes === '') {
    cv_error('The file is empty.', 422, 'no_text');
}

$tmp = tempnam(sys_get_temp_dir(), 'cv');
if ($tmp === false) {
    cv_error('Server is busy. Try again.', 500, 'server_error');
}
$GLOBALS['cv_tmp'] = $tmp;
register_shutdown_function(static function (): void {
    if (!empty($GLOBALS['cv_tmp']) && is_file($GLOBALS['cv_tmp'])) {
        @unlink($GLOBALS['cv_tmp']);
    }
});
file_put_contents($tmp, $bytes);

try {
    $ext = strtolower(pathinfo($name, PATHINFO_EXTENSION));
    $kind = '';
    if (strncmp($bytes, '%PDF-', 5) === 0) {
        $kind = 'pdf';
    } elseif (strncmp($bytes, "\xD0\xCF\x11\xE0\xA1\xB1\x1A\xE1", 8) === 0) {
        $kind = 'doc';
    } elseif (strncmp($bytes, "PK\x03\x04", 4) === 0) {
        $zip = new ZipArchive();
        if ($zip->open($tmp) === true) {
            if ($zip->locateName('word/document.xml') !== false) {
                $kind = 'docx';
            } elseif (strpos((string) $zip->getFromName('mimetype'), 'application/vnd.oasis.opendocument.text') === 0) {
                $kind = 'odt';
            } else {
                $content = (string) $zip->getFromName('content.xml');
                if ($content !== '' && strpos($content, 'urn:oasis:names:tc:opendocument:xmlns:text:1.0') !== false) {
                    $kind = 'odt';
                }
            }
            $zip->close();
        }
    }
    if ($kind === '' && in_array($ext, ['pdf', 'docx', 'doc', 'odt'], true)) {
        $kind = $ext;
    }
    if ($kind === '') {
        cv_error('Unsupported file. Send PDF, DOCX, DOC or ODT.', 415, 'unsupported_type');
    }

    if ($kind === 'pdf') {
        $text = cv_fix_rtl(cv_pdf_scan($bytes));
    } elseif ($kind === 'docx' || $kind === 'odt') {
        $text = cv_zip_text($tmp, $kind);
    } else {
        $text = cv_doc_text($bytes);
    }
} catch (Throwable $e) {
    cv_error('Could not read that document.', 500, 'parse_error');
} finally {
    @unlink($tmp);
    $GLOBALS['cv_tmp'] = '';
}

$text = cv_clean($text);
if ($text === '') {
    cv_error('No selectable text found. Scanned PDFs and photos should go through OCR instead.', 422, 'no_text');
}

cv_json([
    'ok' => true,
    'format' => $kind,
    'chars' => mb_strlen($text, 'UTF-8'),
    'text' => $text,
]);
