# Thin test for art_exclusions.ps1 - who the ART report leaves out. Names are real (2026-10 run):
# Ivan Symkanych / Yurii Polukhin = GameDev members with Motion Design hours, Illia Natalukha / Anton Tuz =
# Motion Design artists outside GameDev.
# Run:  powershell -File test_art_exclusions.ps1            (offline + live)
#       powershell -File test_art_exclusions.ps1 -OfflineOnly
param([switch]$OfflineOnly)
$ErrorActionPreference = "Stop"
. "$PSScriptRoot\art_exclusions.ps1"

$fail = 0
function Check([string]$name, [bool]$ok) { if ($ok) { Write-Host "PASS  $name" } else { Write-Host "FAIL  $name"; $script:fail++ } }
function Throws([scriptblock]$b) { try { & $b; $false } catch { $true } }

$r = Resolve-ArtExcludedAssignees @('Roman Merezhko') @('Ivan Symkanych', 'Yurii Polukhin') @('Anton Tuz', 'Illia Natalukha')
# --- must EXCLUDE -----------------------------------------------------------
Check "GameDev member is excluded" (($r.Excluded -contains 'Ivan Symkanych') -and ($r.Excluded -contains 'Yurii Polukhin'))
Check "Roman Merezhko stays excluded" ($r.Excluded -contains 'Roman Merezhko')
# --- must KEEP --------------------------------------------------------------
Check "(mechanics) an artist outside the given teams stays in (Natalukha here; in the real list he is excluded since 01.12)" ($r.Excluded -notcontains 'Illia Natalukha')
Check "Unassigned stays in (its hours belong to project totals)" ($r.Excluded -notcontains 'Unassigned')
$r = Resolve-ArtExcludedAssignees @('Roman Merezhko') @('Ivan Symkanych', 'Anton Tuz') @('Anton Tuz')
Check "person in BOTH teams stays in and is reported as a conflict" (($r.Excluded -notcontains 'Anton Tuz') -and ($r.Conflicts -contains 'Anton Tuz'))
# --- must BLOCK -------------------------------------------------------------
Check "empty GameDev team throws (no silent report with developers)" (Throws { Resolve-ArtExcludedAssignees @('Roman Merezhko') @() @('Anton Tuz') })
Check "Maryna Riabokon is in the base exclusion list" ($ART_BASE_EXCLUDED -contains 'Maryna Riabokon')
Check "Denys Drahanov is in the base exclusion list" ($ART_BASE_EXCLUDED -contains 'Denys Drahanov')

# --- hours go to whoever LOGGED them (Get-ArtPersonHours) -------------------------------------------
# Real October 2026 tasks: Maryna / Pavlo Gorpenko = assignees of CPP requests, the 8 h were logged by
# artists Katerina Grimailo / Artem Surin.
$ex = @('Roman Merezhko', 'Maryna Riabokon', 'Ivan Symkanych')
function Same($a, [hashtable]$b) { ($a.Count -eq $b.Count) -and -not ($b.Keys | Where-Object { [math]::Abs([double]$a[$_] - $b[$_]) -gt 0.001 }) }
# must COUNT for the logger
Check "assignee Maryna, logged by Katerina -> 8 h to Katerina" (Same (Get-ArtPersonHours @{ assignee = 'Maryna Riabokon'; hours = 8; by_logger = @{ 'Katerina Grimailo' = 480 } } $ex) @{ 'Katerina Grimailo' = 8 })
Check "assignee Pavlo (not excluded), logged by Artem -> 8 h to Artem, none to Pavlo" (Same (Get-ArtPersonHours @{ assignee = 'Pavlo Gorpenko'; hours = 8; by_logger = @{ 'Artem Surin' = 480 } } $ex) @{ 'Artem Surin' = 8 })
Check "same task read back from time_data JSON (PSCustomObject)" (Same (Get-ArtPersonHours ('{"assignee":"Maryna Riabokon","hours":8,"by_logger":{"Katerina Grimailo":480}}' | ConvertFrom-Json) $ex) @{ 'Katerina Grimailo' = 8 })
Check "old record without by_logger falls back to the assignee" (Same (Get-ArtPersonHours ('{"assignee":"Anton Tuz","hours":160}' | ConvertFrom-Json) $ex) @{ 'Anton Tuz' = 160 })
# must DROP excluded loggers
Check "Maryna's own entries dropped, the artist's kept" (Same (Get-ArtPersonHours @{ assignee = 'Maryna Riabokon'; hours = 9; by_logger = @{ 'Maryna Riabokon' = 60; 'Katerina Grimailo' = 480 } } $ex) @{ 'Katerina Grimailo' = 8 })
Check "developer's own entries dropped (task counts for nobody)" ((Get-ArtPersonHours @{ assignee = 'Ivan Symkanych'; hours = 20; by_logger = @{ 'Ivan Symkanych' = 1200 } } $ex).Count -eq 0)
Check "old record of an excluded assignee counts for nobody" ((Get-ArtPersonHours ('{"assignee":"Roman Merezhko","hours":5}' | ConvertFrom-Json) $ex).Count -eq 0)
Check "status-based record (by_logger {} , 0 h) counts for nobody, no assignee fallback" ((Get-ArtPersonHours ('{"assignee":"Anton Tuz","hours":0,"by_logger":{}}' | ConvertFrom-Json) $ex).Count -eq 0)

