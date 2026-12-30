# Reports mixin classes that a mod declares but does not contain, and mixins built for old Forge (m_123_ / f_123_ names).
# Both crash the game at launch.
param([Parameter(Mandatory)][string]$Jars)
Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
function Read-Entry($e) { $s = New-Object IO.StreamReader($e.Open()); $x = $s.ReadToEnd(); $s.Dispose(); $x }
$script:configs = 0; $owners = @{}
function Scan-Zip($zip, $name) {
    $names = New-Object 'Collections.Generic.HashSet[string]'; foreach ($e in $zip.Entries) { [void]$names.Add($e.FullName) }
    $list = @()
    $toml = $zip.GetEntry('META-INF/neoforge.mods.toml')
    if ($toml) { $list += [regex]::Matches((Read-Entry $toml), '(?m)^\s*config\s*=\s*["'']([^"'']+)["'']') | ForEach-Object { $_.Groups[1].Value } }
    $mf = $zip.GetEntry('META-INF/MANIFEST.MF')
    if ($mf) { $m = [regex]::Match(((Read-Entry $mf) -replace "`r?`n ", ''), '(?m)^MixinConfigs:\s*(.+)$'); if ($m.Success) { $list += $m.Groups[1].Value.Trim() -split '\s*,\s*' } }
    foreach ($c in $list | Select-Object -Unique) {
        $e = $zip.GetEntry($c); if (-not $e) { "NOCONFIG $name : $c"; continue }
        $script:configs++; if ($owners[$c] -and $owners[$c] -ne $name) { "DUPCONFIG $c : $($owners[$c]) and $name" }; $owners[$c] = $name
        $txt = Read-Entry $e
        $pkg = [regex]::Match($txt, '"package"\s*:\s*"([^"]+)"').Groups[1].Value
        foreach ($k in 'mixins', 'client', 'server') {
            $a = [regex]::Match($txt, '"' + $k + '"\s*:\s*\[([^\]]*)\]').Groups[1].Value -replace '(?m)//.*$', ''
            foreach ($q in [regex]::Matches($a, '"([^"]+)"')) {
                $p = ($pkg + '.' + $q.Groups[1].Value).Replace('.', '/') + '.class'
                if (-not $names.Contains($p)) { "MISSING  $name : $c [$k] $($q.Groups[1].Value)" }
                elseif ((Read-Entry $zip.GetEntry($p)) -match '\b[mf]_\d+_') { "SRGNAME  $name : $c [$k] $($q.Groups[1].Value) targets $($Matches[0])" }
            }
        }
    }
    $meta = $zip.GetEntry('META-INF/jarjar/metadata.json'); $nested = @(); if ($meta) { $nested = @([regex]::Matches((Read-Entry $meta), '"path"\s*:\s*"([^"]+)"') | ForEach-Object { $_.Groups[1].Value }) }
    foreach ($j in $zip.Entries | Where-Object { $_.FullName -in $nested }) {
        $ms = New-Object IO.MemoryStream; $s = $j.Open(); $s.CopyTo($ms); $s.Dispose(); $ms.Position = 0
        Scan-Zip (New-Object IO.Compression.ZipArchive($ms)) "$name>$($j.Name)"
    }
}
Get-ChildItem "$Jars\*.jar" | ForEach-Object { $z = [IO.Compression.ZipFile]::OpenRead($_.FullName); Scan-Zip $z $_.Name; $z.Dispose() }
"checked $script:configs mixin configs"