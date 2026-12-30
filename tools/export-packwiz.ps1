# Writes pack/ (packwiz format) from tools/lock.json, config/ and the local jars in dist/.
# packwiz-installer reads pack/pack.toml from GitHub and updates the instance before launch.
param([Parameter(Mandatory)][string]$Version, [string]$NeoForge = '21.1.269')
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$out = "$root\pack"
$utf8 = New-Object Text.UTF8Encoding($false)
if (Test-Path "$out\mods") { Remove-Item "$out\mods" -Recurse -Force -Confirm:$false }
if (Test-Path "$out\config") { Remove-Item "$out\config" -Recurse -Force -Confirm:$false }
New-Item -ItemType Directory -Force "$out\mods", "$out\config" | Out-Null

function Get-Sha256($path) { (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash.ToLower() }
function ConvertTo-TomlString($s) { '"' + ([string]$s).Replace('\', '\\').Replace('"', '\"') + '"' }

$index = New-Object Text.StringBuilder
[void]$index.Append("hash-format = `"sha256`"`n")
function Add-IndexFile($rel, [string[]]$extra) {
    $h = Get-Sha256 "$out\$($rel.Replace('/', '\'))"
    [void]$script:index.Append("`n[[files]]`nfile = `"$rel`"`nhash = `"$h`"`n")
    foreach ($e in $extra) { [void]$script:index.Append("$e`n") }
}

foreach ($m in (ConvertFrom-Json ([IO.File]::ReadAllText("$PSScriptRoot\lock.json")))) {
    $side = if ($m.server -eq 'unsupported') { 'client' } else { 'both' }
    $vid = ($m.url -split '/versions/')[1].Split('/')[0]
    $t = @(
        "name = $(ConvertTo-TomlString $m.title)", "filename = $(ConvertTo-TomlString $m.filename)", "side = `"$side`"", '',
        '[download]', "url = $(ConvertTo-TomlString $m.url)", 'hash-format = "sha512"', "hash = `"$($m.sha512)`"", '',
        '[update]', '[update.modrinth]', "mod-id = `"$($m.id)`"", "version = `"$vid`"", ''
    ) -join "`n"
    [IO.File]::WriteAllText("$out\mods\$($m.slug).pw.toml", $t, $utf8)
    Add-IndexFile "mods/$($m.slug).pw.toml" 'metafile = true'
}
foreach ($m in (ConvertFrom-Json ([IO.File]::ReadAllText("$PSScriptRoot\datapacks.json")))) {
    $vid = ($m.url -split '/versions/')[1].Split('/')[0]
    $t = @(
        "name = $(ConvertTo-TomlString $m.title)", "filename = $(ConvertTo-TomlString $m.filename)", "side = `"$(if ($m.side) { $m.side } else { 'both' })`"", '',
        '[download]', "url = $(ConvertTo-TomlString $m.url)", 'hash-format = "sha512"', "hash = `"$($m.sha512)`"", '',
        '[update]', '[update.modrinth]', "mod-id = `"$($m.id)`"", "version = `"$vid`"", ''
    ) -join "`n"
    New-Item -ItemType Directory -Force "$out\$($m.folder)" | Out-Null
    [IO.File]::WriteAllText("$out\$($m.folder)\$($m.slug).pw.toml", $t, $utf8)
    Add-IndexFile "$($m.folder)/$($m.slug).pw.toml" 'metafile = true'
}
# dist keeps jars of older builds: ship only the newest version of each local mod
Get-ChildItem "$root\dist\mnchrome-*.jar" | Group-Object { $_.BaseName -replace '-[\d.]+$' } | ForEach-Object { $_.Group | Sort-Object { [version]($_.BaseName -replace '^.*-') } | Select-Object -Last 1 } | ForEach-Object { Copy-Item $_.FullName "$out\mods\"; Add-IndexFile "mods/$($_.Name)" }
# preserve = keep the player's own changes once the file exists; files in $forced hold pack balance and are overwritten when they change
$forced = @('create_enchantment_industry-server.toml', 'servercore/config.yml', 'gravestone-server.toml', 'superbosses-common.toml', 'waystones-common.toml', 'sereneseasons/seasons.toml', 'trmt.json', 'create-server.toml', 'create_aeronautics_toolgun-server.toml')
Get-ChildItem "$root\config" -File -Recurse | ForEach-Object {
    $rel = $_.FullName.Substring("$root\config\".Length).Replace('\', '/')
    [void](New-Item -ItemType Directory -Force (Split-Path "$out\config\$rel"))
    Copy-Item $_.FullName "$out\config\$rel"
    if ($rel -in $forced) { Add-IndexFile "config/$rel" } else { Add-IndexFile "config/$rel" 'preserve = true' }
}
# first-start game options: only written when the player has none yet
Get-ChildItem "$root\defaults" -File | ForEach-Object { Copy-Item $_.FullName "$out\$($_.Name)" -Force; Add-IndexFile $_.Name 'preserve = true' }

[IO.File]::WriteAllText("$out\index.toml", $index.ToString(), $utf8)
$pack = @(
    'name = "MNCHROME CREATE"', "version = `"$Version`"", 'pack-format = "packwiz:1.1.0"', '',
    '[index]', 'file = "index.toml"', 'hash-format = "sha256"', "hash = `"$(Get-Sha256 "$out\index.toml")`"", '',
    '[versions]', 'minecraft = "1.21.1"', "neoforge = `"$NeoForge`"", ''
) -join "`n"
[IO.File]::WriteAllText("$out\pack.toml", $pack, $utf8)
"Exported $out ($Version)"