# --- Find-ArtOutsideLoggers: a non-artist brought in by the logger rule ----------------------------
# Real October 2026: Drahanov logged 3 h on Oleksandr Smyslovskyi's Motion Design task, none on his own.
# Polina Dimitrova (Motion Design, outside Art Team) logged 152 h on her own tasks + 16 h on Oksana's.
$art = @('Katerina Grimailo', 'Oleksandr Smyslovskyi')
$exNoDrahanov = @('Roman Merezhko', 'Maryna Riabokon')
# Records as in time_data_2026-10.json (task 1219252452211800 for Drahanov); the Roman Merezhko one is constructed:
# an excluded person on someone else's task.
$oct = @(
    @{ assignee = 'Oleksandr Smyslovskyi'; by_logger = @{ 'Denys Drahanov' = 180 } },
    @{ assignee = 'Polina Dimitrova';      by_logger = @{ 'Polina Dimitrova' = 9120 } },
    @{ assignee = 'Oksana Tsvyntarna';     by_logger = @{ 'Polina Dimitrova' = 960 } },
    @{ assignee = 'Maryna Riabokon';       by_logger = @{ 'Katerina Grimailo' = 480 } },
    @{ assignee = 'Oksana Tsvyntarna';     by_logger = @{ 'Roman Merezhko' = 60 } },
    @{ assignee = 'Alisa Nadvorna'; external = $true; by_logger = @{ 'Alisa Nadvorna' = 480 } }
)
$found = @(Find-ArtOutsideLoggers $oct $art $exNoDrahanov)
# must FLAG
Check "outsider with hours only on others' tasks is flagged (Drahanov 3 h)" (($found.Count -eq 1) -and ($found[0].Name -eq 'Denys Drahanov') -and ($found[0].Hours -eq 3))
# must PASS
Check "outsider who also logs on own tasks is not flagged (Polina)" (@($found | Where-Object { $_.Name -eq 'Polina Dimitrova' }).Count -eq 0)
Check "Art Team member logging on someone else's task is not flagged (Katerina)" (@($found | Where-Object { $_.Name -eq 'Katerina Grimailo' }).Count -eq 0)
Check "excluded people and external tasks are not flagged (Roman Merezhko, Alisa ext)" (@($found | Where-Object { 'Roman Merezhko', 'Alisa Nadvorna' -contains $_.Name }).Count -eq 0)
Check "an outsider's EXTERNAL entries alone do not flag them" (@(Find-ArtOutsideLoggers @(@{ assignee = 'Oksana Tsvyntarna'; external = $true; by_logger = @{ 'Denys Drahanov' = 180 } }) $art $exNoDrahanov).Count -eq 0)
Check "once excluded, Drahanov is no longer flagged" (@(Find-ArtOutsideLoggers $oct $art $ART_BASE_EXCLUDED).Count -eq 0)
# The run script must wrap the call in @(): PS 5.1 unrolls a 1-element result to a bare PSCustomObject
# whose .Count is $null, so ONE outsider was silently not printed (05.11.2026: Dmytro Miroshnichenko,
# 24 h on Polina Dimitrova's task). Blocks: "$x = Find-ArtOutsideLoggers ..."; passes: "$x = @(Find-...".
$one = Find-ArtOutsideLoggers @(@{ assignee = 'Polina Dimitrova'; by_logger = @{ 'Dmytro Miroshnichenko' = 1440 } }) $art $exNoDrahanov
Check "(why) a bare single result has no usable .Count in this PowerShell" (-not $one.Count -or $PSVersionTable.PSVersion.Major -ge 6)
$calls = @(Select-String -Path "$PSScriptRoot\run_art_report.ps1" -Pattern '=\s*(@\()?\s*Find-ArtOutsideLoggers')
Check "run_art_report.ps1: every Find-ArtOutsideLoggers result is wrapped in @() ($($calls.Count) call)" ($calls.Count -ge 1 -and -not ($calls | Where-Object { $_.Line -notmatch '=\s*@\(\s*Find-ArtOutsideLoggers' }))

