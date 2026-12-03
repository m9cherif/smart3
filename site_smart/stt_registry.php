<?php
/**
 * Shared speech-to-text provider registry and state helpers.
 *
 * Used by stt.php (the router) and api.php (its /health endpoint), so the
 * website and the app see one consistent list of STT providers.
 *
 * Provider order is language-aware: the Tarteel Whisper model
 * (tarteel-ai/whisper-base-ar-quran) is tried first for Arabic, while the
 * multilingual Whisper providers lead for English and French.
 */

declare(strict_types=1);

function stt_state_load(string $runtime): array
{
    $file = $runtime . '/stt_state.json';
    if (!is_file($file)) {
        return [];
    }
    $raw = @file_get_contents($file);
    $data = $raw === false ? null : json_decode($raw, true);
    return is_array($data) ? $data : [];
}

function stt_state_save(string $runtime, array $state): void
{
    @file_put_contents(
        $runtime . '/stt_state.json',
        json_encode($state, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES),
        LOCK_EX
    );
}

function stt_provider_public(array $p): array
{
    return [
        'id' => $p['id'],
        'name' => $p['name'],
        'tier' => $p['tier'],
        'model' => $p['model'],
        'languages' => $p['languages'] ?? ['ar', 'en', 'fr'],
        'kind' => $p['kind'],
    ];
}

function stt_providers(array $config): array
{
    $k = $config['keys'];
    $stt = $config['stt'] ?? [];
    $has = static fn(string $name): bool => isset($k[$name]) && trim((string) $k[$name]) !== '';
    $p = [];

    /* ---- Tarteel Whisper base AR-Quran ----------------------------- */
    $tarteelUrl = trim((string) ($stt['tarteel_url'] ?? ''));
    if ($tarteelUrl !== '') {
        $entry = [
            'id' => 'tarteel-quran',
            'name' => 'Tarteel · Whisper base AR-Quran',
            'tier' => 'self-hosted',
            'kind' => 'tarteel',
            'url' => rtrim($tarteelUrl, '/'),
            'model' => 'tarteel-ai/whisper-base-ar-quran',
            'key' => trim((string) ($stt['tarteel_token'] ?? '')),
            'priority' => 5,
            'timeout' => (int) ($stt['tarteel_timeout'] ?? 20),
            'languages' => ['ar'],
        ];
        if ($entry['key'] === '') {
            unset($entry['key']);
        }
        $p[] = $entry;
    }

    /* ---- Hugging Face (the same Tarteel model, hosted) ------------- */
    if ($has('huggingface')) {
        $p[] = [
            'id' => 'hf-tarteel-quran',
            'name' => 'Hugging Face · Tarteel AR-Quran',
            'tier' => 'free-tier',
            'kind' => 'hf',
            'url' => 'https://router.huggingface.co/hf-inference/models/tarteel-ai/whisper-base-ar-quran',
            'model' => 'tarteel-ai/whisper-base-ar-quran',
            'key' => $k['huggingface'],
            'priority' => 8,
            'timeout' => (int) ($stt['provider_timeout'] ?? 18),
            'languages' => ['ar'],
        ];
    }

    /* ---- Multilingual Whisper backends ---------------------------- */
    if ($has('groq')) {
        $p[] = [
            'id' => 'groq-whisper-turbo',
            'name' => 'Groq · Whisper large-v3-turbo',
            'tier' => 'free-tier',
            'kind' => 'openai',
            'url' => 'https://api.groq.com/openai/v1/audio/transcriptions',
            'model' => 'whisper-large-v3-turbo',
            'key' => $k['groq'],
            'priority' => 20,
            'timeout' => (int) ($stt['provider_timeout'] ?? 18),
            'languages' => ['ar', 'en', 'fr'],
        ];
        $p[] = [
            'id' => 'groq-whisper-v3',
            'name' => 'Groq · Whisper large-v3',
            'tier' => 'free-tier',
            'kind' => 'openai',
            'url' => 'https://api.groq.com/openai/v1/audio/transcriptions',
            'model' => 'whisper-large-v3',
            'key' => $k['groq'],
            'priority' => 21,
            'timeout' => (int) ($stt['provider_timeout'] ?? 22),
            'languages' => ['ar', 'en', 'fr'],
        ];
    }
    if ($has('openai')) {
        $p[] = [
            'id' => 'openai-whisper',
            'name' => 'OpenAI · Whisper',
            'tier' => 'paid',
            'kind' => 'openai',
            'url' => 'https://api.openai.com/v1/audio/transcriptions',
            'model' => 'whisper-1',
            'key' => $k['openai'],
            'priority' => 30,
            'timeout' => (int) ($stt['provider_timeout'] ?? 20),
            'languages' => ['ar', 'en', 'fr'],
        ];
    }
    if ($has('deepinfra')) {
        $p[] = [
            'id' => 'deepinfra-whisper',
            'name' => 'DeepInfra · Whisper large-v3-turbo',
            'tier' => 'free-tier',
            'kind' => 'openai',
            'url' => 'https://api.deepinfra.com/v1/openai/audio/transcriptions',
            'model' => 'openai/whisper-large-v3-turbo',
            'key' => $k['deepinfra'],
            'priority' => 32,
            'timeout' => (int) ($stt['provider_timeout'] ?? 20),
            'languages' => ['ar', 'en', 'fr'],
        ];
    }
    if ($has('together')) {
        $p[] = [
            'id' => 'together-whisper',
            'name' => 'Together · Whisper large-v3',
            'tier' => 'free-tier',
            'kind' => 'openai',
            'url' => 'https://api.together.xyz/v1/audio/transcriptions',
            'model' => 'openai/whisper-large-v3',
            'key' => $k['together'],
            'priority' => 34,
            'timeout' => (int) ($stt['provider_timeout'] ?? 22),
            'languages' => ['ar', 'en', 'fr'],
        ];
    }
    if ($has('fireworks')) {
        $p[] = [
            'id' => 'fireworks-whisper',
            'name' => 'Fireworks · Whisper v3',
            'tier' => 'free-tier',
            'kind' => 'openai',
            'url' => 'https://api.fireworks.ai/inference/v1/audio/transcriptions',
            'model' => 'whisper-v3',
            'key' => $k['fireworks'],
            'priority' => 36,
            'timeout' => (int) ($stt['provider_timeout'] ?? 22),
            'languages' => ['ar', 'en', 'fr'],
        ];
    }

    usort($p, static fn($a, $b) => $a['priority'] <=> $b['priority']);
    return $p;
}

/**
 * Providers ordered for a specific language. Arabic leads with Tarteel;
 * other languages lead with the multilingual Whisper models.
 */
function stt_chain(array $providers, string $language): array
{
    $lang = strtolower(substr($language, 0, 2));
    $chain = $providers;
    usort($chain, static function ($a, $b) use ($lang) {
        $aAr = in_array('ar', $a['languages'] ?? [], true);
        $bAr = in_array('ar', $b['languages'] ?? [], true);
        if ($lang === 'ar' && $aAr !== $bAr) {
            return $aAr ? -1 : 1;
        }
        if ($lang !== 'ar' && $aAr !== $bAr) {
            return $aAr ? 1 : -1;
        }
        return $a['priority'] <=> $b['priority'];
    });
    return $chain;
}
