# Builds dist/MNCHROME-CREATE-<version>.mrpack from tools/lock.json + spawner-treasure/ + goals/ + tweaks/ + treasure/
param([string]$Version = '1.0.0', [string]$NeoForge = '21.1.269')
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
$root = Split-Path $PSScriptRoot
$dist = "$root\dist"; New-Item -ItemType Directory -Force $dist | Out-Null
$utf8 = New-Object Text.UTF8Encoding($false)

function Add-ZipBytes($zip, $name, [byte[]]$bytes) {
    $e = $zip.CreateEntry($name); $e.LastWriteTime = [DateTimeOffset]'2026-01-01T00:00:00Z'; $s = $e.Open(); $s.Write($bytes, 0, $bytes.Length); $s.Dispose()
}

# Create loot for Mine Treasure barrels: one table and one global loot modifier per biome group and tier.
# treasure/create-loot.json entries look like "item count[-count] [xweight]"
function Add-TreasureLoot($zip) {
    $rolls = @{ common = 1; rare = 2; epic = 2; legendary = 3 }; $ids = @()
    foreach ($g in (ConvertFrom-Json ([IO.File]::ReadAllText("$root\treasure\create-loot.json"))).PSObject.Properties) {
        foreach ($tier in 'common', 'rare', 'epic', 'legendary') {
            $entries = @(foreach ($line in $g.Value.$tier) {
                if ($line -notmatch '^(\S+) (\d+)(?:-(\d+))?(?: x(\d+))?$') { throw "Bad loot line: $line" }
                $min = [int]$matches[2]; $max = $(if ($matches[3]) { [int]$matches[3] } else { $min }); $w = $(if ($matches[4]) { [int]$matches[4] } else { 1 })
                [ordered]@{ type = 'minecraft:item'; name = $matches[1]; weight = $w; functions = @([ordered]@{ function = 'minecraft:set_count'; count = [ordered]@{ type = 'minecraft:uniform'; min = $min; max = $max } }) }
            })
            $name = "$($g.Name)_$tier"; $ids += "mnchrome_tweaks:treasure/$name"
            $table = [ordered]@{ type = 'minecraft:chest'; pools = @([ordered]@{ rolls = $rolls[$tier]; entries = $entries }) }
            $mod = [ordered]@{ type = 'neoforge:add_table'; conditions = @([ordered]@{ condition = 'neoforge:loot_table_id'; loot_table_id = "mt:chests/$($g.Value.table)_${tier}_treasure" }); table = "mnchrome_tweaks:treasure/$name" }
            Add-ZipBytes $zip "data/mnchrome_tweaks/loot_table/treasure/$name.json" ($utf8.GetBytes((ConvertTo-Json $table -Depth 20)))
            Add-ZipBytes $zip "data/mnchrome_tweaks/loot_modifiers/treasure/$name.json" ($utf8.GetBytes((ConvertTo-Json $mod -Depth 20)))
        }
    }
    Add-ZipBytes $zip 'data/neoforge/loot_modifiers/global_loot_modifiers.json' ($utf8.GetBytes((ConvertTo-Json ([ordered]@{ replace = $false; entries = $ids }) -Depth 5)))
}