# --- Remove-UntrackedRows: only rows with time logged in the period are shown -------------------------
# Real October 2026 rows (time_data_2026-10.json): OverSpace = Anton Tuz's Motion task 4 h + 4 ART Ready
# rows 0 h (Kateryna Svyrydova's Screenshots Task, 2D ART pop-ups) - screenshot 04.11.2026;
# Obby All Games = only ART Ready rows, 0 h; Anna Hrabko's external task attributed to "No project".
function New-Rows { @{
    'os1'   = @{ attributed_project = 'OverSpace'; hours = 4.0; is_status_based = $false; assignee = 'Anton Tuz'; external = $false }
    'os2'   = @{ attributed_project = 'OverSpace'; hours = 0.0; is_status_based = $true;  assignee = 'Kateryna Svyrydova'; external = $false }
    'os3'   = @{ attributed_project = 'OverSpace'; hours = 0.0; is_status_based = $true;  assignee = 'Viktoriia Bahlai'; external = $false }
    'obby1' = @{ attributed_project = 'Obby All Games'; hours = 0.0; is_status_based = $true; assignee = 'Valentina Romashchenko'; external = $false }
    'obby2' = @{ attributed_project = 'Obby All Games'; hours = 0.0; is_status_based = $true; assignee = 'Vadym Flinta'; external = $false }
    'ext1'  = @{ attributed_project = 'Obby All Games'; hours = 4.0; is_status_based = $false; assignee = 'Anna Hrabko'; external = $true }
    'ext2'  = @{ attributed_project = 'No project'; hours = 4.0; is_status_based = $false; assignee = 'Anna Hrabko'; external = $true }
} }
$rows = New-Rows
$res = Remove-UntrackedRows $rows { param($t) $t.attributed_project }
# must LEAVE OUT
Check "0 h ART Ready rows inside a project with hours are dropped (OverSpace Screenshots Task, 2D pop-up)" (-not $rows.ContainsKey('os2') -and -not $rows.ContainsKey('os3'))
Check "project made only of 0 h rows disappears and is reported (Obby All Games)" (-not $rows.ContainsKey('obby1') -and -not $rows.ContainsKey('obby2') -and (($res.Projects -join ',') -eq 'Obby All Games') -and $res.Rows -eq 4)
# must KEEP
Check "row with logged hours stays (OverSpace, Anton Tuz 4 h); its project is not reported as gone" ($rows.ContainsKey('os1') -and $res.Projects -notcontains 'OverSpace')
Check "external tasks untouched, even with a 0 h project's name; they do not rescue it" ($rows.ContainsKey('ext1') -and $rows.ContainsKey('ext2'))
$rows = New-Rows; foreach ($k in 'os2', 'os3', 'obby1', 'obby2') { $rows.Remove($k) }
$res = Remove-UntrackedRows $rows { param($t) $t.attributed_project }
Check "nothing untracked -> nothing removed" ($res.Rows -eq 0 -and $res.Projects.Count -eq 0 -and $rows.Count -eq 3)

# --- Get-ArtExternalSearchPeople: whose tasks outside the portfolio are searched -----------------------
# Real October 2026: Stas Batov / Ilnaz Khadiev = Motion Design artists, not in Art Team, own Motion tasks
# with time (their vacations were missed); Drahanov = 3 h on Smyslovskyi's task only; Ivan Symkanych =
# GameDev, own [DEV] playable task. User gids below are placeholders - the rule maps names, not gid format.
$pt = @{
    't1' = @{ assignee = 'Stas Batov';            by_logger = @{ 'Stas Batov' = 720 } }
    't2' = @{ assignee = 'Ilnaz Khadiev';         by_logger = @{ 'Ilnaz Khadiev' = 1440 } }
    't3' = @{ assignee = 'Oleksandr Smyslovskyi'; by_logger = @{ 'Denys Drahanov' = 180 } }
    't4' = @{ assignee = 'Ivan Symkanych';        by_logger = @{ 'Ivan Symkanych' = 1200 } }
    't5' = @{ assignee = 'Anton Tuz';             by_logger = @{ 'Anton Tuz' = 240 } }
    't6' = @{ assignee = 'Unassigned';            by_logger = @{ '(unknown)' = 60 } }
}
$lg  = @{ 'Stas Batov' = 'g-stas'; 'Ilnaz Khadiev' = 'g-ilnaz'; 'Denys Drahanov' = 'g-drahanov'; 'Ivan Symkanych' = 'g-ivan' }
$at  = @{ 'g-katerina' = 'Katerina Grimailo'; 'g-roman' = 'Roman Merezhko' }
$exS = @('Roman Merezhko', 'Ivan Symkanych')
$sp  = Get-ArtExternalSearchPeople $pt $lg $at $exS
# must SEARCH
Check "(mechanics) loggers on their own tasks are searched unless excluded (Batov, Khadiev here; excluded since 01.12)" ($sp['g-stas'] -eq 'Stas Batov' -and $sp['g-ilnaz'] -eq 'Ilnaz Khadiev')
Check "Art Team member is searched even with no portfolio hours (Katerina)" ($sp['g-katerina'] -eq 'Katerina Grimailo')
# must NOT search
Check "logger with hours only on someone else's task is not searched (Drahanov pattern)" (-not $sp.ContainsKey('g-drahanov'))
Check "excluded people are not searched, Art Team or not (Roman Merezhko, developer Ivan Symkanych)" (-not $sp.ContainsKey('g-roman') -and -not $sp.ContainsKey('g-ivan'))
Check "logger without a known user gid is skipped, no crash (Anton Tuz here, '(unknown)')" (@($sp.Values | Where-Object { 'Anton Tuz', '(unknown)' -contains $_ }).Count -eq 0 -and $sp.Count -eq 3)

