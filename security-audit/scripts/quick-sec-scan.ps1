<#
.SYNOPSIS
  Fast read-only security pre-scan for the `security-audit` skill.
.DESCRIPTION
  Detects the project stack and scans source files for common high-risk patterns:
  hardcoded secrets, sensitive NEXT_PUBLIC_/VITE_ vars, XSS/RCE sinks, SQL tables
  with tenant_id missing RLS, and optional dependency vulnerability checks.
.EXAMPLE
  pwsh -File 'C:\Proyectos\claude-skills\security-audit\scripts\quick-sec-scan.ps1' -TargetPath 'C:\Proyectos\Vinculo'
#>
[CmdletBinding()]
param(
  [Parameter(Mandatory = $true)]
  [string]$TargetPath,
  [switch]$RunDepAudit
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

if (-not (Test-Path -LiteralPath $TargetPath)) {
  Write-Error "TargetPath does not exist: $TargetPath"
  exit 1
}

$root = (Resolve-Path -LiteralPath $TargetPath).Path
Write-Host "=== Security Quick Pre-Scan ===" -ForegroundColor Cyan
Write-Host "Target: $root"

# 1. Detect stack
$stacks = @()
if (Test-Path (Join-Path $root 'package.json')) {
  $pkg = Get-Content -LiteralPath (Join-Path $root 'package.json') -Raw
  $stacks += 'Node.js/JS'
  if ($pkg -match '"next"') { $stacks += 'Next.js' }
  if ($pkg -match '"ai"|"@ai-sdk|openai|anthropic|@google/genai') { $stacks += 'AI/LLM' }
  if ($pkg -match 'supabase') { $stacks += 'Supabase' }
  if ($pkg -match 'drizzle-orm|prisma|pg') { $stacks += 'PostgreSQL/ORM' }
}
if (Get-ChildItem -LiteralPath $root -Filter '*.csproj' -Recurse -Depth 3 -ErrorAction SilentlyContinue) { $stacks += '.NET/C#' }
if ((Test-Path (Join-Path $root 'pyproject.toml')) -or (Test-Path (Join-Path $root 'requirements.txt'))) { $stacks += 'Python' }
if (Test-Path (Join-Path $root 'pubspec.yaml')) { $stacks += 'Flutter/Dart' }
if (Test-Path (Join-Path $root 'go.mod')) { $stacks += 'Go (check stack-gap protocol)' }
if (Test-Path (Join-Path $root 'Cargo.toml')) { $stacks += 'Rust (check stack-gap protocol)' }
if (Test-Path (Join-Path $root 'Dockerfile')) { $stacks += 'Docker' }

Write-Host "Detected stack: $(if ($stacks.Count) { $stacks -join ', ' } else { 'Unknown (inspect manually)' })" -ForegroundColor Yellow

$excludeDirRegex = '[\\/](node_modules|\.git|\.next|dist|build|out|bin|obj|coverage|\.venv|venv|__pycache__)[\\/]'
$sourceExts = @('.ts', '.tsx', '.js', '.jsx', '.mjs', '.cjs', '.cs', '.py', '.dart', '.go', '.rs', '.rb', '.php', '.java', '.env', '.yml', '.yaml', '.json', '.sql')

$files = Get-ChildItem -LiteralPath $root -Recurse -File -ErrorAction SilentlyContinue | Where-Object {
  ($_.FullName -notmatch $excludeDirRegex) -and
  ($sourceExts -contains $_.Extension.ToLowerInvariant()) -and
  ($_.Name -notmatch 'package-lock\.json|pnpm-lock\.yaml|yarn\.lock')
}

function Show-Matches {
  param(
    [string]$Title,
    [string]$Pattern,
    [object[]]$InputFiles,
    [int]$MaxResults = 25
  )
  $hits = @()
  foreach ($f in $InputFiles) {
    $res = Select-String -LiteralPath $f.FullName -Pattern $Pattern -ErrorAction SilentlyContinue
    if ($res) { $hits += $res }
    if ($hits.Count -ge $MaxResults) { break }
  }
  Write-Host "`n[$Title] ($($hits.Count) hit(s))" -ForegroundColor Cyan
  foreach ($h in ($hits | Select-Object -First $MaxResults)) {
    $rel = $h.Path.Replace($root, '').TrimStart('\', '/')
    Write-Host "  ${rel}:$($h.LineNumber): $($h.Line.Trim().Substring(0, [Math]::Min(120, $h.Line.Trim().Length)))"
  }
}

$codeFiles = $files | Where-Object { $_.Extension -notin @('.sql', '.json') -and $_.FullName -notmatch '[\\/](tests|__tests__|spec)[\\/]' }
$sqlFiles = $files | Where-Object { $_.Extension -eq '.sql' }

Show-Matches -Title 'Potential hardcoded secrets' -Pattern '(sk[-_](live|test|ant|proj)[-_][A-Za-z0-9]{16,}|whsec_[A-Za-z0-9]{16,}|AIza[0-9A-Za-z\-_]{35}|ghp_[A-Za-z0-9]{30,}|-----BEGIN (RSA |EC |OPENSSH )?PRIVATE KEY-----)' -InputFiles $codeFiles
Show-Matches -Title 'Suspicious public env vars (NEXT_PUBLIC_ / VITE_)' -Pattern '(NEXT_PUBLIC_|VITE_)[A-Z0-9_]*(SECRET|PRIVATE|SERVICE_ROLE|DATABASE_URL|API_KEY|TOKEN|PASSWORD)' -InputFiles $codeFiles
Show-Matches -Title 'XSS / RCE / Unsafe Deserialization sinks' -Pattern 'dangerouslySetInnerHTML|\.innerHTML\s*=|\beval\s*\(|new Function\s*\(|BinaryFormatter|pickle\.loads|yaml\.load\s*\(' -InputFiles $codeFiles
Show-Matches -Title 'Raw SQL / Shell execution sinks' -Pattern 'FromSqlRaw|queryRawUnsafe|sql\.raw\(|child_process|subprocess\.(run|Popen).*shell\s*=\s*True' -InputFiles $codeFiles

# Check SQL migrations for tenant_id tables without RLS
if ($sqlFiles.Count -gt 0) {
  Write-Host "`n[SQL migrations: tenant_id vs RLS check]" -ForegroundColor Cyan
  $rlsIssues = 0
  foreach ($sf in $sqlFiles) {
    $content = Get-Content -LiteralPath $sf.FullName -Raw -ErrorAction SilentlyContinue
    if (($content -match 'CREATE TABLE') -and ($content -match 'tenant_id') -and ($content -notmatch 'ENABLE ROW LEVEL SECURITY|enable_tenant_rls')) {
      $rel = $sf.FullName.Replace($root, '').TrimStart('\', '/')
      Write-Host "  WARN: $rel creates a table with tenant_id but has no RLS statement" -ForegroundColor Yellow
      $rlsIssues++
    }
  }
  if ($rlsIssues -eq 0) { Write-Host '  OK: all CREATE TABLE migrations with tenant_id include RLS.' -ForegroundColor Green }
}

if ($RunDepAudit) {
  Write-Host "`n[Dependency vulnerability audit]" -ForegroundColor Cyan
  Push-Location $root
  try {
    if (Test-Path (Join-Path $root 'package.json')) {
      Write-Host '  Running: npm audit --omit=dev --audit-level=high'
      npm audit --omit=dev --audit-level=high
    }
    if (Get-ChildItem -LiteralPath $root -Filter '*.csproj' -Recurse -Depth 2 -ErrorAction SilentlyContinue) {
      Write-Host '  Running: dotnet list package --vulnerable --include-transitive'
      dotnet list package --vulnerable --include-transitive
    }
  } finally {
    Pop-Location
  }
}

Write-Host "`n=== Quick Pre-Scan Complete ===" -ForegroundColor Cyan
