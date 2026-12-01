# Who the ART report counts, and for which hours - one rule, dot-sourced by run_art_report.ps1 and
# proven by test_art_exclusions.ps1.
#
# Excluded people (their own logged time is dropped everywhere, previous months included):
#  - Roman Merezhko: PM oversight, not art production (Roman, 04.08.2026).
#  - Maryna Riabokon: not ART (Roman, 03.11.2026).
#  - Denys Drahanov: not an artist (Roman, 04.11.2026) - came in with the logger rule below: 3 h logged on
#    an artist's task. Find-ArtOutsideLoggers flags the next such person on every run.
#  - Members of every developer team in $DEVELOPER_TEAMS - developers, not ART. Read live on every run,
#    so a developer added to such a team later is excluded without editing this file:
#      "GameDev - ALL Team" (Roman, 03.11.2026);
#      "Fullstack Developers" (Roman, 01.12.2026). Serhii Razumenko, a front-end developer in no artist
#      team, logged 4 h on his own [WP] tasks in CAS.socialmedia in November 2026; the logger rule then
#      searched him outside the portfolio and pulled 141 h of platform / website tasks into the report.
#      Excluded by his team, not by name: the next developer of that team is out too. On 01.12.2026 the
#      team had 8 members, none of them in Art Team / Motion Design / GameDev, and only Razumenko had
#      hours in the October-November data - the rule changed nothing else.
#  - A person in BOTH GameDev and Art Team stays IN the report and is printed as a conflict:
#    silently dropping an artist's hours is worse than keeping one developer's.
#
# Hours belong to whoever LOGGED them, not to the task's assignee (Roman, 03.11.2026): Maryna was the
# assignee of a CPP request whose 8 h were logged by artist Katerina Grimailo - those 8 h are Katerina's.
$ART_BASE_EXCLUDED = @('Roman Merezhko', 'Maryna Riabokon', 'Denys Drahanov')
$GAMEDEV_TEAM_GID  = "1213487151738856"
$DEVELOPER_TEAMS   = [ordered]@{ 'GameDev - ALL Team' = $GAMEDEV_TEAM_GID; 'Fullstack Developers' = '1213453988640629' }
$ART_TEAM_GID      = "1213453988877387"
# Asana team "Motion Design": its members are artists like Art Team (Roman, 05.11.2026, about Dmytro
# Miroshnichenko). The team also holds non-artists (e.g. Zoriana Omelchuk), so membership alone never
# pulls anyone into the report - only together with own time logged in the portfolio (see below).
$MOTION_TEAM_GID   = "1213529841611676"

function Resolve-ArtExcludedAssignees([string[]]$Base, [string[]]$Developers, [string[]]$ArtTeam) {
    # 0 developers = the team read went wrong (wrong gid / auth / API), not "no developers today".
    if (-not $Developers -or $Developers.Count -eq 0) { throw "GameDev - ALL Team returned 0 members - refusing to build the report with developers included" }
    $conflicts = @($Developers | Where-Object { $ArtTeam -contains $_ } | Sort-Object -Unique)
    $devs      = @($Developers | Where-Object { $ArtTeam -notcontains $_ } | Sort-Object -Unique)
    [pscustomobject]@{ Excluded = @(@($Base) + $devs | Sort-Object -Unique); Developers = $devs; Conflicts = $conflicts }
}

# Members of every developer team, merged. $Teams: team name -> gid ($DEVELOPER_TEAMS); $ReadTeam: gid ->
# member names (Get-AsanaTeamMemberNames in the run, a fake in the test). Each team must answer with
# members: 0 = the read went wrong (wrong gid / auth / API), and a report built without one team would
# silently count its developers - the merged list alone would not show it.
#   blocks: Fullstack Developers read as 0 while GameDev answers;  passes: both teams answer.
function Get-ArtDeveloperNames($Teams, [scriptblock]$ReadTeam) {
    $all = @()
    foreach ($team in @($Teams.Keys)) {
        $members = @(& $ReadTeam $Teams[$team])
        if ($members.Count -eq 0) { throw "$team returned 0 members - refusing to build the report with developers included" }
        $all += $members
    }
    @($all | Sort-Object -Unique)
}

function Get-AsanaTeamMemberNames([string]$TeamGid, [hashtable]$RequestHeaders) {
    # /teams/{gid}/users is not paginated (Asana returns the whole team in one response).
    @((Invoke-RestMethod "https://app.asana.com/api/1.0/teams/$TeamGid/users?opt_fields=name" -Headers $RequestHeaders).data |
      ForEach-Object { [string]$_.name })
}