# --- Motion Design team = artists (05.11.2026 - 01.12.2026) ----------------------------------------------
# Since 01.12.2026 the whole team is excluded (block "Motion Design: excluded" below); these checks keep the
# artist mechanics ($ArtistTeamNames) honest only for the case the team is ever brought back.
# Real October 2026: Dmytro Miroshnichenko (Motion Design team, not Art Team) logged 24 h only on Polina
# Dimitrova's task (1218925407566200). Zoriana Omelchuk is in the Motion Design team but logs no art time.
$md   = @('Dmytro Miroshnichenko', 'Zoriana Omelchuk', 'Stas Batov')
$pt2  = @{ 'w1' = @{ assignee = 'Polina Dimitrova'; by_logger = @{ 'Dmytro Miroshnichenko' = 1440 } }
           'w2' = @{ assignee = 'Oleksandr Smyslovskyi'; by_logger = @{ 'Denys Drahanov' = 180 } } }
$lg2  = @{ 'Dmytro Miroshnichenko' = 'g-dmytro'; 'Zoriana Omelchuk' = 'g-zoriana'; 'Denys Drahanov' = 'g-drahanov' }
$sp2  = Get-ArtExternalSearchPeople $pt2 $lg2 @{} @('Roman Merezhko') $md
# must SEARCH / must NOT flag
Check "Motion Design member logging on a colleague's task is searched (Miroshnichenko)" ($sp2['g-dmytro'] -eq 'Dmytro Miroshnichenko')
Check "Motion Design member is not a WARNING candidate (Miroshnichenko)" (@(Find-ArtOutsideLoggers @($pt2['w1']) @($art + $md) $exNoDrahanov).Count -eq 0)
# must NOT search / must still flag
Check "Motion Design member with no portfolio time is not searched (Zoriana Omelchuk)" (-not $sp2.ContainsKey('g-zoriana'))
Check "outside both teams, only others' tasks -> still not searched and still flagged (Drahanov)" (-not $sp2.ContainsKey('g-drahanov') -and (@(Find-ArtOutsideLoggers @($pt2['w2']) @($art + $md) $exNoDrahanov) | ForEach-Object { $_.Name }) -eq 'Denys Drahanov')

