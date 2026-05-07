# Script para inicializar el repo claude-skills y subir a GitHub (cuenta od1n).
# Asumo que ya:
#   1. Creaste el repo VACIO en https://github.com/new (logueado como od1n)
#      con nombre "claude-skills" (privado o publico, lo que prefieras).
#   2. Configuraste el alias SSH github-od1n en ~/.ssh/config (apuntando
#      a la SSH key id_ed25519_od1n).
#
# Despues corre este script desde la carpeta donde extraiste el paquete.

# >>> EDITAR si tu username de GitHub no es "od1n" <<<
$githubUser = "od1n"
$repoName = "claude-skills"

git init
git add .
git commit -m "init: 5 skills (premortem, security-audit, bash-write, dotnet-ef-pg-tests, ga-trx-debug)"
git branch -M main
git remote add origin "git@github-od1n:$githubUser/$repoName.git"
git push -u origin main

Write-Host ""
Write-Host "Repo pusheado a https://github.com/$githubUser/$repoName"
Write-Host ""
Write-Host "Para usar las skills en otro computador (Windows):"
Write-Host "  git clone git@github-od1n:$githubUser/$repoName.git `"`$env:USERPROFILE\.claude\skills`""
Write-Host ""
Write-Host "Para Mac/Linux:"
Write-Host "  git clone git@github-od1n:$githubUser/$repoName.git ~/.claude/skills"
Write-Host ""
Write-Host "(Recordatorio: en cada nuevo computador hay que repetir el setup de"
Write-Host " la SSH key od1n + el alias github-od1n en ~/.ssh/config.)"
