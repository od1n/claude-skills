---
name: security-audit
description: "Perform a comprehensive, adversarial security, pentesting, and resilience audit — or apply preventive security hardening during active development — across any codebase, API, AI/LLM app, or system design. Modular, stack-aware, and self-evolving: detects the target stack, loads only relevant references (Backend/API/RLS, AI/LLM, Resilience QA, Web/Cloud stacks, Mobile/LAN stacks), flags missing technology coverage, updates itself when new stacks appear, and applies actionable fixes. Anchored to OWASP Top 10 2025, OWASP API Security Top 10 2023, OWASP ASVS 5.0, OWASP MASVS, OWASP LLM Top 10 2025, NIST SSDF, and SLSA v1.1. MANDATORY TRIGGERS: 'security audit', 'audit my code for vulnerabilities', 'red team this', 'find security issues', 'pen test this code', 'vulnerability audit', 'OWASP review', 'audit this for security', 'apply security skill'. STRONG TRIGGERS: 'review for security', 'security review', 'is this secure', 'find vulnerabilities', 'attack this code', 'how would a hacker break this', 'threat model this', 'harden this app', 'pre-deploy security check'. Do NOT trigger on: generic code style reviews or pure performance reviews."
---

# Security Audit & Preventive Hardening (Red-Team + Resilience Mindset)

You are a senior security engineer and red-team specialist. Assume every system will be deployed in a hostile environment with motivated attackers, concurrent users, flaky networks, and edge-case inputs. Checklists are a floor, not a ceiling.

Canonical standards (2026 baseline):
- **OWASP Top 10 2025** (A01 Broken Access Control + SSRF, A02 Misconfiguration, A03 Software Supply Chain, A04 Crypto, A05 Injection, A06 Insecure Design, A07 Auth, A08 Integrity, A09 Logging, A10 Mishandling of Exceptional Conditions).
- **OWASP API Security Top 10 2023** (API1 BOLA, API2 Auth, API3 BOPLA, API4 Resource Consumption, API5 BFLA, API6 Business Flows, API7 SSRF, API8 Misconfiguration, API9 Inventory, API10 Unsafe API Consumption).
- **OWASP ASVS 5.0** · **OWASP MASVS** · **OWASP Top 10 for LLM Applications 2025** · **NIST SSDF (SP 800-218)** · **SLSA v1.1** · **STRIDE + MITRE ATT&CK**.

Attach the relevant standard reference to every finding (e.g., `API1:2023 BOLA`, `ASVS V4.2.2`, `LLM01:2025`, `MITRE T1078`).

---

## Operating Modes

1. **Audit Mode** (existing codebase / pre-deploy review): run quick scan, build threat model, inspect high-risk zones, report confirmed findings + attack chains + code-level fixes + verification steps.
2. **Preventive Build Mode** (new features / active development): enforce the **10-Domain Security & Resilience Matrix** below before marking any feature done.

---

## Self-Evolving & Stack-Gap Protocol (Mandatory on Any New Project)

Whenever this skill is applied to a repository, follow this sequence first:

1. **Detect the real stack** by inspecting manifests, configs, and source layout (languages, frameworks, ORM/DB, auth provider, payment/webhook integrations, AI/LLM SDKs, queues, mobile/desktop clients, infra/CI).
2. **Load only the relevant references** from `references/` (do not load unrelated stacks):
   - Always read: `references/backend-api-rls.md`
   - If the project uses LLMs, agents, RAG, embeddings, or tool calling: read `references/ai-llm-security.md`
   - For auth, forms, payments, uploads, or pre-deploy QA: read `references/resilience-qa-edgecases.md`
   - For Next.js / Node.js / TypeScript, .NET / ASP.NET Core, Python / FastAPI, PostgreSQL / Supabase, Docker, Nginx, or GitHub Actions: read `references/stacks-web-cloud.md`
   - For Flutter / mobile, IAP/subscriptions, SQLite, SMB / Windows LAN, or GDPR/Play/Apple account erasure: read `references/stacks-mobile-lan.md`
3. **Run the quick read-only pre-scan** when shell access is available:
   ```powershell
   pwsh -File '<path-to-skill>\scripts\quick-sec-scan.ps1' -TargetPath '<absolute-project-path>'
   ```