# --- developer teams: every one excluded by team, never by name --------------------------------
# Real November 2026 (time_data_2026-11.json): Serhii Razumenko, front-end developer (team Fullstack
# Developers, in no artist team), logged 4 h on his own [WP] task in CAS.socialmedia; the logger rule then
# searched him outside the portfolio and pulled 141 h of platform / website tasks (decision 01.12.2026:
# "фронт энд девелопер, исключи его из отчета").
$razWp  = '{"assignee":"Serhii Razumenko","external":false,"by_logger":{"Serhii Razumenko":240}}' | ConvertFrom-Json   # 1220514790926050
$razExt = '{"assignee":"Serhii Razumenko","external":true,"by_logger":{"Serhii Razumenko":1320}}' | ConvertFrom-Json   # 1218162024289531
$teamsFake = [ordered]@{ 'GameDev - ALL Team' = 'g-gamedev'; 'Fullstack Developers' = 'g-fullstack' }
$readFake  = { param($g) @{ 'g-gamedev' = @('Ivan Symkanych', 'Yurii Polukhin'); 'g-fullstack' = @('Serhii Razumenko', 'Slava Ivakin') }[$g] }
$devs = @(Get-ArtExcludedTeamMembers $teamsFake $readFake)
$exDev = (Resolve-ArtExcludedAssignees $ART_BASE_EXCLUDED $devs @('Katerina Grimailo')).Excluded
# must EXCLUDE
Check "both developer teams are read (GameDev + Fullstack Developers)" ((($devs -contains 'Ivan Symkanych') -and ($devs -contains 'Serhii Razumenko')))
Check "Fullstack Developers member's own portfolio hours count for nobody (Razumenko, [WP] task 4 h)" ((Get-ArtPersonHours $razWp $exDev).Count -eq 0)
Check "... and his hours outside the portfolio too (Razumenko, onboarding tour 22 h)" ((Get-ArtPersonHours $razExt $exDev).Count -eq 0)
# the search reads in-memory tasks (hashtables), as the run builds them - the same record in that shape
$razWpMem = @{ assignee = 'Serhii Razumenko'; by_logger = @{ 'Serhii Razumenko' = 240 } }
Check "... and he is not searched outside the portfolio" (-not (Get-ArtExternalSearchPeople @{ 'w' = $razWpMem } @{ 'Serhii Razumenko' = 'g-raz' } @{} $exDev).ContainsKey('g-raz'))
Check "(control) without the developer rule he WAS searched - the 141 h path" ((Get-ArtExternalSearchPeople @{ 'w' = $razWpMem } @{ 'Serhii Razumenko' = 'g-raz' } @{} $ART_BASE_EXCLUDED).ContainsKey('g-raz'))
Check "an empty developer team throws, whichever it is (Fullstack Developers read 0)" (Throws { Get-ArtExcludedTeamMembers $teamsFake { param($g) if ($g -eq 'g-fullstack') { @() } else { @('Ivan Symkanych') } } })
Check "the rule lists Fullstack Developers (gid 1213453988640629)" ($DEVELOPER_TEAMS['Fullstack Developers'] -eq '1213453988640629')
$wired = @(Select-String -Path "$PSScriptRoot\run_art_report.ps1" -Pattern 'Resolve-ArtExcludedAssignees .*Get-ArtExcludedTeamMembers \$EXCLUDED_TEAMS')
Check "run_art_report.ps1 excludes every team in `$EXCLUDED_TEAMS, not one hardcoded team" ($wired.Count -eq 1)
Check "every developer team is an excluded team" (-not (@($DEVELOPER_TEAMS.Keys) | Where-Object { $EXCLUDED_TEAMS[$_] -ne $DEVELOPER_TEAMS[$_] }))
# must PASS (stay in)
Check "an artist's hours are untouched by the developer teams (Katerina 8 h)" ((Get-ArtPersonHours @{ assignee = 'Maryna Riabokon'; by_logger = @{ 'Katerina Grimailo' = 480 } } $exDev)['Katerina Grimailo'] -eq 8)
Check "a developer who is also in Art Team stays in (conflict, not dropped)" ((Resolve-ArtExcludedAssignees $ART_BASE_EXCLUDED @('Serhii Razumenko') @('Serhii Razumenko')).Excluded -notcontains 'Serhii Razumenko')

# --- Motion Design: excluded, team and named people (decision 01.12.2026) ---------------------------------
# "Исключи всех сотрудников Motion Design из отчета ... и больше не включай их в отчет без моего прямого
# указания". Real October 2026 portfolio hours of the 14 people named in it (time_data_2026-10.json, logger
# names exactly as Asana writes them - "Vitalii  Timokhin" has TWO spaces; Serhii Horbunov has left the team).
# These checks are the guard: re-including anyone of them needs the direct word of whoever runs the skill, then edit this block.
$NAMED_MD_LIST = @('Denys Chornei','Dmytro Zasulskyi','Stas Batov','Polina Dimitrova','Ilnaz Khadiev','Serhii Horbunov','Vitalii Trenbach',
                   'Dmytro Miroshnichenko','Anton Tuz','Vitalii Timokhin','Arthur Dziamko','Anton Matsenko','Illia Natalukha','Oksana Tsvyntarna')
$octMd = [ordered]@{ 'Anton Matsenko' = 176; 'Anton Tuz' = 176; 'Arthur Dziamko' = 176; 'Denys Chornei' = 176; 'Dmytro Miroshnichenko' = 24
                     'Dmytro Zasulskyi' = 160; 'Illia Natalukha' = 172; 'Ilnaz Khadiev' = 176; 'Oksana Tsvyntarna' = 160; 'Polina Dimitrova' = 168
                     'Serhii Horbunov' = 176; 'Stas Batov' = 136; 'Vitalii  Timokhin' = 176; 'Vitalii Trenbach' = 120 }
