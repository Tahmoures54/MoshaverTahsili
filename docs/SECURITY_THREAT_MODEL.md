# Simorgh Security Threat Model

Status: implementation review for `security/byok-gemini`. Controls described as implemented have source/test evidence in this branch; human-owned actions and residual risks remain explicit release gates.

## Assets

- Student identity/profile information, learning plans, tasks, grades, flashcards, tutoring history, and progress reports.
- AI provider API credential supplied by the device user.
- Local AI-credit wallet and purchase records.
- Release signing material and public Bazaar verification configuration.

## Trust boundaries

1. **Device application boundary:** Flutter code and app-private storage execute on a device controlled by the user. Android Keystore protects key material at rest, but cannot guarantee secrecy from a compromised runtime.
2. **Operating system boundary:** Android app sandbox and Keystore enforce isolation under a healthy OS. Root access, debugging/instrumentation, malicious accessibility services, or OS compromise can weaken this boundary.
3. **AI provider boundary:** Prompts intentionally submitted for AI processing leave the device over HTTPS and are processed under the provider's terms, retention, and safety controls.
4. **Build/release boundary:** GitHub Actions and the APK are public or broadly accessible artifacts. No shared AI credential may cross this boundary.
5. **Backup/export boundary:** Student-data exports are user-controlled files. AI credentials must never be part of those exports.

## Threats and required controls

| Threat | Impact | Required control / residual risk |
|---|---|---|
| Shared API key extracted from APK | Unauthorized usage, cost, quota exhaustion | Remove key injection and compiler defines; distribute BYOK only. Rotate the previously exposed key manually. |
| Credential stolen from app preferences | Provider account abuse | Store ciphertext only; encrypt/decrypt with Android Keystore AES-256-GCM and credential-specific AAD. |
| Runtime instrumentation reads key | Provider account abuse | Minimize plaintext lifetime; explain residual risk. Client-only architecture cannot fully prevent this. |
| Credential leaks into logs/crash reports | Provider account abuse | Never log key, headers, ciphertext, raw credential-bearing exceptions, or provider request dumps. |
| Credential included in backup | Cross-device disclosure | Keep credential in a dedicated preference and explicitly exclude it from Android backup/transfer and app export. |
| Keystore key invalidated or lost | AI feature unavailable | Mark credential unavailable, request re-entry, preserve student records, never silently recreate and pretend ciphertext is valid. |
| Student data sent unnecessarily | Privacy harm | Local-first behavior; send only after an explicit AI action and clear disclosure; optional profile context requires separate opt-in; minimize context; no automatic transmission by local features. |
| Provider retains submitted student prompt | Privacy harm | Explain provider processing; advise against entering direct identifiers or sensitive data; user controls whether to send. |
| Local wallet modified | Fraudulent credit balance | Treat wallet as device-local convenience only; no server-side financial integrity is claimed. |
| Malicious or compromised build pipeline | Credential/artifact compromise | No AI secrets in CI; pin actions; least privilege; inspect release artifacts; protect signing secrets separately. |

## Data flow and minimization

Local planning, tasks, grades, flashcards, progress reports, and learning-coach calculations should remain on-device. AI prompts are sent only when the student/user explicitly invokes a remote AI feature after the settings disclosure. Optional profile context is controlled by a separate opt-in. The implementation uses an allowlist of grade, school year, field, and goal; direct identity/contact fields and arbitrary profile fields are excluded.

Provider-side processing and retention are outside the app's direct control. The user must be told which provider is selected and that the prompt leaves the device.

## BYOK credential lifecycle

The implemented lifecycle is documented in [BYOK_DESIGN.md](BYOK_DESIGN.md). The key is supplied by the user, validated over HTTPS, stored only as authenticated ciphertext, loaded just-in-time for requests, and excluded from all backup/export flows. Gemini native REST calls use the `x-goog-api-key` header, not URL query parameters.

## Residual risks and honest claims

- Keystore encryption protects data at rest, not the plaintext key while a request is being assembled or sent.
- A rooted/compromised device or runtime instrumentation may access a user-owned key.
- The AI provider receives submitted prompts and applies its own retention and processing policies.
- Local wallet state is not authoritative proof of purchase.
- The application has no server-side synchronization, credential vault, or central enforcement.
- BYOK is the responsible security posture under the no-server requirement, but it is not equivalent to a backend-held secret and does not alone make the product globally competitive.

## Human action required

The previous application-shipped AI key must be considered compromised. The account owner must revoke it, create a replacement, and set provider-side quota/budget controls. This cannot be performed by a repository code change.