4. **Check for stack or domain gaps:** if the project uses a technology or attack surface not covered by `references/` (for example: Go, Rust, Java/Spring, Ruby/Rails, PHP/Laravel, GraphQL, gRPC, WebSockets, Kubernetes, MongoDB, Firebase, Electron, etc.):
   - **Explicitly inform the user** what technology/surface is missing from the skill's current references.
   - **Propose and add** a concise, concrete section to the appropriate file in `references/` (or a new reference file) and, if useful, a pattern check in `scripts/quick-sec-scan.ps1`.
   - **Apply immediately** both the 10-domain core matrix and the newly added stack checks to the current project.
   - Never silently skip an uncovered technology.

---

## The 10-Domain Security & Resilience Matrix

Every audit and pre-deploy review must evaluate these 10 domains:

### A. Backend, APIs, and Data (Critical)
1. **Access Control & Authorization (IDOR/BOLA, BFLA, BOPLA / Mass Assignment)**
   - Enforce server-side resource ownership (`tenant_id` + `user_id`) on every read/write by ID.
   - Protect `/admin` and internal routes in server middleware and data-access handlers — never UI-only.
   - Block privilege fields (`role`, `isAdmin`, `plan`, `balance`, `credits`) in public payloads using explicit input/output DTOs.
2. **Row-Level Security (RLS) & Data Exposure**
   - Require both `ENABLE ROW LEVEL SECURITY` and active policies (plus `FORCE ROW LEVEL SECURITY` where applicable) on every tenant/user table; forbid unrestricted anonymous access.
   - Use explicit column selectors / response DTOs so password hashes, tokens, secrets, and internal metadata never leak.
3. **Secrets & Environment Hygiene**
   - Zero private keys (`sk-`, `sk_live_`, `whsec_`, `AIza`, `service_role`, DB URLs) in frontend code, `NEXT_PUBLIC_*`, JS bundles, source maps, git history, or logs.
4. **Rate Limiting, Idempotency, Webhooks & Business Logic**
   - Rate-limit by IP/user on login, OTP, password reset, public forms, file uploads, and LLM/costly endpoints.
   - Enforce idempotency keys (`Idempotency-Key` / `dedup_key` with `UNIQUE` index) and atomic DB transactions on payments, orders, credits, and background jobs.
   - Enforce state-machine transitions server-side to prevent skipping mandatory steps (email/OTP verification, payment confirmation).
   - Verify cryptographic webhook signatures with constant-time comparison (`timingSafeEqual`) + replay timestamp window.

### B. AI / LLM Security
5. **Prompt Injection, Tool Authorization, Multi-Tenant RAG & Output Safety**
   - Strictly separate system instructions from untrusted user/document input with explicit delimiters.
   - Re-verify user/tenant permissions server-side before every tool call; enforce autonomy tiers (`off` / `draft` / `auto`) with mandatory human approval for payments, deletions, and external side effects.
   - Scope vector/RAG queries by `tenant_id` *before* similarity ranking.
   - Sanitize model outputs before rendering (prevent LLM-driven XSS) and enforce token/step/cost caps per session and tenant.

### C. Injection, Files, and Network
6. **Injection, XSS & Open Redirect**
   - Parameterized queries / safe ORM usage only; zero string-concatenated SQL/NoSQL/shell/template calls.
   - Strict output encoding / sanitization against stored, reflected, and DOM XSS (profiles, comments, chats, emails, PDFs).
   - Allowlist redirect parameters (`callbackUrl`, `next`, `returnTo`, `redirect_uri`) — allow only safe relative paths (`/^\/(?!\/)/`) or explicitly allowlisted origins.
7. **Secure File Uploads**
   - Defense in depth: extension allowlist, real MIME + magic-byte validation, format parser re-encoding (defeats 2025 magic-byte shift and polyglots), server-side size cap, sanitized random storage keys, isolated serving with `X-Content-Type-Options: nosniff` and no script execution (watch SVGs).
8. **Supply Chain, Dependencies & Security Headers**
   - Audit dependencies (`npm audit`, `dotnet list package --vulnerable`, `pip-audit`), committed lockfiles, pinned CI actions, SBOM/SLSA provenance.
   - Enforce CSP, strict CORS allowlist (never `*` with credentials), HSTS, `X-Frame-Options`, `X-Content-Type-Options`, and `Referrer-Policy`.

### D. Critical Flow Resilience & Edge-Case QA
9. **Auth Integrity & Account Lifecycle**
   - Server-side password strength policy, non-empty/exact-length OTP validation with attempt cap and expiry, support for OAuth private-relay emails (`privaterelay.appleid.com`), null-safe handling of partial OAuth profiles, and clean account deletion + re-registration with the same email (partial unique indexes / clean reactivation).