# Motion Design roster as Asana returned it on 01.12.2026 (21; Horbunov no longer in it)
$mdRoster = @('Alona Spys','Anna Kolomina','Anton Matsenko','Anton Tuz','Arthur Dziamko','Denys Chornei','Dmytro Miroshnichenko','Dmytro Zasulskyi',
              'Hanna Novatska','Illia Natalukha','Ilnaz Khadiev','Ivan Sliusar','Natalia Scherbak','Oksana Tsvyntarna','Oleksandr Smyslovskyi',
              'Oleksii Blyzniuk','Polina Dimitrova','Stas Batov','Vitalii  Timokhin','Vitalii Trenbach','Zoriana Omelchuk')
$teamsMd = [ordered]@{ 'GameDev - ALL Team' = 'g-gamedev'; 'Fullstack Developers' = 'g-fullstack'; 'Motion Design' = 'g-md' }
function Get-MdExcluded([string[]]$Roster) {
    $read = { param($g) @{ 'g-gamedev' = @('Ivan Symkanych'); 'g-fullstack' = @('Serhii Razumenko'); 'g-md' = $Roster }[$g] }.GetNewClosure()
    (Resolve-ArtExcludedAssignees $ART_BASE_EXCLUDED @(Get-ArtExcludedTeamMembers $teamsMd $read) @('Katerina Grimailo', 'Gennady Podolny')).Excluded
}
$exMd = Get-MdExcluded $mdRoster
$kept = @($octMd.Keys | Where-Object { (Get-ArtPersonHours @{ assignee = $_; by_logger = @{ $_ = $octMd[$_] * 60 } } $exMd).Count -gt 0 })
# must EXCLUDE
Check "the rule lists team Motion Design (gid 1213529841611676) as excluded" ($EXCLUDED_TEAMS['Motion Design'] -eq '1213529841611676')
Check "October 2026: none of the 14 named people's 2172 h counts$(if ($kept) { ' - counted: ' + ($kept -join ', ') })" ($kept.Count -eq 0)
$exLeft = Get-MdExcluded @('Zoriana Omelchuk')   # they all left the team: the named list must still hold
$keptLeft = @($octMd.Keys | Where-Object { (Get-ArtPersonHours @{ assignee = $_; by_logger = @{ $_ = $octMd[$_] * 60 } } $exLeft).Count -gt 0 })
Check "... even if they leave the team in Asana (excluded by name too)$(if ($keptLeft) { ' - counted: ' + ($keptLeft -join ', ') })" ($keptLeft.Count -eq 0)
$norm = { param($s) ($s -replace '\s+', ' ').Trim() }
$baseN = @($ART_BASE_EXCLUDED | ForEach-Object { & $norm $_ })
$missing = @($NAMED_MD_LIST | Where-Object { $baseN -notcontains (& $norm $_) })
Check "all 14 named on 01.12.2026 are in `$ART_BASE_EXCLUDED - re-include only on the runner's direct word$(if ($missing) { ' - missing: ' + ($missing -join ', ') })" ($missing.Count -eq 0)
Check "a new Motion Design member (not named) is excluded by the team (Zoriana Omelchuk)" ($exMd -contains 'Zoriana Omelchuk')
Check "Motion Design people are not searched outside the portfolio (Miroshnichenko, his 88 h of leave)" (-not (Get-ArtExternalSearchPeople @{ 'w' = @{ assignee = 'Polina Dimitrova'; by_logger = @{ 'Dmytro Miroshnichenko' = 1440 } } } @{ 'Dmytro Miroshnichenko' = 'g-dm' } @{} $exMd $mdRoster).ContainsKey('g-dm'))
# must PASS
Check "Art Team artists are untouched (Katerina 8 h, Gennady Podolny 16 h)" (((Get-ArtPersonHours @{ assignee = 'x'; by_logger = @{ 'Katerina Grimailo' = 480; 'Gennady Podolny' = 960 } } $exMd).Count) -eq 2)
# A team read is judged on what Asana returned, BEFORE the excluded people are filtered out. Run 01.12.2026
# 18:14 checked the filtered list: Motion Design (21 real members, all excluded now) came out as 0 and the run
# threw "Motion Design team returned 0 members" after 32 min, writing nothing.
Check "all 21 real Motion Design members excluded -> empty list, no throw" ((Throws { Select-ArtTeamNamesNotExcluded $mdRoster $exMd 'Motion Design' }) -eq $false -and @(Select-ArtTeamNamesNotExcluded $mdRoster $exMd 'Motion Design').Count -eq 0)
Check "a team read that returned nobody still throws (failed read)" (Throws { Select-ArtTeamNamesNotExcluded @() $exMd 'Motion Design' })
Check "not excluded members are kept (Zoriana Omelchuk with only the base list)" (@(Select-ArtTeamNamesNotExcluded @('Zoriana Omelchuk', 'Anton Tuz') $ART_BASE_EXCLUDED 'Motion Design') -join ',' -eq 'Zoriana Omelchuk')
$mdRead = @(Select-String -Path "$PSScriptRoot\run_art_report.ps1" -Pattern 'MOTION_TEAM_GID/users')
Check "run_art_report.ps1 judges the Motion Design read before filtering (Select-ArtTeamNamesNotExcluded)" ($mdRead.Count -eq 1 -and $mdRead[0].Line -notmatch 'EXCLUDED_ASSIGNEES' -and @(Select-String -Path "$PSScriptRoot\run_art_report.ps1" -Pattern 'Select-ArtTeamNamesNotExcluded \$motionRaw \$EXCLUDED_ASSIGNEES').Count -eq 1)
Check "an unnamed Motion Design member also in Art Team stays in as a conflict"((Resolve-ArtExcludedAssignees $ART_BASE_EXCLUDED @('Zoriana Omelchuk') @('Zoriana Omelchuk')).Excluded -notcontains 'Zoriana Omelchuk')

