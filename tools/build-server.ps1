# Builds dist/server/ (files for a NeoForge server) from the pack on GitHub. Run it again after an update: only changed files are downloaded.
# The jars belong to their authors: upload the folder to your own server, do not publish it.
param([switch]$Phone, [string]$Pack = 'https://raw.githubusercontent.com/pesprespes/mnchrome-create/main/pack/pack.toml')
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
# Load limits for the server: ServerCore lowers these under load and never raises them above the first number.
# Keep view and simulation distance the same as in the guide's server.properties.
function Set-ServerLoad($file, $view, $sim, $chunkTick, $mobs) {
    $steps = @(@('CHUNK_TICK_DISTANCE', $chunkTick, 4, 1, 15), @('MOBCAP_PERCENTAGE', $mobs, 50, 10, 15), @('SIMULATION_DISTANCE', $sim, 3, 1, 15), @('CHUNK_TICK_DISTANCE', 4, 2, 1, 15), @('MOBCAP_PERCENTAGE', 50, 30, 10, 15), @('VIEW_DISTANCE', $view, 4, 1, 150))
    $list = ($steps | ForEach-Object { "    - setting: '$($_[0])'`n      max: $($_[1])`n      min: $($_[2])`n      increment: $($_[3])`n      interval: $($_[4])`n" }) -join "`n"
    $t = [IO.File]::ReadAllText("$root\config\servercore\config.yml").Replace("`r`n", "`n")
    $new = [regex]::Replace($t, '(?s)(  dynamic-settings:\n).*?(\n\n# A special mobcap)', { param($m) $m.Groups[1].Value + $list + $m.Groups[2].Value })
    $new = $new -replace '(?m)^    CHUNK_TICK_DISTANCE: \d+', "    CHUNK_TICK_DISTANCE: $chunkTick" -replace '(?m)^    MOBCAP_PERCENTAGE: \d+', "    MOBCAP_PERCENTAGE: $mobs"
    if ($new -notmatch "setting: 'VIEW_DISTANCE'") { throw 'ServerCore config has changed: load limits not written' }
    New-Item -ItemType Directory -Force (Split-Path $file) | Out-Null
    [IO.File]::WriteAllText($file, $new, (New-Object Text.UTF8Encoding($false)))
}
# Small mod with the Android build of SQLite: Gadgets and Gizmos leaves it out and the server would crash on a phone.
function Build-PhonePatch($jar, $modsDir) {
    $sq = "$root\dist\sqlite-jdbc-3.46.1.3.jar"
    if (-not (Test-Path $sq)) {
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        (New-Object Net.WebClient).DownloadFile('https://repo1.maven.org/maven2/org/xerial/sqlite-jdbc/3.46.1.3/sqlite-jdbc-3.46.1.3.jar', $sq)
    }
    if ((Get-FileHash $sq -Algorithm SHA256).Hash -ne '4A4832720A65EAF7F4D6FD7EDE52087B994DC5633C076F9E994DC0C8B4B0B4FA') { throw "Unexpected file: $sq" }
    $src = "$root\phone-patch"; $tmp = "$root\dist\phone-patch-build"
    if (Test-Path $tmp) { Remove-Item $tmp -Recurse -Force }
    New-Item -ItemType Directory -Force "$tmp\stub", "$tmp\jar\natives" | Out-Null
    & javac --release 21 -d "$tmp\stub" "$src\stub\net\neoforged\fml\common\Mod.java"; if ($LASTEXITCODE) { throw 'javac failed (is a JDK installed?)' }
    & javac --release 21 -cp "$tmp\stub" -d "$tmp\jar" "$src\src\mnchrome\phone\PhonePatch.java"; if ($LASTEXITCODE) { throw 'javac failed' }
    Copy-Item "$src\res\*" "$tmp\jar" -Recurse -Force
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $z = [IO.Compression.ZipFile]::OpenRead($sq)
    try { [IO.Compression.ZipFileExtensions]::ExtractToFile($z.GetEntry('org/sqlite/native/Linux-Android/aarch64/libsqlitejdbc.so'), "$tmp\jar\natives\libsqlitejdbc.so", $true) } finally { $z.Dispose() }
    # Anvil MC switches Loot Journal off because Modrinth marks it client-only, but players cannot join without it: ship it inside this mod
    $lj = @(Get-ChildItem $modsDir -Filter 'loot_journal-*.jar'); if ($lj.Count -ne 1) { throw 'Loot Journal not found' }
    $ver = [regex]::Match($lj[0].Name, '^loot_journal-([\d.]+)').Groups[1].Value
    New-Item -ItemType Directory -Force "$tmp\jar\META-INF\jarjar" | Out-Null
    Move-Item $lj[0].FullName "$tmp\jar\META-INF\jarjar\loot_journal.jar"
    [IO.File]::WriteAllText("$tmp\jar\META-INF\jarjar\metadata.json", "{`"jars`":[{`"identifier`":{`"group`":`"dev.obscuria`",`"artifact`":`"loot_journal`"},`"version`":{`"range`":`"[$ver,)`",`"artifactVersion`":`"$ver`"},`"path`":`"META-INF/jarjar/loot_journal.jar`",`"isObfuscated`":false}]}")
    & jar --create --file $jar -C "$tmp\jar" .; if ($LASTEXITCODE) { throw 'jar failed' }
    Remove-Item $tmp -Recurse -Force
}
$out = "$root\dist\server"; New-Item -ItemType Directory -Force $out | Out-Null
$tool = "$root\dist\packwiz-installer-bootstrap.jar"
if (-not (Test-Path $tool)) {
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    (New-Object Net.WebClient).DownloadFile('https://github.com/packwiz/packwiz-installer-bootstrap/releases/download/v0.0.3/packwiz-installer-bootstrap.jar', $tool)
}
if ((Get-FileHash $tool -Algorithm SHA256).Hash -ne 'A8FBB24DC604278E97F4688E82D3D91A318B98EFC08D5DBFCBCBCAB6443D116C') { throw "Unexpected file: $tool" }
Push-Location $out
try { & java -Xmx512m -jar $tool -g -s server $Pack; if ($LASTEXITCODE) { throw "packwiz-installer failed ($LASTEXITCODE)" } } finally { Pop-Location }
# mod files changed by this run, so an update does not mean uploading everything again
$mods = @(Get-ChildItem "$out\mods" -Filter *.jar | ForEach-Object { $_.Name })
$last = "$root\dist\server-mods.txt"
if (Test-Path $last) {
    $old = @(Get-Content $last)
    'Upload:'; $mods | Where-Object { $_ -notin $old } | ForEach-Object { "  + $_" }
    'Delete on the server:'; $old | Where-Object { $_ -notin $mods } | ForEach-Object { "  - $_" }
}
$mods | Set-Content $last -Encoding UTF8
Set-ServerLoad "$out\config\servercore\config.yml" 8 6 8 100
Copy-Item "$root\server\NAVOD.txt", "$root\server\NAVOD-PC.txt" $out -Force
"Server files: $out ($($mods.Count) mods)"
# Phone server (Anvil MC on Android): same files plus the Android builds of Sable's physics library and SQLite.
# Only for a server running on Android: on a PC or a normal hosting this mod stops the game from starting.
if ($Phone) {
    $dst = "$root\dist\server-telefon"; New-Item -ItemType Directory -Force $dst | Out-Null
    $patch = "$root\dist\sable-android-patch-2.0.3.jar"
    if (-not (Test-Path $patch)) {
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        (New-Object Net.WebClient).DownloadFile('https://cdn.modrinth.com/data/Fo4aonKl/versions/CsE39kHl/sable-android-patch-2.0.3.jar', $patch)
    }
    if ((Get-FileHash $patch -Algorithm SHA256).Hash -ne 'AE6E2675C240DE7CBF3B4D539FD35516C4DCAF78BE40F6728B2F04EF1CF53CE9') { throw "Unexpected file: $patch" }
    foreach ($d in 'mods', 'config', 'moonlight-global-datapacks') { robocopy "$out\$d" "$dst\$d" /MIR /NJH /NJS /NFL /NDL /NP | Out-Null; if ($LASTEXITCODE -ge 8) { throw "copy of $d failed" } }
    Set-ServerLoad "$dst\config\servercore\config.yml" 6 4 6 70
    Copy-Item $patch "$dst\mods" -Force
    Build-PhonePatch "$dst\mods\mnchrome-phone-patch-1.1.0.jar" "$dst\mods"
    Copy-Item "$root\server\NAVOD-TELEFON.txt" $dst -Force
    # the physics library must match Sable: warn when the pack moves to a version the patch was not checked with
    if (-not (Test-Path "$dst\mods\sable-neoforge-1.21.1-2.0.7.jar")) { Write-Warning 'Sable changed: check that sable-android-patch still fits before uploading.' }
    "Phone files: $dst"
    $global:LASTEXITCODE = 0
}
