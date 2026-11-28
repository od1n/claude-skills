# Stack Quick-Wins: Web, Cloud & Backend Services

Load only the sections matching the target project's detected stack.

---

## Next.js (App Router 15/16) & Node.js / TypeScript

- **Server Actions are public POST endpoints**: every `"use server"` function can be called directly by any client with arbitrary arguments. ALWAYS call `requireAuth()` / `requireTenantPermission()` / `requireSuperAdmin()` and validate inputs with Zod *inside* every Server Action — never assume the page that rendered the button already checked permissions.
- **Do not rely on `middleware.ts` alone**: verify authentication and authorization in the data-access layer (CVE-2025-29927 lesson: middleware bypasses happen; defense in depth in loaders/actions is mandatory).
- **`NEXT_PUBLIC_*` hygiene**: anything prefixed with `NEXT_PUBLIC_` is embedded in browser JS. Audit every `NEXT_PUBLIC_*` variable to confirm zero secrets.
- **Client/Server bundle isolation**: never import DB clients, crypto helpers, or `env()` into `"use client"` components; split pure catalogs/validators into client-safe modules and enforce `server-only` or ESLint `no-restricted-imports` on the raw DB client.
- **Security headers in `next.config.ts`**: configure CSP, HSTS, `X-Frame-Options`, `X-Content-Type-Options: nosniff`, and `Referrer-Policy`.
- **XSS & React**: audit every `dangerouslySetInnerHTML`, dynamic `href` (reject `javascript:`), and Markdown renderer.
- **Webhook routes (`route.ts`)**: read raw bytes with `await req.text()` / `await req.arrayBuffer()` for signature verification before `JSON.parse`; compare signatures with `crypto.timingSafeEqual`.
- **Cron & job routes (`/api/cron/*`, `/api/jobs/*`)**: protect crons with a >= 32-char `CRON_SECRET` verified in constant time; protect queue workers with provider signing keys (e.g., Upstash QStash signature verification).
- **Dependencies**: run `npm audit --omit=dev` (or `pnpm audit`); commit lockfiles; review `postinstall` scripts.

---

## .NET / ASP.NET Core

- **Identity & hashing**: verify `PasswordHasherOptions.IterationCount` is current (or use Argon2id).
- **Deserialization**: never use `BinaryFormatter`. Use `System.Text.Json` or protobuf with strict DTOs (no over-posting / mass assignment; never bind EF entities directly to controller parameters).
- **SQL safety**: parameterized queries everywhere; EF Core `FromSqlRaw` only with `FormattableString` interpolation, never string concatenation.
- **Authorization**: apply `[Authorize]` globally or per-controller with explicit policies/roles; enforce tenant/owner checks in every handler (not just route attributes).
- **Secrets**: User Secrets in dev, Key Vault / Secrets Manager / env vars in prod. Never commit prod secrets in `appsettings.json` or `appsettings.Production.json`.
- **Middleware**: `app.UseHsts()`, `app.UseHttpsRedirection()`, security headers middleware, `[AutoValidateAntiforgeryToken]` on cookie-auth state-changing endpoints, `Microsoft.AspNetCore.RateLimiting`, strict CORS allowlist (never `AllowAnyOrigin()` with `AllowCredentials()`).
- **Webhooks & idempotency**: verify signatures with `CryptographicOperations.FixedTimeEquals`; enforce idempotency keys in DB transactions.
- **Dependencies**: `dotnet list package --vulnerable --include-transitive`; enable `Microsoft.CodeAnalysis.NetAnalyzers` and `SecurityCodeScan`.

---

## Python / FastAPI

- **Network binding**: bind internal-only services to `127.0.0.1`, never `0.0.0.0`. Require `X-Internal-Token` (rotated `secrets.token_hex(32)` at startup) or mTLS on internal services — localhost/LAN is not a trust boundary.
- **CORS is not authentication**: never use `allow_origins=["*"]` with `allow_credentials=True`, and remove wildcard CORS on state-changing services.
- **Validation & mass assignment**: use strict Pydantic v2 models (`model_config = ConfigDict(extra="forbid")`) for both API inputs and LLM outputs; never `eval()` or pass raw model output to SQL/shell.
- **Uploads & body limits**: FastAPI has no built-in request body limit — enforce `max_body_size` via middleware/dependency or uvicorn `--limit-max-request-size`. Validate magic bytes (`python-magic`) AND re-encode images through Pillow.
- **Serialization**: forbid `pickle`, `marshal`, and `yaml.load` without `SafeLoader` (RCE). Use `json`, `tomllib`, or `yaml.safe_load`.
- **Secrets**: `pydantic-settings` (`BaseSettings`) + `.env` in `.gitignore`.
- **Uvicorn production**: disable `--reload`; set `--limit-concurrency`; enable `--proxy-headers` only behind a trusted reverse proxy.
- **Dependencies**: run `pip-audit` or `safety check` in CI.

---

## PostgreSQL & Supabase / BaaS

- **PostgreSQL hardening**: `scram-sha-256` in `pg_hba.conf` (no `trust`), TLS enforced (`ssl = on`, `hostssl`), app role is NOT superuser and NOT table owner, minimal `SELECT/INSERT/UPDATE/DELETE` grants, `pgaudit` for DDL/privileged DML, encrypted backups with tested restores.
- **RLS (two switches)**: verify BOTH `ENABLE ROW LEVEL SECURITY` AND policies on every tenant/user table; use `FORCE ROW LEVEL SECURITY` when needed.
- **Supabase specifics**:
  - `tenant_id` / `org_id` must be a typed FK with `ON DELETE CASCADE`, never free `TEXT`.
  - Edge Functions: derive identity from verified JWT (`auth.getUser()`), never from request body. Keep `SERVICE_ROLE_KEY` server-only; client gets anon/publishable key only.
  - `SECURITY DEFINER` RPCs: set `SET search_path = public`, `REVOKE ALL ... FROM PUBLIC`, `GRANT EXECUTE ... TO authenticated`, and validate every parameter.

---

## Docker / Compose, Nginx & GitHub Actions CI/CD

### Docker / Compose
- Non-root user (`USER 10001`), base images pinned to digests (`FROM image@sha256:...`), multi-stage builds without compilers/package managers in final image.
- `read_only: true` where possible, `cap_drop: [ALL]`, log rotation (`max-size`, `max-file`), healthchecks, secrets via secret manager/runtime env (never baked into layers).

### Nginx (Reverse Proxy)
- TLS 1.2+ only (Mozilla intermediate cipher suite), HSTS, CSP, `X-Content-Type-Options: nosniff`.
- `auth_request` for protected static files, `limit_req_zone` rate limiting, `client_max_body_size` upload cap.

### CI/CD (GitHub Actions)
- Pin third-party actions to full commit SHAs (not floating tags).
- Minimal `permissions:` block (default `contents: read`); use OIDC for cloud auth instead of long-lived static keys.
- Required status checks: SAST (Semgrep/CodeQL), secret scan (`gitleaks`), dependency review (`dependency-review-action`), and branch protection on `/deploy`, `/.github`, and migration scripts.
