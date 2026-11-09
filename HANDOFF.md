# HANDOFF — Habilidades y agentes personales (claude-skills y claude-cloud-ops)

> Respaldo preparado el 9 de noviembre de 2026.

## claude-skills

| Dato | Valor |
|---|---|
| Repositorio | https://github.com/od1n/claude-skills (público) — remoto SSH `git@github-od1n:od1n/claude-skills.git` |
| Carpeta local | `C:\Users\Toor\source\repos\claude-skills` |
| Último commit | `d5686c8` (10 jun 2026) |

Habilidades (`<nombre>\SKILL.md`): `premortem`, `security-audit`, `bash-write-large-files`, `dotnet-ef-postgres-integration-tests`, `github-actions-trx-debug`, `aspnetcore-sqlite-lan-api`, `fastapi-llm-extractor`, `repair-truncated-files`. Script de instalación `init.ps1`.

El formato `SKILL.md` (encabezado con `name` y `description` + procedimiento en Markdown) es de Claude, pero el contenido sirve como instrucciones para cualquier agente: basta con pedirle que lea el `SKILL.md` correspondiente.

Para otros agentes que leen `AGENTS.md`, se puede copiar el procedimiento de la habilidad dentro del `AGENTS.md` del proyecto donde se necesite.

## claude-cloud-ops

| Dato | Valor |
|---|---|
| Repositorio | https://github.com/od1n/claude-cloud-ops (privado) |
| Carpeta local | No existe en este equipo (la ruta del README, `C:\Users\TOOR\source\repos\Desarrollo\DesarrolloClaude\claude-cloud-ops`, ya no está). Solo en GitHub. |
| Último commit | `72293a4` (1 may 2026) |

Subagente `agents\cloud-ops.md` + 9 habilidades de configuración de servicios: Stripe (modo prueba y paso a producción), Vercel, Resend, Neon, secretos de GitHub, Sentry, DNS de dominios y Meta/WhatsApp. Para tenerlo local:

```powershell
git clone 'https://github.com/od1n/claude-cloud-ops.git' 'C:\Users\Toor\source\repos\claude-cloud-ops'
```
