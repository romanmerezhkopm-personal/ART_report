# export_handover.ps1 - hand /weekly_ART_report to another person as a self-contained copy.
#
#   powershell -File export_handover.ps1 -OutDir <new or empty folder> [-IncludeHistory]
#   powershell -File export_handover.ps1 -CheckOnly        # only check the source files
#
# Makes <OutDir>\ART_report (the repo files the skill needs: no git history, no token, no reports) and
# <OutDir>\guardrails (the shared engine they dot-source), then <OutDir>.zip. The recipient keeps both folders
# side by side, makes ART_report a repository of HIS OWN and pushes there (decision 04.12.2026: push is allowed,
# but only to a separate repository of the person who runs the skill - the copy carries no git remote at all,
# so it cannot point back to this one). Install steps for the recipient: README.md.
# Each step fails the export, none of them only warns:
#   1. source check - Find-HandoverProblems (..\guardrails\handover_check.ps1) with this repo's parameters below:
#                     no drive-letter path, every dot-sourced .ps1 shipped, no decision routed to the author.
#   2. copy         - into a NEW or EMPTY folder only, never over an earlier export.
#   3. re-read      - the same check on the copy; every file byte-equal to its source; no asana_pat.txt.
#   4. smoke run    - in the copy: both offline tests pass; run_art_report.ps1 -CheckSetup finds the engine next
#                     to the copy and stops on the missing token (the copy has none by design).
#   5. zip          - re-read: the archive holds exactly the copied files.
# -IncludeHistory also copies time_data_*.json (names and hours of employees): without them the recipient's
# first report has no comparison with the previous month and no monthly trend. Off by default.
# Thin test: test_handover.ps1. Not shipped itself (not needed to run the report).
param(
    [string]$OutDir,
    [switch]$IncludeHistory,
    [switch]$CheckOnly
)

# --- this repo's parameters ---------------------------------------------------------------------------------
# What the skill needs on another machine. Not shipped: the 3month / art_tasks_week scripts (other skills),
# reports and data of this repo, this export and its test, fixtures.
$HANDOVER_REPO_FILES = @(
    '.claude\skills\weekly_ART_report\SKILL.md', 'README.md', 'CONTEXT.md', '.gitignore', '_config.yml',
    'run_art_report.ps1', 'art_exclusions.ps1', 'check_art_run.ps1', 'test_art_exclusions.ps1', 'test_asana_http.ps1')
$HANDOVER_ENGINE_FILES = @('asana_http.ps1')   # from ..\guardrails, shipped as guardrails\ next to the repo copy
# Decision 04.12.2026: every decision belongs to whoever runs the skill, nobody is sent to the author with
# questions. Case-sensitive. "Roman Merezhko" passes: an Asana user in $ART_BASE_EXCLUDED is data.
$HANDOVER_FORBIDDEN = [ordered]@{
    'author-ru'   = -join [char[]](0x420, 0x43E, 0x43C, 0x430, 0x43D)   # the author's first name in Cyrillic, any case ending (char codes: this file stays ASCII)
    'author-en'   = '\bRoman\b(?!\s+Merezhko)'          # "Roman's request 03.09.2026", "(Roman, 03.11.2026)"
    'author-word' = '\bhis (direct )?word\b'            # "re-include only on his direct word"
    'author-repo' = 'romanmerezhkopm'                   # the author's GitHub account: no push target or Pages link there
}
$src      = $PSScriptRoot
$guardSrc = Join-Path (Split-Path $src -Parent) 'guardrails'
. (Join-Path $guardSrc 'handover_check.ps1')
$SHIPPED_SCRIPTS = @(@($HANDOVER_REPO_FILES) + @($HANDOVER_ENGINE_FILES) | Where-Object { $_ -like '*.ps1' } | ForEach-Object { Split-Path $_ -Leaf })

function Get-HandoverProblems([string]$RepoRoot, [string]$GuardRoot) {
    @(Find-HandoverProblems -Root $RepoRoot -Files $HANDOVER_REPO_FILES -ShippedScripts $SHIPPED_SCRIPTS -Forbidden $HANDOVER_FORBIDDEN) +
    @(Find-HandoverProblems -Root $GuardRoot -Files $HANDOVER_ENGINE_FILES -ShippedScripts $SHIPPED_SCRIPTS -Forbidden $HANDOVER_FORBIDDEN)
}
if ($MyInvocation.InvocationName -eq '.') { return }   # dot-sourced by test_handover.ps1: definitions only

$ErrorActionPreference = 'Stop'
function Show-Problems($List, [string]$Where) {
    Write-Host "FAIL  ${Where}: $(@($List).Count) problem(s) - fix them before handing the skill over:"
    foreach ($x in $List) { Write-Host ("  {0}:{1}  [{2}]  {3}" -f $x.File, $x.Line, $x.Kind, $x.Text) }
}

