# Claude Skills — od1n

Coleccion personal de skills de Claude Code para usar en cualquier proyecto.

## Que hay aqui

- `premortem/` — premortem estructurado de un proyecto.
- `security-audit/` — auditoria de seguridad, pentesting, IA/LLM y resiliencia (modular: `SKILL.md` + `references/` + `scripts/quick-sec-scan.ps1`, auto-evolutiva por stack).
- `bash-write-large-files/` — escribir archivos grandes con bash sin issues.
- `dotnet-ef-postgres-integration-tests/` — Testcontainers + EF Core + Postgres.
- `github-actions-trx-debug/` — debugging de TRX corruptos en GH Actions.

## Como usarlas en otro computador

### Opcion 1: skills globales del usuario (recomendado)

Clonar este repo dentro del directorio que Claude Code lee como skills
del usuario:

**Windows:**
```powershell
git clone git@github-od1n:od1n/claude-skills.git "$env:USERPROFILE\.claude\skills"
```

**Mac / Linux:**
```bash
git clone git@github-od1n:od1n/claude-skills.git ~/.claude/skills
```

Despues abris cualquier proyecto en Claude Code y las skills aparecen
disponibles automaticamente.

### Opcion 2: skills del proyecto

Si querias que solo aparezcan en un proyecto especifico:

```bash
git clone git@github-od1n:od1n/claude-skills.git <proyecto>/.claude/skills
```

## Sincronizar cambios

Si hicieras cambios en una skill (en cualquier computador):

```bash
cd ~/.claude/skills    # o donde la hayas clonado
git add .
git commit -m "feat(skill-name): describe el cambio"
git push
```

En los demas computadores, antes de empezar a trabajar:

```bash
cd ~/.claude/skills
git pull
```

## Como agregar una skill nueva

Crear `<nombre>/SKILL.md` con frontmatter:

```yaml
---
name: nombre
description: descripcion corta (1 linea, lo que aparece cuando alguien
busca skills por keyword)
---
```

Despues el procedimiento en markdown.

## Origen

Estas skills se desarrollaron como parte del proyecto **HomeChef Pro**
(SaaS de comida casera venezolana, .NET 10 + Flutter). El historico de
uso esta en `od1n/homechef-pro` (privado).
