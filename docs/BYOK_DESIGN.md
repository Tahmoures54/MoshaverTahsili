# طرح BYOK — اعتبارنامه هوش مصنوعی (مسیر قدیمی/غیرفعال در main)

> **وضعیت در main تا 2026-12-26:** این سند شرح مسیر BYOK/Gemini است و معماری فعال نسخه فعلی نیست. صفحه و کد Gemini در مخزن باقی مانده‌اند، اما مسیر فعال اپ از Hormouz با کلید ناشرِ تزریق‌شده در build استفاده می‌کند. کلید ناشر داخل APK قرار می‌گیرد و قابل استخراج است. این سند را به‌عنوان توصیف رفتار APK فعلی یا تضمین امنیت آن استفاده نکنید.

Status: archived reference. Some BYOK/Gemini implementation code and tests remain in the repository, but they are not the active AI connection used by the current main release. The current app uses the publisher's Hormouz key embedded at build time. The remaining sections below describe the historical BYOK design only; they are not evidence that the current APK is key-free.

## Goals and non-goals

- Keep Simorgh client-only: no dedicated backend, serverless proxy, or shared AI credential.
- Remove AI credentials from GitHub Actions, build configuration files, Dart compiler defines, source files, and APK artifacts.
- Let each user provide an AI provider credential on their own device.
- Keep student learning data local and do not mix AI credentials into the learning workspace or its export/backup format.

BYOK reduces the risk of distributing one shared application credential. It does not make a client-side credential inaccessible to the device owner or to runtime instrumentation.

Tell users to restrict the Google API key to the Gemini API, set conservative quotas and budget alerts, and monitor usage. The app decrypts the key in memory for each request; rooted devices, instrumentation, or a modified client can still capture it. BYOK is risk reduction, not a claim of client-side secrecy.

## Storage location and cryptographic protection

The credential uses a dedicated SharedPreferences key, separate from EducationStore workspace keys and the local AI wallet: `simorgh.ai.byok.gemini.v1`.

Only an authenticated ciphertext envelope is stored in SharedPreferences. The plaintext API key must never be written to preferences, files, logs, analytics, crash reports, backup exports, or build artifacts.

Repository inspection confirms the native channel uses Android Keystore AES-256-GCM (256-bit key, 12-byte IV, 128-bit authentication tag) and passes the caller-supplied storage key as GCM AAD on both encryption and decryption. The credential store supplies the dedicated AAD identifier `edu.ai.byok.gemini.v1`, while the Android Keystore alias remains the app-wide legacy alias `simorgh.local.data.aes.v1` for compatibility with existing student data. AAD separates the credential ciphertext domain, but the underlying hardware-backed AES key is shared with other local encrypted records. Do not rename or delete that legacy alias as part of BYOK; doing so would make existing encrypted student data unreadable. The Android manifest currently disables app backup and excludes shared preferences from cloud backup and device transfer.

The credential repository is independent of `EducationStore.workspaceKeys`. It must not be included in workspace import/export, student-data backup, wallet serialization, or migration of education records.

## Read and use lifecycle

1. User enters a key in Settings → AI key.
2. App validates the input shape locally without logging it.
3. App performs an explicit, small HTTPS provider validation request. For Gemini, use the official Gemini API endpoint and send the key in the `x-goog-api-key` header, never in the URL.
4. Persist only after successful validation (or offer an explicit save-without-test path with a clear warning; default behavior is validate first).
5. For each AI request, load and decrypt the key just-in-time, pass it to the HTTP request header, and avoid retaining it in long-lived service state.
6. Do not print request headers, key values, full credential-bearing exceptions, or raw provider responses that may echo request metadata. Dart immutable strings cannot be reliably zeroized; minimize lifetime and references.

## Backup, restore, uninstall, and device migration

- The BYOK preference is excluded from all student-data backup/export payloads.
- A backup restored on another device restores education data only; the user must enter their AI key again.
- Android app-data backup policy must explicitly exclude the credential preference / credential file. Verify the manifest and backup/data-extraction rules as part of implementation.
- Uninstalling the app normally removes app preferences; the credential is not recoverable from an education backup.
- No cross-device credential sync is provided.

## Keystore loss and cryptographic failures

If Android Keystore material is invalidated, removed, unavailable, or cannot decrypt the stored credential (including factory reset, device migration, OS/security changes, or app data/key mismatch):