# 1. source
$p = @(Get-HandoverProblems $src $guardSrc)
if ($p.Count) { Show-Problems $p 'source'; exit 1 }
Write-Host "PASS  source: $($HANDOVER_REPO_FILES.Count + $HANDOVER_ENGINE_FILES.Count) files - no absolute path, no missing dependency, no decision routed to the author"
if ($CheckOnly) { exit 0 }

# 2. copy
if (-not $OutDir) { throw "-OutDir is required: a new or empty folder" }
$OutDir = $OutDir.TrimEnd('\', '/')
$zip = "$OutDir.zip"
if ((Test-Path -LiteralPath $OutDir) -and @(Get-ChildItem -Force -LiteralPath $OutDir).Count) { throw "$OutDir is not empty - give a new folder, an earlier export is never overwritten" }
if (Test-Path -LiteralPath $zip) { throw "$zip already exists - give a new folder, an earlier export is never overwritten" }
$repoDst  = Join-Path $OutDir 'ART_report'
$guardDst = Join-Path $OutDir 'guardrails'
$pairs = New-Object System.Collections.Generic.List[object]
foreach ($f in $HANDOVER_REPO_FILES)   { $pairs.Add(@((Join-Path $src $f), (Join-Path $repoDst $f))) }
foreach ($f in $HANDOVER_ENGINE_FILES) { $pairs.Add(@((Join-Path $guardSrc $f), (Join-Path $guardDst $f))) }
if ($IncludeHistory) { foreach ($j in Get-ChildItem -LiteralPath $src -Filter 'time_data_*.json') { $pairs.Add(@($j.FullName, (Join-Path $repoDst $j.Name))) } }
foreach ($pr in $pairs) {
    New-Item -ItemType Directory -Force (Split-Path $pr[1] -Parent) | Out-Null
    Copy-Item -LiteralPath $pr[0] -Destination $pr[1]
}

# 3. re-read the copy
$p = @(Get-HandoverProblems $repoDst $guardDst)
if ($p.Count) { Show-Problems $p 'copy'; exit 1 }
$changed = @($pairs | Where-Object { (Get-FileHash -LiteralPath $_[0]).Hash -ne (Get-FileHash -LiteralPath $_[1]).Hash })
$all     = @(Get-ChildItem -Recurse -File -Force -LiteralPath $OutDir)
$tokens  = @($all | Where-Object { $_.Name -eq 'asana_pat.txt' })
if ($changed.Count -or $tokens.Count -or $all.Count -ne $pairs.Count) {
    throw "copy is not the source: $($changed.Count) file(s) differ, $($tokens.Count) token file(s), $($all.Count) files where $($pairs.Count) expected"
}
Write-Host "PASS  copy: $($all.Count) files byte-equal to the source, no asana_pat.txt"

# 4. smoke run in the copy (another folder, so a path still leading to this machine's repo would show up)
$ErrorActionPreference = 'Continue'   # PS 5.1: stderr of a child process under 'Stop' would abort right here
foreach ($t in 'test_art_exclusions.ps1', 'test_asana_http.ps1') {
    $o = & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $repoDst $t) -OfflineOnly 2>&1 | Out-String
    if ($LASTEXITCODE -ne 0) { Write-Host $o; Write-Host "FAIL  $t -OfflineOnly in the copy"; exit 1 }
    Write-Host "PASS  $t -OfflineOnly in the copy: $([regex]::Matches($o, '(?m)^PASS').Count) checks"
}
$o = & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $repoDst 'run_art_report.ps1') -CheckSetup 2>&1 | Out-String
$code = $LASTEXITCODE
if ($o -match 'Shared engine not found' -or $code -eq 0 -or $o -notmatch 'Asana token not found') {
    Write-Host $o; Write-Host "FAIL  run_art_report.ps1 -CheckSetup in the copy: expected the engine found and a stop on the missing token"; exit 1
}
Write-Host "PASS  run_art_report.ps1 -CheckSetup in the copy: engine found next to the copy, stops on the missing token"
$ErrorActionPreference = 'Stop'

# 5. zip, re-read
Compress-Archive -Path $repoDst, $guardDst -DestinationPath $zip
Add-Type -AssemblyName System.IO.Compression.FileSystem
$z = [System.IO.Compression.ZipFile]::OpenRead($zip)
try { $inZip = @($z.Entries | Where-Object { $_.Name }).Count } finally { $z.Dispose() }
if ($inZip -ne $pairs.Count) { throw "zip holds $inZip files, $($pairs.Count) expected" }
Write-Host "PASS  zip: $inZip files"
Write-Host "`nHandover ready:`n  folder: $OutDir`n  zip:    $zip`n  history (time_data_*.json): $(if ($IncludeHistory) { 'included' } else { 'not included' })"
exit 0