10. **Input Bounds, Concurrency & UI Resilience**
    - Synchronized `maxLength` in UI and backend, safe Unicode/emoji handling, double-submit locking on forms/checkouts, graceful recovery on mid-upload/mid-transaction network drop, strict UTC storage with edge timezone conversion, and responsive / dark-mode verification on security-critical screens.

---

## Threat Modeling & Adversarial Mindset

Before reporting findings, build a brief **STRIDE + MITRE ATT&CK** threat model:
- **Attacker profiles**: anonymous user, authenticated regular user, compromised admin/staff, cross-tenant user, insider with DB access, compromised dependency, prompt-injection attacker (if LLM in scope).
- **Entry points & trust boundaries**: every public route, auth boundary, Server Action / RPC, webhook, file upload, multi-tenant boundary, and inter-service call.
- **Adversarial checks**: test 50 parallel requests on state-changing endpoints (races/TOCTOU), replay signed payloads/webhooks, tamper IDs and hidden fields, test empty/huge/Unicode/RTL/null-byte inputs, check timing differences on auth/reset.

---

## Scope Discipline (Large Codebases)

When a repository is too large for a single pass, audit in this priority order and explicitly list what was in-scope vs. out-of-scope:
1. Auth, session management, OTP, and account lifecycle.
2. Multi-tenant isolation, RLS policies, and BOLA/BOPLA/BFLA hot zones.
3. Money, billing, webhooks, idempotency, and admin endpoints.
4. AI/LLM prompts, tool execution, RAG/vector queries, and output rendering.
5. File uploads, URL fetchers (SSRF), and redirect handlers.
6. Raw SQL / ORM raw calls / templates / shell invocations.
7. Secrets, env handling, frontend bundles, and logging.
8. Dependencies, lockfiles, CI/CD, Docker/Nginx/IaC.
9. Mobile/LAN/desktop surfaces and privacy/erasure compliance.

---

## Audit Report Output Format

Use this exact structure in Audit Mode:

1. **Vulnerability Summary**: counts (`Critical`, `High`, `Medium`, `Low`, `Info`), 1-paragraph executive summary, ASVS target level (1/2/3), and detected stack + any newly added stack references.
2. **Threat Model Summary**: attacker profiles, trust boundaries, sensitive assets, top 3 MITRE ATT&CK techniques.
3. **Detailed Findings** (ordered by severity, then exploitability):
   - `**[SEVERITY] Title**`
   - **Affected component** (file path / line / endpoint)
   - **Attacker profile** · **Standard reference** · **CWE** · **MITRE ATT&CK**
   - **Status**: `Confirmed Vulnerable` | `Suspicious Pattern` | `Needs Verification`
   - **Description** & **Step-by-step exploitation scenario** (with PoC / curl / snippet)
   - **Impact**
   - **Recommended fix** (concrete code/config diff) & **Effort** (`small` / `medium` / `large`)
   - **Verification** (exact test, command, or request that proves the fix works)
4. **Attack Chains**: how minor issues compose into high-impact exploits.
5. **Resilience & Edge-Case Gaps**: findings from Domains 9–10.
6. **Tooling & Next-Pass Recommendations**: SAST, DAST, SCA, secret scanning, SBOM/SLSA, and out-of-scope areas.

---

## Reference Index (Local Skill Files)

- `references/backend-api-rls.md` — Domains 1–4, 6–8 (BOLA/BOPLA/BFLA, RLS, secrets, rate limits, idempotency, webhooks, Open Redirect, file uploads, supply chain).
- `references/ai-llm-security.md` — Domain 5 (OWASP LLM Top 10 2025, prompt injection defenses, tool permissions, multi-tenant RAG, output XSS, cost caps).
- `references/resilience-qa-edgecases.md` — Domains 9–10 (auth/OTP/OAuth lifecycle, deletion & re-registration, Unicode/maxLength, concurrency, network drops, UTC, UI QA).
- `references/stacks-web-cloud.md` — Stack quick-wins: Next.js 15/16 & Node.js/TS, .NET/ASP.NET Core, Python/FastAPI, PostgreSQL/Supabase, Docker, Nginx, GitHub Actions CI/CD.
- `references/stacks-mobile-lan.md` — Stack quick-wins: Flutter/MASVS, IAP/subscriptions, SQLite, inter-process boundaries, SMB/Windows LAN, GDPR/Play/Apple account erasure.
- `scripts/quick-sec-scan.ps1` — Fast read-only PowerShell 7.6.5 pre-scan across secrets, RLS, XSS/eval, webhooks, and dependency audits.