# 1) data-only mods copied as they are (zip entries need forward slashes)
$local = @()
foreach ($m in @(@('spawner-treasure', 'mnchrome-spawners-1.0.0.jar'), @('tweaks', 'mnchrome-tweaks-1.5.3.jar'))) {
    $src = "$root\$($m[0])"; $jar = "$dist\$($m[1])"; $local += $jar
    $fs = [IO.File]::Create($jar); $zip = New-Object IO.Compression.ZipArchive($fs, 'Create')
    Get-ChildItem $src -Recurse -File | ForEach-Object {
        Add-ZipBytes $zip ($_.FullName.Substring($src.Length + 1).Replace('\', '/')) ([IO.File]::ReadAllBytes($_.FullName))
    }
    if ($m[0] -eq 'tweaks') { Add-TreasureLoot $zip }
    $zip.Dispose(); $fs.Dispose()
}
# 1b) data-only mod: goal tree generated from goals/goals.json
$gjar = "$dist\mnchrome-goals-1.0.0.jar"; $local += $gjar
$fs = [IO.File]::Create($gjar); $zip = New-Object IO.Compression.ZipArchive($fs, 'Create')
Add-ZipBytes $zip 'pack.mcmeta' ([IO.File]::ReadAllBytes("$root\goals\pack.mcmeta"))
Add-ZipBytes $zip 'META-INF/neoforge.mods.toml' ([IO.File]::ReadAllBytes("$root\goals\META-INF\neoforge.mods.toml"))
foreach ($g in (ConvertFrom-Json ([IO.File]::ReadAllText("$root\goals\goals.json")))) {
    $crit = [ordered]@{}
    if ($g.criteria) { $crit = $g.criteria }
    foreach ($i in $g.items) { $crit[($i -replace '.*:')] = @{ trigger = 'minecraft:inventory_changed'; conditions = @{ items = @(@{ items = $i }) } } }
    foreach ($e in $g.look) { $crit[($e -replace '.*:')] = @{ trigger = 'minecraft:using_item'; conditions = @{ item = @{ items = 'minecraft:spyglass' }; player = @{ type_specific = @{ type = 'minecraft:player'; looking_at = @{ type = $e } } } } } }
    # Super Bosses stores the boss class in the mob's persistent data
    if ($g.boss) { $crit['kill'] = @{ trigger = 'minecraft:player_killed_entity'; conditions = @{ entity = @{ nbt = '{NeoForgeData:{"superbosses.boss_class_tracker_id":["' + $g.boss + '"]}}' } } } }
    $disp = [ordered]@{ icon = @{ id = $g.icon }; title = $g.title; description = $g.desc; frame = $(if ($g.frame) { $g.frame } else { 'task' }) }
    if ($g.background) { $disp.background = $g.background; $disp.show_toast = $false; $disp.announce_to_chat = $false }
    $adv = [ordered]@{ display = $disp; criteria = $crit }
    if ($g.parent) { $adv.parent = "mnchrome_goals:$($g.parent)" }
    if ($g.xp) { $adv.rewards = @{ experience = $g.xp } }
    Add-ZipBytes $zip "data/mnchrome_goals/advancement/$($g.id).json" ($utf8.GetBytes((ConvertTo-Json $adv -Depth 20)))
}
$zip.Dispose(); $fs.Dispose()

# 2) index. Everything goes to the client: singleplayer runs an integrated server, so
#    projects marked "client: unsupported" on Modrinth must still be installed there.
$lock = ConvertFrom-Json ([IO.File]::ReadAllText("$PSScriptRoot\lock.json"))
$files = @($lock | ForEach-Object {
    $srv = if ($_.server -eq 'unsupported') { 'unsupported' } else { 'required' }
    [ordered]@{
        path = "mods/$($_.filename)"
        hashes = [ordered]@{ sha1 = $_.sha1; sha512 = $_.sha512 }
        env = [ordered]@{ client = 'required'; server = $srv }
        downloads = @($_.url)
        fileSize = $_.size
    }
})
# datapacks and resource packs (tools/datapacks.json), downloaded from Modrinth like the mods; side = client keeps a file off servers
$files += @((ConvertFrom-Json ([IO.File]::ReadAllText("$PSScriptRoot\datapacks.json"))) | ForEach-Object {
    [ordered]@{
        path = "$($_.folder)/$($_.filename)"
        hashes = [ordered]@{ sha1 = $_.sha1; sha512 = $_.sha512 }
        env = [ordered]@{ client = 'required'; server = $(if ($_.side -eq 'client') { 'unsupported' } else { 'required' }) }
        downloads = @($_.url)
        fileSize = $_.size
    }
})
$index = [ordered]@{
    formatVersion = 1; game = 'minecraft'; versionId = $Version; name = 'MNCHROME CREATE'
    summary = 'Create + Aeronautics, zoo, building, treasure mining and boss mobs'
    files = $files
    dependencies = [ordered]@{ minecraft = '1.21.1'; neoforge = $NeoForge }
}
$out = "$dist\MNCHROME-CREATE-$Version.mrpack"
$fs = [IO.File]::Create($out); $zip = New-Object IO.Compression.ZipArchive($fs, 'Create')
Add-ZipBytes $zip 'modrinth.index.json' ($utf8.GetBytes((ConvertTo-Json $index -Depth 8)))
foreach ($l in $local) { Add-ZipBytes $zip "overrides/mods/$(Split-Path $l -Leaf)" ([IO.File]::ReadAllBytes($l)) }
Get-ChildItem "$root\config" -File -Recurse | ForEach-Object { Add-ZipBytes $zip "overrides/config/$($_.FullName.Substring("$root\config\".Length).Replace('\', '/'))" ([IO.File]::ReadAllBytes($_.FullName)) }
# defaults/ = first-start game options, placed next to config/
Get-ChildItem "$root\defaults" -File | ForEach-Object { Add-ZipBytes $zip "overrides/$($_.Name)" ([IO.File]::ReadAllBytes($_.FullName)) }
$zip.Dispose(); $fs.Dispose()
"Built $out ($($lock.Count) mods + $($local.Count) local + $($files.Count - $lock.Count) datapack/resource pack/shaders)"