# --- Get-ArtDirectionCards: the top plates show only directions with hours (decision 01.12.2026) -------
# November 2026, run 01.12 15:32: hours per direction exactly as the run aggregates them ($byDirection -
# only directions that have hours). TechART, HR Request, Motion Design had none, yet the grid walked the
# fixed $deptOrder and drew "0% / 0 h" plates for them: 18 plates under a header saying 15 directions.
$order = @('3D Art','2D Art / UI','Animations','VFX','TechART','CAS.product','CAS.ads','CAS.socialmedia','CAS.the_rest',
           'ASO Screenshots','ASO Icons','ASO CPP','ASO In App Events','Banner ADS','Feature Graphics',
           'Not Enough Loaded','HR Request','Motion Design')
$nov = @{ 'Not Enough Loaded' = 1785.5; '2D Art / UI' = 539; 'ASO In App Events' = 394; 'Banner ADS' = 306; 'ASO Screenshots' = 219
          'CAS.ads' = 167.5; 'CAS.socialmedia' = 132.5; 'CAS.the_rest' = 127; 'ASO Icons' = 112; 'Feature Graphics' = 98
          '3D Art' = 89; 'CAS.product' = 56; 'VFX' = 48; 'Animations' = 40; 'ASO CPP' = 27 }
$cards = @(Get-ArtDirectionCards $nov $order)
$names = @($cards | ForEach-Object { $_.Name })
# must BLOCK
Check "no plate for a direction with 0 h in November (HR Request, Motion Design, TechART)" (-not ($names | Where-Object { 'HR Request', 'Motion Design', 'TechART' -contains $_ }))
Check "a direction present with 0 h gets no plate either (HR Request = 0)" (-not (@(Get-ArtDirectionCards @{ 'HR Request' = 0.0; 'VFX' = 48 } $order) | Where-Object { $_.Name -eq 'HR Request' }))
# must PASS
Check "November: 15 plates = the header's 15 directions, in the fixed order" ($cards.Count -eq 15 -and $names[0] -eq '3D Art' -and $names[-1] -eq 'Not Enough Loaded')
Check "the smallest real direction keeps its plate (ASO CPP 27 h, 0.7%)" (@($cards | Where-Object { $_.Name -eq 'ASO CPP' -and $_.Hours -eq 27 }).Count -eq 1)
Check "the same plate shows when it has hours (Motion Design, October 2026: 2223 h)" (@(Get-ArtDirectionCards @{ 'Motion Design' = 2223; 'VFX' = 60 } $order | Where-Object { $_.Name -eq 'Motion Design' }).Count -eq 1)
Check "a direction with hours missing from the order is still shown, last, and marked" ((@(Get-ArtDirectionCards @{ 'New Dir' = 5; 'VFX' = 48 } $order) | ForEach-Object { "$($_.Name):$($_.Listed)" }) -join ',' -eq 'VFX:True,New Dir:False')
$grid = @(Select-String -Path "$PSScriptRoot\run_art_report.ps1" -Pattern 'foreach \(\$dir in \$deptOrder\)|\$dirCards\s*=\s*@\(Get-ArtDirectionCards \$byDirection \$deptOrder\)|\$totalD\s*=\s*\$dirCards\.Count')
Check "run_art_report.ps1 draws plates and the header count from Get-ArtDirectionCards, not from `$deptOrder" ($grid.Count -eq 2 -and -not ($grid | Where-Object { $_.Line -match 'foreach \(\$dir in \$deptOrder\)' }))

