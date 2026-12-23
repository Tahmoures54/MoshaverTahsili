# Simorgh Gemini proxy (Cloudflare Workers)

This Worker keeps the Gemini API key on Cloudflare and exposes only the
Gemini `generateContent` endpoint used by the Android app.

## What it does

- Stores `GEMINI_API_KEY` as a Worker secret (never in Git or the APK).
- Allows only the configured Gemini model and one generation endpoint.
- Applies a per-source-IP edge rate limit (20 requests / 60 seconds).
- Limits request bodies to 96 KiB and output tokens to at most 1,024.
- Uses an upstream timeout, bounded response size, generic provider errors,
  and `Cache-Control: no-store`.
- Does not log prompts, responses, or credentials.

## Deploy

Install Wrangler and authenticate with the Cloudflare account that will own
the Worker:

```sh
cd cloudflare
npx wrangler login
npx wrangler secret put GEMINI_API_KEY
npx wrangler deploy
```

Paste the Gemini key only into the interactive secret prompt. Never put it in
`wrangler.toml`, a `.env` file committed to Git, GitHub Actions output, or
the Flutter build arguments.

Verify deployment:

```sh
curl https://simorgh-ai-proxy.<your-workers-subdomain>.workers.dev/health
```

The Android app must be built with
`--dart-define=SIMORGH_AI_PROXY_URL=https://<your-worker-host>`.
The value is a public endpoint, not a secret. The key is not needed by the app.

## Important security and product limitations

This first proxy stage is not a complete identity, subscription, or credit
system. The per-IP rate limiter can be shared by students behind the same
school/network and can be bypassed by changing networks. It is not a reliable
per-student quota or a hard spending cap. The app's current local credit
ledger is still client-side and must not be treated as authoritative for
paid entitlements.

Before public commercial release, add server-verified student/device sessions,
server-side idempotent credit reservations and Bazaar purchase verification,
plus a global spend alert/cap in Google Cloud. Do not send student names,
contact details, or unnecessary profile fields to Gemini. Obtain appropriate
parent/guardian consent where required and review Google's data-use terms for
the selected API billing tier.

## Local checks

```sh
npx tsc --noEmit
npx wrangler deploy --dry-run
```

The rate-limit binding is a first-line abuse control; Cloudflare's binding is
not a globally consistent counter. Configure Gemini API quotas and billing
alerts in Google Cloud as a separate cost-control layer.