- Do not silently generate a replacement key and pretend the old ciphertext is recoverable.
- Do not delete student education data.
- Mark the AI credential as unavailable, offer a clear re-entry action, and allow deletion of the unusable ciphertext.
- Show a Persian message equivalent to: «کلید امن این دستگاه در دسترس نیست؛ برای اتصال دوباره، کلید AI را وارد کنید.»
- Capture only a non-sensitive error category for diagnostics; never log ciphertext, plaintext, or key material.

## User-visible errors

| Condition | User behavior/message |
|---|---|
| Empty/malformed key | Ask the user to check the key; do not send or persist it. |
| Provider says unauthorized/invalid key | Explain that the key was rejected; retain the previous valid key if one exists. |
| Quota/rate limit | Explain provider quota/rate limit; do not label the key invalid. |
| Billing/project not enabled | Explain that provider project access or billing may be required. |
| Offline/timeout/DNS | Explain connection failure; preserve the saved credential. |
| Provider/server error or malformed response | Explain temporary provider failure; do not expose raw response. |
| Keystore unavailable/decryption failure | Mark credential unavailable and request re-entry; preserve student data. |

## Provider choice and Gemini default

Gemini is the initial default provider. Implement against Google's current official Gemini API documentation and a currently supported model ID verified at implementation time. Do not hardcode a deprecated model based on stale examples. The key is sent via `x-goog-api-key`; do not put it in query parameters.

The UI and README must state that Gemini API free-tier eligibility, quotas, model availability, and billing requirements vary by account, project, region, and time. A free tier is not guaranteed. Users should review Google's current pricing and usage limits and set provider-side quotas/budgets where available.

## Threat model and residual risk

Protected against:
- Accidental publication of a shared AI key in the repository or build pipeline.
- Plaintext credential persistence in ordinary app preferences.
- Accidental inclusion of credentials in student backup/export files.
- Credential disclosure through routine application logs.

Not fully protected against:
- The device owner, root access, malware with sufficient privileges, runtime instrumentation (for example Frida), memory inspection, or a modified app while the key is in use.
- Provider-side retention/processing of prompts sent by the user.
- Device compromise, screenshots, clipboard managers, or user disclosure.
- Local wallet tampering; BYOK does not add server-side purchase verification.

The app must clearly explain that BYOK is the responsible option under the no-server constraint, but it is not equivalent to a server-held secret.

## Required implementation and verification

1. Remove `AI_API_KEY` and `DEEPSEEK_API_KEY` from workflow environment, build scripts, generated config, and all Dart `String.fromEnvironment` reads.
2. Remove obsolete AI secret/endpoint/model compiler defines. Keep non-secret provider defaults in runtime code only.
3. Add a credential repository backed by the native Keystore cipher and isolated preference key.
4. Add settings UI for enter, replace, test, status, and delete; never reveal the saved key by default.
5. Add Gemini request adapter and a small validation request using the official API schema.
6. Add unit/widget tests for encryption round-trip, replace/delete, invalid-key preservation, provider errors, Keystore failure, no logging, and backup exclusion.
7. Add build/source regression checks and inspect the resulting APK with `strings`/binary scanning for forbidden secret values and legacy compiler-define markers. A marker-name scan alone does not prove a real secret is absent; use a non-secret canary in a controlled test and scan for the actual canary.
8. Update README, threat model, and release checklist.
9. Verify a clean build and Android smoke test before merge.

## Human security action

The previously distributed provider key must be treated as compromised. The account owner must revoke/rotate it in the provider console and configure quotas/budget limits. Code changes cannot revoke a provider credential, and this repository workflow does not have authority to perform that account action.


Implementation status (2026-12-22): credential repository, isolated preference/AAD identifier, settings UI, validate-before-save flow, and request-time Gemini integration are implemented on `security/byok-gemini`. The adapter uses `gemini-3.8-flash` with the documented `v1beta/models/{model}:generateContent` REST route and `x-goog-api-key` header; it converts system/user/assistant history into Gemini `systemInstruction` and `contents`, bounds output, rejects non-final candidates, and maps provider failures to fixed messages. The credential is decrypted for each request and is not retained in the long-lived service. Native AES-GCM/AAD behavior and the shared legacy Keystore alias were verified by source inspection. Remaining before merge: green CI on the latest head, APK binary canary scan, dedicated widget tests for settings and Keystore recovery, real-device validation with a user-owned key, and final security review.
