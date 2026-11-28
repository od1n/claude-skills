# Critical Flow Resilience & Edge-Case QA (Domains 9–10)

Security failures frequently hide inside edge cases, partial failures, and broken lifecycle flows (OWASP A10:2025 Mishandling of Exceptional Conditions). Audit and test every critical user flow against these checks.

---

## 1. Authentication Integrity & Account Lifecycle (Domain 9)

### Password & Credential Policies
- Enforce password strength server-side (minimum 12 characters or NIST SP 800-63B length + breached-password check, max length <= 128 to prevent bcrypt/Argon2 DoS). Never enforce password rules only in frontend validation.
- Use constant-time comparisons and uniform responses on login, signup, and password reset to prevent account enumeration.
- Reject disposable/burners if the threat model requires it, and normalize emails (`trim().toLowerCase()`) consistently everywhere.

### OTP / 2FA / Magic-Link Validation
- Explicitly reject empty strings, whitespace-only values, non-numeric input, or wrong-length codes (`!/^\d{6}$/.test(clean)`) *before* comparing hashes or calling auth libraries.
- Enforce short TTL (5–10 min for email/SMS OTP; ±1 step window for TOTP), single-use invalidation (track used codes/steps in Redis or DB), and strict attempt lockouts (e.g., max 5 attempts per 5–15 min).

### OAuth & External Identity Edge Cases
- **Private relay / hidden emails**: support Apple Sign-In `privaterelay.appleid.com` and similar masked addresses; never reject them as disposable or assume the email domain matches the company domain.
- **Null / partial profiles**: OAuth providers may omit `name`, `avatar`, or `email`. Handle `null`/`undefined` safely in DB inserts, session callbacks, UI avatars, and email templates without crashing.
- **Account linking**: never auto-link an OAuth login to an existing password account by email unless the OAuth provider guarantees `email_verified === true`.

### Account Deletion & Re-Registration with the Same Email
- **Soft-delete trap**: if `users` has a global `UNIQUE(email)` constraint and deletion only sets `deleted_at`, a user who deletes their account and re-registers with the same email will hit a 500/unique violation — or worse, inherit old sessions/data.
- **Required pattern**:
  - Either hard-delete/anonymize (`email = 'deleted-<id>@invalid.local'`) upon erasure, OR use a partial unique index (`CREATE UNIQUE INDEX users_email_active_uq ON users (lower(email)) WHERE deleted_at IS NULL`).
  - Revoke all active sessions, refresh tokens, API keys, and OAuth tokens immediately upon deletion.
  - Test the full loop: register → use app → delete account → verify zero leaked rows → re-register with the exact same email → verify clean slate.

---

## 2. Input Bounds, Unicode, Concurrency & UI Resilience (Domain 10)

### Input Length & Unicode Safety
- Enforce matching `maxLength` constraints in BOTH frontend inputs and backend schemas (Zod / Pydantic / FluentValidation) for every text field (names, titles, bios, prompts, comments, notes).
- Test with: empty strings, whitespace-only, 10x max-length payloads, emojis and multi-codepoint graphemes (`👨‍👩‍👧‍👦`, flags), accented characters, CJK/Arabic/RTL override characters (`U+202E`), and null bytes (`\u0000`).
- Ensure DB column types (`text` / `varchar(n)` with UTF-8) and slicing logic do not corrupt UTF-16 surrogate pairs or break JSON/PDF/image rendering.

### Double-Submit & Concurrency Protection
- **Frontend**: disable submit buttons (`disabled={pending}`) and show a loading state on every form, checkout, payment confirmation, approval, and AI-generation button.
- **Backend**: never rely on disabled buttons alone — pair with idempotency keys, optimistic locking (`version` column), or atomic DB transactions so two simultaneous tabs or double-clicks cannot create duplicate orders, double-charge, or double-publish.

### Network Drop & Partial Failure Recovery
- Test what happens when the network drops mid-file-upload, mid-checkout, or mid-AI-job:
  - Uploads should not leave dangling public blobs or corrupt DB rows (validate/upload atomically or clean up orphans in maintenance).
  - External API calls (`fetch`, AI gateways, payment APIs, Meta/WhatsApp) MUST set explicit timeouts (`AbortSignal.timeout(...)`) and never leave DB transactions open while waiting on network I/O.
  - Background jobs must be idempotent and retry-safe without duplicating side effects (emails, messages, charges).

### Timezones & Dates
- Store all timestamps in **UTC** (`timestamp with time zone` / ISO-8601 UTC).
- Convert to the tenant's or user's timezone only at the UI / scheduling / report boundary using IANA timezones (e.g., `America/Caracas`), handling DST and midnight boundaries cleanly.
- Never parse locale-dependent date strings on the server or compare server-local `new Date()` against tenant-local business hours without timezone conversion.

### UI Security & Accessibility QA
- Verify auth, 2FA, billing, error, and confirmation screens in **mobile viewport (375 px)**, desktop, and **dark mode**: critical warnings, consent checkboxes, legal notices, and destructive-action confirmation buttons must remain readable, contrasted, and clickable without horizontal overflow.
- Never silently swallow errors in `catch {}` blocks on user actions — surface actionable, non-leaking error messages (toast/banner) so users know whether a state change actually succeeded.