# The hours one task counts for, per person: @{ name = hours }, excluded people dropped. Every place in
# the report that needs "whose hours" reads this - header, projects, employees, comparison, trend.
# $Task is an in-memory hashtable or a time_data_*.json record. Records written before 03.11.2026 have
# no by_logger (minutes per logger): their hours fall back to the assignee, as that month counted them.
function Get-ArtPersonHours($Task, [string[]]$Excluded) {
    $bl = if ($Task -is [hashtable]) { $Task['by_logger'] } elseif ($Task.PSObject.Properties['by_logger']) { $Task.by_logger } else { $null }
    $res = @{}
    if ($null -ne $bl) {
        $names = if ($bl -is [hashtable]) { @($bl.Keys) } else { @($bl.PSObject.Properties | ForEach-Object { $_.Name }) }
        foreach ($n in $names) {
            $min = if ($bl -is [hashtable]) { [double]$bl[$n] } else { [double]$bl.$n }
            if ($min -gt 0 -and $Excluded -notcontains $n) { $res[$n] = $min / 60 }
        }
    } else {
        $who = [string]$Task.assignee
        $h   = [double]$Task.hours
        if ($h -gt 0 -and $Excluded -notcontains $who) { $res[$who] = $h }
    }
    return $res
}

# Whose tasks OUTSIDE the portfolio are searched (Step 2.5): Art Team + everyone who logged time in the
# portfolio this period on their OWN tasks (Roman, 04.11.2026) + Motion Design team members who logged
# time in the portfolio on ANY task (Roman, 05.11.2026: Dmytro Miroshnichenko, 24 h on Polina Dimitrova's
# task, is a Motion Design artist). Motion Design artists are not in Art Team, so their vacations / days
# off ("CAS.AI - Otpuska, likarniani") were never found - October 2026: 216 h (Ilnaz Khadiev 80, Vitalii
# Trenbach 80, Stas Batov 40, Dmytro Zasulskyi 16). Not searched: excluded people; a Motion Design member
# with no portfolio time (the team has non-artists); anyone else whose portfolio hours are all on other
# people's tasks (Find-ArtOutsideLoggers flags them - Roman decides first); a logger without a known gid.
# $Tasks: gid -> @{ assignee; by_logger = @{ name = minutes } } (in-portfolio tasks with time);
# $LoggerGids: name -> user gid; $ArtTeam: user gid -> name; $ArtistTeamNames: Motion Design member names.
# Returns user gid -> name.
function Get-ArtExternalSearchPeople($Tasks, [hashtable]$LoggerGids, [hashtable]$ArtTeam, [string[]]$Excluded, [string[]]$ArtistTeamNames = @()) {
    $res = @{}
    foreach ($g in $ArtTeam.Keys) { if ($Excluded -notcontains $ArtTeam[$g]) { $res[$g] = $ArtTeam[$g] } }
    $own = @{}
    foreach ($t in $Tasks.Values) {
        $bl = $t.by_logger
        if (-not $bl) { continue }
        foreach ($n in @($bl.Keys)) {
            if ([int]$bl[$n] -gt 0 -and ([string]$t.assignee -eq $n -or $ArtistTeamNames -contains $n)) { $own[$n] = $true }
        }
    }
    foreach ($n in $own.Keys) {
        if ($Excluded -contains $n -or -not $LoggerGids.ContainsKey($n)) { continue }
        $res[[string]$LoggerGids[$n]] = $n
    }
    return $res
}

# The report shows only rows with time logged in the period (Roman, 04.11.2026). 0 h rows are tasks
# picked by their CURRENT status (ART Ready / Ready for Test / In test), whatever month their work was
# in - e.g. OverSpace "Screenshots Task" (ART Ready, 0 h in October). October 2026: 515 such rows; first
# only the 16 projects made of them alone were dropped, then Roman asked to drop every such row. A project
# left with no rows disappears with them. External tasks always have hours (Step 2.5) - untouched.
# $Tasks: gid -> task (hours already without excluded people); $KeyOf: task -> project key as the table
# groups it. Removes in place; returns @{ Rows = removed count; Projects = project keys left with nothing }.
function Remove-UntrackedRows([hashtable]$Tasks, [scriptblock]$KeyOf) {
    $before = @{}; $after = @{}
    foreach ($t in $Tasks.Values) { if (-not $t.external) { $before[(& $KeyOf $t)] = $true } }
    $rows = 0
    foreach ($gid in @($Tasks.Keys)) {
        $t = $Tasks[$gid]
        if (-not $t.external -and [double]$t.hours -le 0) { $Tasks.Remove($gid); $rows++ }
    }
    foreach ($t in $Tasks.Values) { if (-not $t.external) { $after[(& $KeyOf $t)] = $true } }
    [pscustomobject]@{ Rows = $rows; Projects = @($before.Keys | Where-Object { -not $after.ContainsKey($_) } | Sort-Object) }
}

