# Resolves mods.txt against Modrinth (MC 1.21.1, NeoForge) incl. required dependencies -> tools/lock.json
# Each dependency "wave" is fetched in parallel (8 requests at a time).
$ErrorActionPreference = 'Stop'
$pool = [runspacefactory]::CreateRunspacePool(1, 8); $pool.Open()
$worker = {
    param($id)
    $ProgressPreference = 'SilentlyContinue'
    [Net.ServicePointManager]::DefaultConnectionLimit = 16
    $flt = 'loaders=%5B%22neoforge%22%5D&game_versions=%5B%221.21.1%22%5D'
    for ($try = 1; $try -le 3; $try++) {
        try {
            $p = Invoke-RestMethod "https://api.modrinth.com/v2/project/$id" -TimeoutSec 20
            $v = Invoke-RestMethod "https://api.modrinth.com/v2/project/$id/version?$flt" -TimeoutSec 20
            return [pscustomobject]@{ req = $id; p = $p; v = @($v | ForEach-Object { $_ }); err = $null }
        } catch { $e = "$_"; Start-Sleep -Seconds $try }
    }
    [pscustomobject]@{ req = $id; p = $null; v = @(); err = $e }
}
$onServer = @('loot-journal')   # marked client-only on Modrinth, but players cannot join a server without it
$foreign = @('voxy'); $skip = @('P7dR8mSH')   # P7dR8mSH = Fabric API, the pack has Forgified Fabric API instead
$by = @{}; $pin = @{}; $seen = @{}; $got = @{}; $lock = @(); $incompat = @(); $problems = @()
$wave = @(Get-Content "$PSScriptRoot\mods.txt" | ForEach-Object { ($_ -replace '#.*', '').Trim() } | Where-Object { $_ })
$wave = @($wave | ForEach-Object { $a = $_ -split '@'; if ($a[1]) { $pin[$a[0]] = $a[1] }; $a[0] })
$wave | ForEach-Object { $by[$_] = 'mods.txt' }
while ($wave.Count) {
    $jobs = foreach ($id in $wave) {
        $seen[$id] = 1
        $ps = [powershell]::Create().AddScript($worker).AddArgument($id); $ps.RunspacePool = $pool
        @{ ps = $ps; h = $ps.BeginInvoke() }
    }
    $next = @()
    foreach ($j in $jobs) {
        $r = $j.ps.EndInvoke($j.h)[0]; $j.ps.Dispose()
        if ($r.err) { $problems += "FAILED: $($r.req) (by $($by[$r.req])): $($r.err)"; continue }
        $p = $r.p
        if ($got.ContainsKey($p.id)) { continue }
        $got[$p.id] = $p.slug
        # a pinned version may be built for another MC version (Voxy 1.21.11, loaded on 1.21.1 by Roxy)
        if ($pin[$r.req] -and @($r.v | ForEach-Object { $_.id }) -notcontains $pin[$r.req] -and $r.req -in $foreign) { $r.v = @(Invoke-RestMethod "https://api.modrinth.com/v2/version/$($pin[$r.req])" -TimeoutSec 20) }
        if (-not $r.v.Count) { $problems += "NO 1.21.1 NEOFORGE VERSION: $($p.slug) (by $($by[$r.req]))"; continue }
        $sorted = @($r.v | Sort-Object { [datetime]$_.date_published } -Descending)
        $v = $null
        if ($pin[$r.req]) { $v = $sorted | Where-Object { $_.id -eq $pin[$r.req] } | Select-Object -First 1 }
        if (-not $v) { $v = $sorted | Where-Object { $_.version_type -eq 'release' } | Select-Object -First 1 }
        if (-not $v) { $v = $sorted[0] }
        # some authors mark the sources jar as primary (Forgematica 0.4.3) - never ship those
        $jars = @($v.files | Where-Object { $_.filename -like '*.jar' -and $_.filename -notmatch '-(sources|javadoc|dev|slim)\.jar$' })
        $f = $jars | Where-Object { $_.primary } | Select-Object -First 1
        if (-not $f) { $f = $jars[0] }
        if (-not $f) { $problems += "NO USABLE JAR: $($p.slug)"; continue }
        $lock += [pscustomobject]@{
            slug = $p.slug; id = $p.id; title = $p.title; version = $v.version_number; type = $v.version_type
            date = ([datetime]$v.date_published).ToString('yyyy-MM-dd'); by = $by[$r.req]
            client = $p.client_side; server = $(if ($p.slug -in $onServer) { 'required' } else { $p.server_side })
            filename = $f.filename; url = $f.url; size = $f.size; sha1 = $f.hashes.sha1; sha512 = $f.hashes.sha512
        }
        foreach ($d in $v.dependencies) {
            if (-not $d.project_id) { continue }
            if ($d.dependency_type -eq 'incompatible') { $incompat += [pscustomobject]@{ a = $p.slug; b = $d.project_id } }
            if ($d.dependency_type -eq 'required' -and $d.project_id -notin $skip) {
                if ($d.version_id -and -not $pin[$d.project_id]) { $pin[$d.project_id] = $d.version_id }
                if (-not $by[$d.project_id]) { $by[$d.project_id] = $p.slug }
                $next += $d.project_id
            }
        }
    }
    $wave = @($next | Select-Object -Unique | Where-Object { -not $seen[$_] -and -not $got.ContainsKey($_) })
}
$pool.Close()
$inPack = @{}; $lock | ForEach-Object { $inPack[$_.id] = $_.slug }
foreach ($i in $incompat) { if ($inPack[$i.b]) { $problems += "INCOMPATIBLE: $($i.a) <-> $($inPack[$i.b])" } }
[IO.File]::WriteAllText("$PSScriptRoot\lock.json", (ConvertTo-Json @($lock | Sort-Object slug) -Depth 5))
"TOTAL $($lock.Count) mods, $([math]::Round(($lock | Measure-Object size -Sum).Sum / 1MB)) MB"
"PROBLEMS: $($problems.Count)"; $problems