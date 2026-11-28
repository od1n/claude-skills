# Backend, APIs, Data Isolation, Webhooks & Supply Chain (Domains 1–4, 6–8)

Use this reference for every web/API/backend audit and preventive build review.

---

## 1. Access Control & Authorization (API1 BOLA, API3 BOPLA, API5 BFLA)

- **BOLA / IDOR**: Every `GET/PUT/PATCH/DELETE` by resource ID must filter by BOTH `id` AND the server-derived `tenant_id` / `user_id`. Never trust `tenantId`, `orgId`, or `userId` from request body, query params, or headers.
- **BFLA (Admin & Staff Routes)**: Protect `/admin`, `/platform`, `/internal`, and privileged RPCs/Server Actions with server-side middleware AND an explicit role assertion inside the handler (`requireSuperAdmin()`, `[Authorize(Roles = "Admin")]`, FastAPI `Depends(require_admin)`). Hiding a menu item in the UI is zero security.
- **BOPLA — Mass Assignment (Write Direction)**: Never pass raw request bodies (`await req.json()`, `...body`) into `insert()` or `update()`. Always parse through an explicit allowlist schema (Zod, Pydantic with `extra="forbid"`, or dedicated C# request records) that omits `role`, `isAdmin`, `plan`, `subscriptionStatus`, `balance`, `credits`, `verifiedAt`.
- **BOPLA — Excessive Data Exposure (Read Direction)**: Never `SELECT *` and serialize raw DB models to the client. Always project explicit response DTOs so `passwordHash`, `totpSecretEnc`, `refreshTokenHash`, `apiKey`, `internalNotes`, and other tenants' metadata are never serialized.

---

## 2. Row-Level Security (RLS) & Multi-Tenant Isolation

### Database Layer (PostgreSQL / Supabase)
- **RLS is two switches, not one**: a table needs BOTH `ALTER TABLE ... ENABLE ROW LEVEL SECURITY` AND at least one policy. Policy without `ENABLE` = table wide open; `ENABLE` without policy = deny-all. Use `FORCE ROW LEVEL SECURITY` if the table owner could ever be used by the app.
- **Role separation**: the runtime app role (e.g., `app_user`) must NOT be superuser, must NOT have `BYPASSRLS`, and must NOT own tables. Migrations and super-admin operations use a separate admin role (`DATABASE_URL_ADMIN`).
- **Session scoping**: set `SET LOCAL app.tenant_id = ...` inside a single transaction helper (`withTenant(tenantId, tx => ...)`). Forbid direct imports of the raw DB client outside `db/`, `scripts/`, and `tests/` (enforce with lint rules).
- **Typed FKs**: `tenant_id` must be `NOT NULL` with a real foreign key (`REFERENCES tenants(id) ON DELETE CASCADE`), never free text.
- **Anonymous access**: verify unauthenticated roles (`anon`, `public`) have zero table grants except intentionally public catalog/lookup views.
- **RLS verification test**: include an automated check (`verify:rls` or integration test) proving every table with `tenant_id` has RLS enabled and cross-tenant queries return 0 rows.

### Storage Layer
- Prefix object keys with `tenants/<tenant_id>/...` and random UUIDs (never user filenames).
- Serve private files through an authenticated route or short-lived signed URLs scoped to the tenant.

---

## 3. Secrets & Environment Hygiene

- **Zero secrets in client code**: grep frontend trees (`src/components`, `src/app/**/client*`, `public/`, mobile bundles) for `sk-`, `sk_live_`, `sk_test_`, `whsec_`, `AIza`, `ghp_`, `xoxb-`, `SERVICE_ROLE`, `PRIVATE_KEY`, `DATABASE_URL`, `AUTH_SECRET`.
- **Framework traps**:
  - Next.js: `NEXT_PUBLIC_*` is inlined into browser JS. Never prefix secrets with `NEXT_PUBLIC_`.
  - Vite: `VITE_*` is public.
  - Flutter: `--dart-define` values are embedded in the binary — treat as public.
- **Logs & error responses**: redact `Authorization`, `Cookie`, `x-api-key`, tokens, and PII in structured logs and Sentry/error reporters. Never leak stack traces or SQL errors to clients in production.
- **Validation at startup**: validate env vars with a strict schema (e.g., Zod `env.ts`, `pydantic-settings`) and trim stray quotes/spaces.

---

## 4. Rate Limiting, Idempotency, Webhooks & Business Logic

### Rate Limiting (API4 / A06)
- Enforce per-IP AND per-user/account rate limits (Redis / Upstash / gateway) on:
  - Login, signup, password reset, email verification, OTP verification.
  - Public webhooks/contact forms (combine with CAPTCHA / Turnstile on signup).
  - Expensive endpoints: LLM completions, image generation, OCR, exports, search.
- Return `429 Too Many Requests` with `Retry-After` and log anomalies.

### Idempotency & Atomic Transactions
- Every money, order, credit, booking, or queue-triggered mutation must accept or derive an **idempotency key** (`Idempotency-Key` header, Stripe `event.id`, QStash `dedup_key`, message `external_id`) backed by a `UNIQUE` database constraint.
- Perform balance/inventory/quota checks and updates inside a single atomic DB transaction (`UPDATE ... WHERE balance >= $amount RETURNING *` or `SELECT ... FOR UPDATE`) to eliminate TOCTOU race conditions under 50 concurrent requests.

### Business Logic Bypass (State Machines)
- Define explicit allowed state transitions server-side (e.g., `pending_verification -> active`, `pending_payment -> paid -> preparing -> delivered`).
- Reject direct calls to terminal endpoints (e.g., `/checkout/confirm`, `/onboarding/complete`, `/publish`) if prerequisite states (email verified, OTP confirmed, payment settled by webhook, compliance checked) are not persisted in the DB.
- Never trust client-submitted prices, totals, discounts, or plan tiers — recompute from server-side catalog records.

### Webhook Signature Verification (A08)
- Verify the raw request body (before JSON parsing) against the provider's HMAC/asymmetric signature (`Stripe-Signature`, Meta `X-Hub-Signature-256`, Upstash QStash signing keys, etc.).
- Always compare digests using constant-time comparison (`crypto.timingSafeEqual` / `hmac.compare_digest` / `CryptographicOperations.FixedTimeEquals`).
- Reject stale timestamps (e.g., > 5 minutes) and deduplicate event IDs to block replay attacks.

---

## 5. Injection, XSS & Open Redirect (Domain 6)

- **SQL / NoSQL / Command Injection**: parameterized queries only. Audit raw ORM escapes (`sql.raw`, `FromSqlRaw`, `$queryRawUnsafe`, `eval`, `exec`, `child_process`, `subprocess(shell=True)`).
- **XSS (Stored, Reflected, DOM)**:
  - Audit `dangerouslySetInnerHTML`, `innerHTML`, `v-html`, unescaped template engines, email/PDF HTML builders, and Markdown renderers (disable raw HTML or sanitize with DOMPurify).
  - Never allow `javascript:` or `data:text/html` URLs in user-supplied `href` / `src` attributes — allow only `https:`, `http:`, `mailto:`, `tel:`, or relative `/`.
- **Open Redirect**:
  - Audit every `callbackUrl`, `next`, `returnTo`, `redirect`, `redirect_uri`, and post-login redirect.
  - Only allow safe relative paths (`value.startsWith("/") && !value.startsWith("//") && !value.includes("\\")`) or exact origin matches against an explicit server allowlist.

---

## 6. Secure File Uploads — Modern Attacks (Domain 7)

Apply ALL layers together:
1. **Extension allowlist** (reject unknown extensions).
2. **Content-Type check** (advisory only — trivially spoofed).
3. **Magic-byte verification** on the actual buffer.
4. **Format-specific parser re-encoding** (Sharp, ImageSharp, Pillow) to defeat **2025 magic-byte shift attacks** and **polyglot files** (e.g., GIFAR).
5. **Server-side size cap** before buffering unbounded memory.
6. **Filename sanitization**: strip `../`, null bytes, RTL overrides, and Windows reserved names (`CON`, `PRN`, `AUX`, `NUL`, `COM1`, `LPT1`); store under a random UUID key.
7. **Special formats**: strip `<script>` from SVGs or forbid SVG uploads; guard against ZIP slip and XXE in DOCX/XLSX; disable ImageMagick legacy delegates.
8. **Serving**: isolated/cookieless domain or auth-gated route, `X-Content-Type-Options: nosniff`, `Content-Disposition: attachment` for non-image downloads.

---

## 7. Software Supply Chain & Security Headers (Domain 8, A03:2025)

- **SBOM + SLSA + SSDF**: generate CycloneDX/SPDX SBOMs (`syft`, `cyclonedx-cli`, `Microsoft.Sbom.Tool`), target SLSA Level 2 provenance on critical services, commit lockfiles, pin GitHub Actions to commit SHAs, review `postinstall`/`setup.py` scripts.
- **Vulnerability scanning**: run `npm audit --omit=dev`, `dotnet list package --vulnerable --include-transitive`, or `pip-audit` in CI; scan containers (Trivy/Grype), IaC (Checkov), and secrets (`gitleaks`/`trufflehog`).
- **HTTP Security Headers**:
  - `Content-Security-Policy` (no `unsafe-eval`; minimize `unsafe-inline`; explicit `frame-ancestors`).
  - `Strict-Transport-Security: max-age=31536000; includeSubDomains; preload`.
  - `X-Content-Type-Options: nosniff`, `X-Frame-Options: DENY` (or `SAMEORIGIN`), `Referrer-Policy: strict-origin-when-cross-origin`.
  - Strict CORS origin allowlist; never combine `Access-Control-Allow-Origin: *` with `Access-Control-Allow-Credentials: true`.
