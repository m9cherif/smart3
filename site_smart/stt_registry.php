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

    /* ---- Google Gemini (free tier, native audio) ------------------- */
    if ($has('gemini')) {
        $p[] = [
            'id' => 'gemini-flash',
            'name' => 'Google · Gemini Flash (audio)',
            'tier' => 'free-tier',
            'kind' => 'gemini',
            'url' => 'https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent',
            'model' => 'gemini-2.5-flash',
            'key' => $k['gemini'],
            'priority' => 10,
            'timeout' => (int) ($stt['provider_timeout'] ?? 18),
            'languages' => ['ar', 'en', 'fr'],
        ];
    }

    /* ---- Mistral Voxtral (OpenAI-compatible) ----------------------- */
    if ($has('mistral')) {
        $p[] = [
            'id' => 'mistral-voxtral',
            'name' => 'Mistral · Voxtral Mini',
            'tier' => 'free-tier',
            'kind' => 'openai',
            'url' => 'https://api.mistral.ai/v1/audio/transcriptions',
            'model' => 'voxtral-mini-latest',
            'key' => $k['mistral'],
            'priority' => 22,
            'timeout' => (int) ($stt['provider_timeout'] ?? 20),
            'languages' => ['ar', 'en', 'fr'],
        ];
    }

    /* ---- Cloudflare Workers AI (free daily quota) ------------------ */
    $cfToken = trim((string) ($k['cloudflare_token'] ?? $k['cloudflare'] ?? ''));
    $cfAccount = trim((string) ($k['cloudflare_account'] ?? $stt['cf_account'] ?? ''));
    if ($cfToken !== '' && $cfAccount !== '') {
        $p[] = [
            'id' => 'cloudflare-whisper',
            'name' => 'Cloudflare · Whisper large-v3-turbo',
            'tier' => 'free-tier',
            'kind' => 'cf',
            'url' => 'https://api.cloudflare.com/client/v4/accounts/' . rawurlencode($cfAccount)
                . '/ai/run/@cf/openai/whisper-large-v3-turbo',
            'model' => '@cf/openai/whisper-large-v3-turbo',
            'key' => $cfToken,
            'priority' => 24,
            'timeout' => (int) ($stt['provider_timeout'] ?? 20),
            'languages' => ['ar', 'en', 'fr'],
        ];
    }

    /* ---- Deepgram Nova (large free credit) ------------------------- */
    if ($has('deepgram')) {
        $p[] = [
            'id' => 'deepgram-nova',
            'name' => 'Deepgram · Nova',
            'tier' => 'free-tier',
            'kind' => 'deepgram',
            'url' => 'https://api.deepgram.com/v1/listen?smart_format=true&punctuate=true',
            'model' => 'nova-2/nova-3',
            'key' => $k['deepgram'],
            'priority' => 25,
            'timeout' => (int) ($stt['provider_timeout'] ?? 20),
            'languages' => ['ar', 'en', 'fr'],
        ];
    }

    /* ---- NVIDIA NIM Whisper (free credits) ------------------------- */
    if ($has('nvidia')) {
        $p[] = [
            'id' => 'nvidia-whisper',
            'name' => 'NVIDIA · Whisper large-v3',
            'tier' => 'free-tier',
            'kind' => 'openai',
            'url' => 'https://integrate.api.nvidia.com/v1/audio/transcriptions',
            'model' => 'nvidia/whisper-large-v3',
            'key' => $k['nvidia'],
            'priority' => 26,
            'timeout' => (int) ($stt['provider_timeout'] ?? 22),
            'languages' => ['ar', 'en', 'fr'],
        ];
    }

    /* ---- ElevenLabs Scribe (free monthly credits) ------------------ */
    if ($has('elevenlabs')) {
        $p[] = [
            'id' => 'elevenlabs-scribe',
            'name' => 'ElevenLabs · Scribe',
            'tier' => 'free-tier',
            'kind' => 'elevenlabs',
            'url' => 'https://api.elevenlabs.io/v1/speech-to-text',
            'model' => 'scribe_v1',
            'key' => $k['elevenlabs'],
            'priority' => 27,
            'timeout' => (int) ($stt['provider_timeout'] ?? 20),
            'languages' => ['ar', 'en', 'fr'],
        ];
    }

    /* ---- SiliconFlow SenseVoice (free credits) --------------------- */
    if ($has('siliconflow')) {
        $p[] = [
            'id' => 'siliconflow-sensevoice',
            'name' => 'SiliconFlow · SenseVoice',
            'tier' => 'free-tier',
            'kind' => 'openai',
            'url' => 'https://api.siliconflow.cn/v1/audio/transcriptions',
            'model' => 'FunAudioLLM/SenseVoiceSmall',
            'key' => $k['siliconflow'],
            'priority' => 35,
            'timeout' => (int) ($stt['provider_timeout'] ?? 20),
            'languages' => ['ar', 'en'],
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
