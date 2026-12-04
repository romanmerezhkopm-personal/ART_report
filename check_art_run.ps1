# Post-run check for /weekly_ART_report: re-reads the report the run just wrote and, optionally, diffs its
# data against the copy saved before the rebuild. Run after every run_art_report.ps1, before reporting.
#
#   powershell -File check_art_run.ps1 -Month 2026-11 [-PreviousJson <copy>\time_data_2026-11.json]
#
# 1) HTML rules (exit 1 on any violation) - the rules live in art_exclusions.ps1, this re-reads the result:
#    - plates count = header "Направлений ART" (Get-ArtDirectionCards, decision 01.12.2026);
#    - no plate with 0 h (decision 01.12.2026: "не публикуй плашку, если в проекте 0 часов");
#    - no "0 / 0% / 0" row in "CAS vs игровые проекты" (Select-ArtProjectsWithHours, decision 01.12.2026).
#    blocks: run 01.12.2026 15:32 - 18 plates (TechART, HR Request, Motion Design at 0 h) under a header of 15;
#            run 01.12.2026 16:56 - plates fine, 3 zero rows in CAS vs game (Product page header, TechART, HR Request).
#    passes: run 01.12.2026 17:24 - 15 plates = 15 in the header, no zero plate, no zero row.
#    - none of the 14 Motion Design people excluded by name appears anywhere in the report (decision 01.12.2026:
#      "Исключи всех сотрудников Motion Design ... и больше не включай их в отчет без моего прямого
#      указания"). Own copy of that list on purpose - it must not follow an edit of art_exclusions.ps1.
#      Re-including someone needs the direct word of whoever runs the skill: then remove the name here, in the test and in the rule.
#      blocks: run 01.12.2026 17:59 - all 14 in "Сравнение" (October) and the employee sparklines;
#      passes: run 01.12.2026 18:48 - none of them anywhere. Whitespace-tolerant ("Vitalii  Timokhin").
# 2) -PreviousJson: hours per logger (portfolio / external) and per task, old -> new, from by_logger. Raw
#    minutes - excluded people included - so a difference is a fact about Asana records, not about the rules.
#    Every hour of difference should be explained by a logger before the new report is trusted (01.12.2026:
#    +496 h = batches of "Art management November" by Alisa Nadvorna and Semen Khmelnytskyi + "Недовантажений").
param(
    [Parameter(Mandatory = $true)] [ValidatePattern('^\d{4}-\d{2}$')] [string]$Month,
    [string]$PreviousJson,
    [string]$Dir   # where ART_report_<Month>.html / time_data_<Month>.json are (a saved copy too); default: next to this script
)
$ErrorActionPreference = 'Stop'
# not a param default: in Windows PowerShell 5.1 $PSScriptRoot is empty there (found 01.12.2026, first run without -Dir)
if (-not $Dir) { $Dir = $PSScriptRoot }
$inv = [System.Globalization.CultureInfo]::InvariantCulture
$htmlPath = Join-Path $Dir "ART_report_$Month.html"
$jsonPath = Join-Path $Dir "time_data_$Month.json"
$fail = 0
function Check([string]$name, [bool]$ok) { if ($ok) { Write-Host "PASS  $name" } else { Write-Host "FAIL  $name"; $script:fail++ } }

# --- 1. the report as written ----------------------------------------------------------------------------
$h = [System.IO.File]::ReadAllText($htmlPath, [System.Text.Encoding]::UTF8)
$hdr = [regex]::Match($h, '<div class="stat-val">(\d+)</div><div class="stat-lbl">&#1053;&#1072;&#1087;&#1088;&#1072;&#1074;&#1083;&#1077;&#1085;&#1080;&#1081; ART</div>')
$plates = @([regex]::Matches($h, '<div class="dept-card"><div class="dept-name">([^<]*)</div><div class="dept-pct-big">[^<]*</div><div class="dept-hours-small">([\d.]+) ') |
            ForEach-Object { [pscustomobject]@{ Name = $_.Groups[1].Value; Hours = [double]::Parse($_.Groups[2].Value, $inv) } })
Check "header card 'directions ART' found" $hdr.Success
Check "plates: $($plates.Count), header: $($hdr.Groups[1].Value)" ($hdr.Success -and $plates.Count -eq [int]$hdr.Groups[1].Value)
$zeroPlates = @($plates | Where-Object { $_.Hours -le 0 } | ForEach-Object { $_.Name })
Check "no plate with 0 h$(if ($zeroPlates) { ': ' + ($zeroPlates -join ', ') })" ($zeroPlates.Count -eq 0)
$at = $h.IndexOf('id="cas-vs-game"')
if ($at -ge 0) {
    $zeroRows = @([regex]::Matches($h.Substring($at), '<tr><td>([^<]+)</td><td>0</td><td>0%</td><td>0</td></tr>') | ForEach-Object { $_.Groups[1].Value })
    Check "no 0 h row in CAS vs game$(if ($zeroRows) { ': ' + ($zeroRows -join ', ') })" ($zeroRows.Count -eq 0)
} else { Write-Host "SKIP  CAS vs game section not in the report" }
$NEVER_IN_REPORT = @('Denys Chornei', 'Dmytro Zasulskyi', 'Stas Batov', 'Polina Dimitrova', 'Ilnaz Khadiev', 'Serhii Horbunov', 'Vitalii Trenbach',
                     'Dmytro Miroshnichenko', 'Anton Tuz', 'Vitalii Timokhin', 'Arthur Dziamko', 'Anton Matsenko', 'Illia Natalukha', 'Oksana Tsvyntarna')