# The top plates ("Разбивка по направлениям ART") = directions with hours in the period, nothing else
# (Roman, 01.12.2026: "не публикуй плашку ... если в проекте 0 часов", e.g. HR Request 0%, Motion Design 0%).
# The grid used to walk the fixed $deptOrder, so every listed direction got a plate, 0 h included -
# November 2026: 18 plates (TechART, HR Request, Motion Design at "0% / 0 h") under a header saying 15
# directions. The header's "Направлений ART" is the count of these plates - one definition for both.
#   blocks: HR Request / Motion Design / TechART with 0 h (absent from $ByDirection or present as 0);
#   passes: any direction with hours, however small (ASO CPP 27 h = 0.7% in November 2026).
# $ByDirection: direction -> hours (the run's $byDirection); $Order: $deptOrder. Returns @{ Name; Hours;
# Listed } in $Order; a direction with hours that $Order lacks still gets a plate, last, Listed = $false -
# the run prints a WARNING for it (its hours would otherwise vanish from the grid but stay in the header).
function Get-ArtDirectionCards([hashtable]$ByDirection, [string[]]$Order) {
    $res = @()
    foreach ($d in $Order) {
        if ($ByDirection.ContainsKey($d) -and [double]$ByDirection[$d] -gt 0) { $res += [pscustomobject]@{ Name = $d; Hours = [double]$ByDirection[$d]; Listed = $true } }
    }
    foreach ($d in @($ByDirection.Keys | Where-Object { $Order -notcontains $_ } | Sort-Object { -[double]$ByDirection[$_] })) {
        if ([double]$ByDirection[$d] -gt 0) { $res += [pscustomobject]@{ Name = [string]$d; Hours = [double]$ByDirection[$d]; Listed = $false } }
    }
    $res
}

# The same rule for the "CAS vs игровые проекты" section: a project gets a row (and a task list) only with
# hours in the period (Roman, 01.12.2026: "убери нулевые строки и в CAS vs игровые"). The tables walked every
# portfolio project - November 2026: "0 / 0% / 0" rows for Product page header & Search results, TechART,
# HR Request. Totals and % are unchanged: a 0 h project adds nothing to them.
#   blocks: a project with hoursMin = 0 (no task with non-excluded time in the period);
#   passes: any project with hours (Animations: Backlog - 1 task / 40 h, ASO CPP - 27 h in November 2026).
# $Labels: gid -> name, ordered ($CAS_LABELS / $BACKLOG_LABELS); $Stats: gid -> @{ hoursMin } ($rawProjStats).
# Returns the gids to show, in $Labels order.
function Select-ArtProjectsWithHours($Labels, [hashtable]$Stats) {
    @(@($Labels.Keys) | Where-Object { $Stats.ContainsKey($_) -and [double]$Stats[$_].hoursMin -gt 0 })
}

# Counted people outside the artist teams whose hours are ALL on other people's tasks (or unassigned ones) -
# how a non-artist (PO, manager) gets into the report under the logger rule. $ArtTeam = names of known
# artists: Art Team + Motion Design team (05.11.2026 - a Motion Design artist logging on a colleague's task,
# Dmytro Miroshnichenko, is not a candidate). Only in-portfolio tracked tasks count, the same set as the
# report's headline. Returns @{ Name; Hours } sorted by name; the run prints a WARNING.
function Find-ArtOutsideLoggers($Tasks, [string[]]$ArtTeam, [string[]]$Excluded) {
    $total = @{}; $own = @{}
    foreach ($t in $Tasks) {
        if ($t.external -or $t.is_status_based) { continue }
        $ph = Get-ArtPersonHours $t $Excluded
        foreach ($n in $ph.Keys) {
            $total[$n] = [double]$total[$n] + $ph[$n]
            if ([string]$t.assignee -eq $n) { $own[$n] = [double]$own[$n] + $ph[$n] }
        }
    }
    @($total.Keys | Where-Object { $ArtTeam -notcontains $_ -and -not $own[$_] } | Sort-Object |
      ForEach-Object { [pscustomobject]@{ Name = $_; Hours = [math]::Round($total[$_], 1) } })
}