# --- Select-ArtProjectsWithHours: "CAS vs игровые проекты" rows only for projects with hours (decision 01.12.2026)
# November 2026, run 01.12 16:56: every portfolio project as the section counted it (tasks with tracking,
# minutes). The tables walked all 18 portfolio projects and printed "0 / 0% / 0" for three of them.
$casLab = [ordered]@{ 'c-rest' = 'CAS.the_rest'; 'c-ads' = 'CAS.ads'; 'c-smm' = 'CAS.socialmedia'; 'c-prod' = 'CAS.product' }
$bkLab  = [ordered]@{ 'b-pp' = 'Product page header & Search results'; 'b-ban' = 'Banner ADS'; 'b-2d' = '2D Art | UX/UI Design: Backlog'
                      'b-3d' = '3D Art: Backlog'; 'b-anim' = 'Animations: Backlog'; 'b-vfx' = 'VFX: Backlog'; 'b-nel' = 'ART: Not Enought Loaded'
                      'b-tech' = 'TechART'; 'b-hr' = 'HR Request'; 'b-icon' = 'ASO Icons'; 'b-scr' = 'ASO Screenshots'; 'b-cpp' = 'ASO Custom Product Pages (CPP)'
                      'b-iae' = 'ASO In App Events (Promo)'; 'b-fg' = 'Feature Graphics - ASO Banner' }
$st = @{}
foreach ($r in @(('c-rest',12,127),('c-ads',21,167.5),('c-smm',12,132.5),('c-prod',6,56),('b-pp',0,0),('b-ban',44,306),('b-2d',55,539),
                 ('b-3d',9,89),('b-anim',1,40),('b-vfx',1,48),('b-nel',16,1785.5),('b-tech',0,0),('b-hr',0,0),('b-icon',11,112),
                 ('b-scr',22,219),('b-cpp',5,27),('b-iae',19,394),('b-fg',10,98))) { $st[$r[0]] = @{ total = $r[1]; hoursMin = $r[2] * 60 } }
$bkRows  = @(Select-ArtProjectsWithHours $bkLab $st)
$casRows = @(Select-ArtProjectsWithHours $casLab $st)
# must BLOCK
Check "no row for a project with 0 h in November (Product page header & Search results, TechART, HR Request)" (-not ($bkRows | Where-Object { 'b-pp', 'b-tech', 'b-hr' -contains $_ }))
# must PASS
Check "November: 11 of 14 game-project rows and all 4 CAS rows stay, in portfolio order" ($bkRows.Count -eq 11 -and $casRows.Count -eq 4 -and $bkRows[0] -eq 'b-ban' -and $casRows[0] -eq 'c-rest')
Check "the smallest real rows stay (Animations 1 task / 40 h, ASO CPP 27 h)" ($bkRows -contains 'b-anim' -and $bkRows -contains 'b-cpp')
$secText = (Get-Content "$PSScriptRoot\run_art_report.ps1" -Raw -Encoding UTF8) -split 'CAS vs GAME-PROJECT \(ART backlog\) SECTION', 2
Check "run_art_report.ps1: the CAS vs game section draws rows from Select-ArtProjectsWithHours, never from all portfolio projects" ($secText.Count -eq 2 -and $secText[1] -notmatch 'foreach \(\$gid in \$(CAS|BACKLOG)_LABELS\.Keys\)' -and ([regex]::Matches($secText[1], 'Select-ArtProjectsWithHours \$(CAS|BACKLOG)_LABELS \$rawProjStats')).Count -eq 2)

# --- live: the real teams ---------------------------------------------------
if (-not $OfflineOnly) {
    $h = @{ Authorization = "Bearer " + (Get-Content "$PSScriptRoot\asana_pat.txt" -Raw).Trim() }
    $dev = @(Get-ArtExcludedTeamMembers $EXCLUDED_TEAMS { param($g) Get-AsanaTeamMemberNames $g $h })
    $r = Resolve-ArtExcludedAssignees $ART_BASE_EXCLUDED $dev (Get-AsanaTeamMemberNames $ART_TEAM_GID $h)
    Check "live: excluded teams read ($($EXCLUDED_TEAMS.Keys -join ', ')), $($dev.Count) members, $($r.Members.Count) excluded" ($r.Members.Count -gt 0)
    Check "live: Serhii Razumenko is excluded" ($r.Excluded -contains 'Serhii Razumenko')
    $liveN = @($r.Excluded | ForEach-Object { & $norm $_ })
    $liveMissing = @($NAMED_MD_LIST | Where-Object { $liveN -notcontains (& $norm $_) })
    Check "live: all 14 Motion Design people named on 01.12.2026 are excluded$(if ($liveMissing) { ' - missing: ' + ($liveMissing -join ', ') })" ($liveMissing.Count -eq 0)
    if ($r.Conflicts.Count) { Write-Host "      in both teams (kept in report): $($r.Conflicts -join ', ')" }
}
if ($fail) { Write-Host "`n$fail check(s) FAILED"; exit 1 } else { Write-Host "`nAll checks passed"; exit 0 }