$present = @($NEVER_IN_REPORT | Where-Object { $h -match ((($_ -split '\s+') | ForEach-Object { [regex]::Escape($_) }) -join '\s+') })
Check "no Motion Design person excluded by name (14) appears in the report$(if ($present) { ': ' + ($present -join ', ') })" ($present.Count -eq 0)

# --- 2. what changed in the data since the previous run --------------------------------------------------
if ($PreviousJson) {
    function Read-Run($p) { $j = Get-Content $p -Raw -Encoding UTF8 | ConvertFrom-Json; $r = @{}; foreach ($pr in $j.PSObject.Properties) { $r[$pr.Name] = $pr.Value }; $r }
    function Get-LoggerMinutes($t) { $r = @{}; if ($t.PSObject.Properties['by_logger'] -and $t.by_logger) { foreach ($p in $t.by_logger.PSObject.Properties) { $r[$p.Name] = [double]$p.Value } }; $r }
    $old = Read-Run $PreviousJson; $new = Read-Run $jsonPath
    $people = @{}
    foreach ($side in 'old', 'new') {
        $run = if ($side -eq 'old') { $old } else { $new }
        foreach ($g in $run.Keys) {
            $t = $run[$g]; $kind = if ($t.external) { 'ext' } else { 'port' }
            $lm = Get-LoggerMinutes $t
            foreach ($n in $lm.Keys) {
                if (-not $people.ContainsKey($n)) { $people[$n] = @{ old_port = 0.0; new_port = 0.0; old_ext = 0.0; new_ext = 0.0 } }
                $people[$n]["${side}_$kind"] += $lm[$n] / 60
            }
        }
    }
    Write-Host "`n=== per logger, h: portfolio old -> new | external old -> new (changed only) ==="
    foreach ($n in ($people.Keys | Sort-Object)) {
        $p = $people[$n]
        if ([math]::Abs($p.new_port - $p.old_port) -gt 0.01 -or [math]::Abs($p.new_ext - $p.old_ext) -gt 0.01) {
            Write-Host ("{0,-28} port {1,7:N1} -> {2,7:N1} ({3,6:+0.0;-0.0}) | ext {4,6:N1} -> {5,6:N1}" -f $n, $p.old_port, $p.new_port, ($p.new_port - $p.old_port), $p.old_ext, $p.new_ext)
        }
    }
    $sumOld = ($people.Values | ForEach-Object { $_.old_port } | Measure-Object -Sum).Sum
    $sumNew = ($people.Values | ForEach-Object { $_.new_port } | Measure-Object -Sum).Sum
    Write-Host ("portfolio raw total, h: {0:N1} -> {1:N1}" -f $sumOld, $sumNew)
    Write-Host "`n=== tasks whose logged time changed (top 25 by |delta|) ==="
    $rows = foreach ($g in (@($old.Keys) + @($new.Keys) | Sort-Object -Unique)) {
        $o = if ($old.ContainsKey($g)) { Get-LoggerMinutes $old[$g] } else { @{} }
        $n = if ($new.ContainsKey($g)) { Get-LoggerMinutes $new[$g] } else { @{} }
        $om = [double]($o.Values | Measure-Object -Sum).Sum; $nm = [double]($n.Values | Measure-Object -Sum).Sum
        if ([math]::Abs($nm - $om) -gt 0.5) {
            $t = if ($new.ContainsKey($g)) { $new[$g] } else { $old[$g] }
            [pscustomobject]@{ delta = ($nm - $om) / 60; ext = [bool]$t.external; name = [string]$t.name; dir = [string]$t.art_direction; who = (@($n.Keys) + @($o.Keys) | Sort-Object -Unique) -join ', ' }
        }
    }
    @($rows) | Sort-Object { -[math]::Abs($_.delta) } | Select-Object -First 25 | ForEach-Object {
        Write-Host ("{0,7:+0.0;-0.0} h  {1}  {2} | {3} | {4}" -f $_.delta, $(if ($_.ext) { 'EXT ' } else { 'PORT' }), $_.name, $_.dir, $_.who)
    }
    Write-Host "changed tasks: $(@($rows).Count)"
}

if ($fail) { Write-Host "`n$fail check(s) FAILED - do not report this run as done"; exit 1 } else { Write-Host "`nReport checks passed"; exit 0 }
