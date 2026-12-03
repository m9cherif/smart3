<?php
/**
 * Smart Student AI — Auto AI Router configuration.
 *
 * This file is executed by PHP; it is never served as plain text.
 * API keys live in `keys.php` (server-only, never committed to git).
 */

$config = [
    // Optional shared secret. Leave empty to keep the router public.
    'router_token' => '',

    // Global limits
    'max_body_bytes'    => 1048576, // 1 MB
    'max_total_seconds' => 55,      // overall budget for one auto request
    'default_timeout'   => 20,      // per-provider timeout (seconds)
    'health_ttl'        => 600,     // skip a failing provider for 10 minutes
    'log_requests'      => true,

    // Account / email verification.
    'mail' => [
        'from_email'   => 'no-reply@smart.chrif.net',
        'from_name'    => 'Smart Student AI',
        'otp_length'   => 6,
        'otp_ttl'      => 600, // seconds a code stays valid
        'max_per_hour' => 6,   // max codes per email per hour
        // Optional authenticated SMTP relay (filled from mail_secrets.php).
        'smtp' => [
            'host' => 'smtp.hostinger.com',
            'port' => 465,
            'user' => '',
            'pass' => '',
        ],
    ],
    'auth' => [
        'session_days' => 60,
    ],

    // Realtime speech-to-text router (/stt).
    'stt' => [
        // Self-hosted Tarteel Whisper worker (stt_service/). Empty = skip.
        // Example: 'https://smart-stt.onrender.com'
        'tarteel_url'   => '',
        // Optional bearer token for the self-hosted worker.
        'tarteel_token' => '',
        'max_bytes'         => 6291456, // 6 MB per segment
        'max_seconds'       => 30,
        'max_total_seconds' => 45,
        'min_samples'       => 3200,   // ignore clips shorter than 0.2 s
        'silence_rms'       => 0.006,  // quieter segments skip providers
        'silence_probe_samples' => 24000,
        'provider_timeout'  => 18,
        'health_ttl'        => 600,
    ],

    // Free-tier API keys. Fill only the ones you own; empty keys are skipped.
    'keys' => [
        'groq'              => '',
        'openai'            => '',
        'gemini'            => '',
        'openrouter'        => '',
        'cerebras'          => '',
        'sambanova'         => '',
        'mistral'           => '',
        'together'          => '',
        'huggingface'       => '',
        'nvidia'            => '',
        'github'            => '',
        'cloudflare_account' => '',
        'cloudflare'        => '',
        'deepinfra'         => '',
        'fireworks'         => '',
        'hyperbolic'        => '',
        'novita'            => '',
        'deepgram'          => '',
        'elevenlabs'        => '',
        'siliconflow'       => '',
        'cloudflare_token'  => '',
    ],
];

// Merge server-only secrets (keys.php) when present.
if (is_file(__DIR__ . '/keys.php')) {
    $extra = @include __DIR__ . '/keys.php';
    if (is_array($extra)) {
        $extraKeys = $extra['keys'] ?? $extra;
        if (is_array($extraKeys)) {
            foreach ($extraKeys as $k => $v) {
                if (is_string($v) && $v !== '') {
                    $config['keys'][$k] = $v;
                }
            }
        }
        if (!empty($extra['router_token'])) {
            $config['router_token'] = $extra['router_token'];
        }
        if (isset($extra['mail']) && is_array($extra['mail'])) {
            $config['mail'] = array_merge($config['mail'], $extra['mail']);
        }
        if (isset($extra['auth']) && is_array($extra['auth'])) {
            $config['auth'] = array_merge($config['auth'], $extra['auth']);
        }
        if (isset($extra['stt']) && is_array($extra['stt'])) {
            $config['stt'] = array_merge($config['stt'], $extra['stt']);
        }
    }
}

// Public worker endpoints (URL only, no secrets).
if (is_file(__DIR__ . '/stt_config.php')) {
    $sc = @include __DIR__ . '/stt_config.php';
    if (is_array($sc)) {
        $config['stt'] = array_merge($config['stt'] ?? [], $sc);
    }
}

// Mail relay credentials (server-only, never committed).
if (is_file(__DIR__ . '/mail_secrets.php')) {
    $ms = @include __DIR__ . '/mail_secrets.php';
    if (is_array($ms)) {
        $config['mail']['smtp'] = array_merge($config['mail']['smtp'] ?? [], $ms);
    }
}

return $config;
