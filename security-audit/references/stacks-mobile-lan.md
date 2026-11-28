# Stack Quick-Wins: Mobile, Desktop/LAN, Embedded DB & Privacy Erasure

Load only the sections relevant to the target project.

---

## Mobile / Flutter — OWASP MASVS

Audit mobile apps (including Flutter clients) against MASVS profiles:
- **MASVS-STORAGE**: store tokens and PII in `flutter_secure_storage` (iOS Keychain / Android Keystore), never plaintext `SharedPreferences`.
- **MASVS-CRYPTO**: use platform crypto primitives; never roll custom crypto.
- **MASVS-AUTH**: revoke tokens on logout, require biometric re-auth for sensitive actions, avoid forever-valid device-bound tokens.
- **MASVS-NETWORK**: disable cleartext HTTP (`networkSecurityConfig` Android, `NSAppTransportSecurity` iOS); apply TLS pinning where the threat model warrants (`http_certificate_pinning` or custom `SecurityContext`). Note: Flutter ignores system proxy by default; test MITM behavior with Burp/mitmproxy.
- **MASVS-PLATFORM**: validate deep links (`scheme://...`), harden WebViews, avoid sensitive data on clipboard.
- **MASVS-CODE**: treat the client as hostile (all `--dart-define` / bundled values are recoverable); enforce all authorization server-side; obfuscate release builds (`--obfuscate --split-debug-info=...`); scan deps (`flutter pub outdated --mode=security`).
- **MASVS-RESILIENCE**: anti-tamper / root-jailbreak detection when warranted (financial or regulated apps).

---

## In-App Purchases & Subscription Integrity (IAP, Receipts, Webhooks)

- **Server-side verification mandatory**: validate Google Play purchase tokens via Play Developer API and Apple receipts/JWS via App Store Server API. Never trust client-reported plan, price, cycle, or entitlement.
- **Server-authoritative entitlement**: paid status lives in a DB row written only by validated server paths — never trust `SharedPreferences`/`localStorage`.
- **Webhook trust**: verify provider signatures (Stripe, LemonSqueezy, RevenueCat) and derive the user from the validated payload, not client-supplied IDs.
- **Replay & idempotency**: deduplicate by order/purchase token ID and persist tokens to prevent double-grants or cross-account replay.

---

## SQLite

- **Concurrency & integrity**: set `PRAGMA journal_mode=WAL; PRAGMA busy_timeout=3000; PRAGMA foreign_keys=ON;` on every connection (foreign keys are OFF by default in SQLite).
- **Access control & encryption**: SQLite has no per-user ACL or native encryption — protect at the OS filesystem level and use SQLCipher or full-disk encryption for sensitive data.
- **Connection string safety**: never construct `Data Source` paths from user input (risk of `;Password=` / `;Mode=` injection).
- **Transactions & backups**: keep write transactions short to prevent `SQLITE_BUSY` starvation; schedule periodic `PRAGMA wal_checkpoint` and file-level backups.

---

## Intra-Service Trust Boundaries, SMB & Windows Desktop Deployments

### Multi-Process Internal Services
- Treat every internal service as untrusted, even on localhost.
- Bind to `127.0.0.1` (not `0.0.0.0`), require a startup-generated `X-Internal-Token` (`>= 256-bit`), validate inputs independently on the callee, and prefer stateless workers over giving every internal process direct DB write access.

### SMB / Windows LAN File Sharing
- Enable SMB 3.0+ signing and encryption (`RequireSecuritySignature`, `EncryptData` via `Set-SmbServerConfiguration`) so DB/file traffic never crosses the LAN in cleartext.
- Never grant "Everyone" / "Todos" full access; restrict BOTH share permissions AND NTFS ACLs to dedicated machine/service accounts.
- Avoid SQLite over SMB (lock contention, corruption on drop); place an API in front of local SQLite.
- Pin static server IPs, store credentials in Windows Credential Manager (`cmdkey`) — never in scripts — and enable Windows Object Access auditing.

### Windows Desktop / Workstation Services
- Avoid auto-start batch scripts in the user Startup folder (inherits admin privileges, no isolation/restart). Use Windows Services (`sc.exe` / NSSM) or Task Scheduler with `RunLevel="LeastPrivilege"`.
- Enforce OS-level Windows Firewall allowlists for required ports only; document any Defender exclusion as an explicit risk.

---

## Data Deletion & Privacy Compliance (GDPR Art. 17, CCPA, Google Play / Apple)

Applies to any app with account creation (Google Play & Apple require both in-app deletion AND a public web URL for account/data deletion):
- **Enumerate, then prove**: list every table, blob store, cache, and third-party processor holding user/tenant data. Verify deletion via real `ON DELETE CASCADE` FKs or explicit delete queries (do not assume `auth.admin.deleteUser` cleans up `TEXT`-keyed tables).
- **Completeness test**: after deleting a test user, query every table by their IDs and assert 0 rows (except legally required anonymized billing/tax records).
- **Payment data**: never store PAN/CVV (PCI-DSS); cancel active subscriptions at the payment provider on deletion and remove raw purchase tokens.
- **Don't forget edges**: push/device tokens, uploaded files/receipts/OCR images, IP/access logs, analytics, and backup retention windows.
- **Shared-tenant owner**: deleting the sole owner of a shared org must either block (require ownership transfer) or reassign — never orphan co-members' data.
