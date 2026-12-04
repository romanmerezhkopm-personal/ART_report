# Thin test for the shared engine ..\guardrails\handover_check.ps1 with this repo's parameters
# (export_handover.ps1: what is shipped, what must not be in it).
# Run:  powershell -File test_handover.ps1
# Fixtures are real - the files as they were before the handover (04.12.2026): run_art_report.ps1,
# check_art_run.ps1, test_art_exclusions.ps1 and generate_3m_time_share.ps1 at commit 8c0b6e0, and SKILL.md of
# 01.12.2026 (fixtures\handover\SKILL_2026-12-01.md, it was outside git then). fixtures\ is LOCAL ONLY (.gitignore:
# notes about named people's time records, public repo) - this test runs where the fixture is and fails without it.
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'export_handover.ps1')   # parameters + Get-HandoverProblems; dot-sourced = definitions only

$fail = 0
function Check([string]$name, [bool]$ok) { if ($ok) { Write-Host "PASS  $name" } else { Write-Host "FAIL  $name"; $script:fail++ } }
function Find-In([string]$Root, [string]$Rel) { @(Find-HandoverProblems -Root $Root -Files @($Rel) -ShippedScripts $SHIPPED_SCRIPTS -Forbidden $HANDOVER_FORBIDDEN) }
function Has($List, [int]$Line, [string]$Kind) { @($List | Where-Object { $_.Line -eq $Line -and $_.Kind -eq $Kind }).Count -gt 0 }

$tmp = Join-Path ([System.IO.Path]::GetTempPath()) ("art_handover_test_" + [guid]::NewGuid().ToString('N').Substring(0, 8))
New-Item -ItemType Directory $tmp | Out-Null
try {
    # --- must BLOCK: the real files before the handover ---------------------------------------------------
    foreach ($f in 'run_art_report.ps1', 'check_art_run.ps1', 'test_art_exclusions.ps1', 'generate_3m_time_share.ps1') {
        cmd /c "git -C `"$PSScriptRoot`" show 8c0b6e0:$f > `"$tmp\$f`""   # raw bytes, no console re-encoding
        if ($LASTEXITCODE -ne 0) { throw "git show 8c0b6e0:$f failed" }
    }
    $old = Find-In $tmp 'run_art_report.ps1'
    Check 'blocks $BASE = "D:\project\weekly_ART_report" (run_art_report.ps1:8 at 8c0b6e0)' (Has $old 8 'abs-path')
    Check 'blocks . "D:\project\guardrails\asana_http.ps1" (run_art_report.ps1:37)' (Has $old 37 'abs-path')
    Check "blocks the author as decision-maker in a code comment: Roman's request 03.09.2026 (run_art_report.ps1:50)" (Has $old 50 'author-en')
    $old = Find-In $tmp 'check_art_run.ps1'
    Check 'blocks "Re-including someone needs his direct word" (check_art_run.ps1:16)' (Has $old 16 'author-word')
    $old = Find-In $tmp 'test_art_exclusions.ps1'
    Check "blocks a check named after the author: all 14 of Roman's list ... his direct word (test_art_exclusions.ps1:200)" ((Has $old 200 'author-en') -and (Has $old 200 'author-word'))
    $old = Find-In $tmp 'generate_3m_time_share.ps1'
    Check 'blocks a dot-sourced engine that is not shipped: asana_portfolio.ps1 (generate_3m_time_share.ps1:59)' (Has $old 59 'missing-dep:asana_portfolio.ps1')
    $fx = Join-Path $PSScriptRoot 'fixtures\handover\SKILL_2026-12-01.md'
    Check "fixture present: fixtures\handover\SKILL_2026-12-01.md (local only, not in git)" (Test-Path -LiteralPath $fx)
    $old = Find-In (Join-Path $PSScriptRoot 'fixtures\handover') 'SKILL_2026-12-01.md'
    Check 'blocks SKILL.md of 01.12: script path D:\project\weekly_ART_report\run_art_report.ps1 (line 12)' (Has $old 12 'abs-path')
    Check 'blocks SKILL.md of 01.12: "ask <author> whether this is an artist" (line 140)' (Has $old 140 'author-ru')
    Check 'blocks SKILL.md of 01.12: "bring back only on <author>s word" in the description (line 3)' (Has $old 3 'author-ru')
    Check 'blocks SKILL.md of 01.12: the push target is the author''s GitHub repository (line 398)' (Has $old 398 'author-repo')
    Check "SKILL.md of 01.12: all 35 lines naming the author are found" (@($old | Where-Object { $_.Kind -eq 'author-ru' }).Count -eq 35)
    Check 'blocks a file listed for shipping that does not exist' ((@(Find-In $tmp 'no_such_file.ps1') | ForEach-Object Kind) -contains 'missing-file')

    # --- must PASS: the files as shipped now ---------------------------------------------------------------
    $now = @(Get-HandoverProblems $PSScriptRoot $guardSrc)
    foreach ($x in $now) { Write-Host ("      {0}:{1}  [{2}]  {3}" -f $x.File, $x.Line, $x.Kind, $x.Text) }
    Check "passes the shipped files as they are now (0 problems; 'Roman Merezhko' in `$ART_BASE_EXCLUDED is data, https://app.asana.com is no drive path)" ($now.Count -eq 0)
    Check "the copy needs only asana_http.ps1 from guardrails" (($HANDOVER_ENGINE_FILES -join ',') -eq 'asana_http.ps1')

    # --- end to end: export into a new folder, then refuse to overwrite it ----------------------------------
    if ($now.Count -eq 0) {
        $ErrorActionPreference = 'Continue'
        $o = & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'export_handover.ps1') -OutDir "$tmp\out" 2>&1 | Out-String
        $code = $LASTEXITCODE
        if ($code -ne 0) { Write-Host $o }
        Check "export into a new folder: exit 0, folder and zip made" ($code -eq 0 -and (Test-Path "$tmp\out\ART_report\run_art_report.ps1") -and (Test-Path "$tmp\out\guardrails\asana_http.ps1") -and (Test-Path "$tmp\out.zip"))
        Check "the copy carries no git remote and no token" (-not (Test-Path "$tmp\out\ART_report\.git") -and -not (Test-Path "$tmp\out\ART_report\asana_pat.txt"))
        $o = & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'export_handover.ps1') -OutDir "$tmp\out" 2>&1 | Out-String
        Check "a second export into the same folder is refused (never overwrites an earlier one)" ($LASTEXITCODE -ne 0 -and $o -match 'not empty')
        $ErrorActionPreference = 'Stop'
    } else { Check "end to end export (skipped: the source has problems)" $false }
} finally {
    Remove-Item -Recurse -Force -LiteralPath $tmp -ErrorAction SilentlyContinue   # the folder this test made, export and zip inside
}
if ($fail) { Write-Host "`n$fail check(s) FAILED"; exit 1 } else { Write-Host "`nAll checks passed"; exit 0 }
