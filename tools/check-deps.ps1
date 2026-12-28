# Checks mods.toml dependency ranges (incl. nested jars) of all jars in a folder.
param([Parameter(Mandatory)][string]$Jars, [string]$Mc = '1.21.1', [string]$NeoForge = '21.1.269')
Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
function Read-Entry($e) { $s = New-Object IO.StreamReader($e.Open()); $x = $s.ReadToEnd(); $s.Dispose(); $x }
function Get-Nums($v) { @([regex]::Matches(($v -replace '\+.*$', ''), '\d+') | ForEach-Object { [long]$_.Value }) }
function Compare-Ver($a, $b) { $x = @(Get-Nums $a); $y = @(Get-Nums $b); for ($i = 0; $i -lt [Math]::Max($x.Count, $y.Count); $i++) { $p = 0; $q = 0; if ($i -lt $x.Count) { $p = $x[$i] }; if ($i -lt $y.Count) { $q = $y[$i] }; if ($p -ne $q) { return [Math]::Sign($p - $q) } }; 0 }
function Test-Range($v, $r) {
    if (-not $r -or $r -eq '*') { return $true }
    $m = [regex]::Matches($r, '([\[\(])([^\[\]\(\)]*)([\]\)])'); if (-not $m.Count) { return $true }
    foreach ($k in $m) {
        $p = $k.Groups[2].Value -split ','; $lo = $p[0].Trim()
        if ($p.Count -eq 1) { if ((Compare-Ver $v $lo) -eq 0) { return $true }; continue }
        $hi = $p[1].Trim(); $ok = $true
        if ($lo) { $c = Compare-Ver $v $lo; if ($c -lt 0 -or ($c -eq 0 -and $k.Groups[1].Value -eq '(')) { $ok = $false } }
        if ($hi) { $c = Compare-Ver $v $hi; if ($c -gt 0 -or ($c -eq 0 -and $k.Groups[3].Value -eq ')')) { $ok = $false } }
        if ($ok) { return $true }
    }; $false
}
$have = @{ minecraft = $Mc; neoforge = $NeoForge }; $deps = New-Object Collections.ArrayList
function Scan-Zip($zip, $name) {
    $mf = $zip.GetEntry('META-INF/MANIFEST.MF'); $iv = ''; if ($mf) { $iv = [regex]::Match((Read-Entry $mf), '(?m)^Implementation-Version:\s*(\S+)').Groups[1].Value }
    $e = $zip.GetEntry('META-INF/neoforge.mods.toml')
    if ($e) {
        $cur = $null; $list = @()
        foreach ($ln in ((Read-Entry $e) -replace '(?m)^\s*#.*$', '') -split "`r?`n") {
            if ($ln -match '^\s*\[\[\s*(.+?)\s*\]\]') { $cur = @{ _ = $matches[1] }; $list += $cur }
            elseif ($cur -and $ln -match '^\s*(\w+)\s*=\s*["'']([^"'']*)["'']') { $cur[$matches[1]] = $matches[2] }
        }
        foreach ($c in $list) {
            if ($c._ -eq 'mods') { $v = $c.version; if ($v -match 'jarVersion') { $v = $iv }; if (-not $have[$c.modId] -or (Compare-Ver $v $have[$c.modId]) -gt 0) { $have[$c.modId] = $v } }
            elseif ($c._ -like 'dependencies*') { $ty = $c.type; if (-not $ty) { $ty = 'required' }; [void]$deps.Add([pscustomobject]@{ f = $name; id = $c.modId; ty = $ty.ToLower(); r = $c.versionRange }) }
        }
    }
    foreach ($j in $zip.Entries | Where-Object { $_.FullName -like 'META-INF/jarjar/*.jar' }) {
        $ms = New-Object IO.MemoryStream; $s = $j.Open(); $s.CopyTo($ms); $s.Dispose(); $ms.Position = 0
        try { Scan-Zip (New-Object IO.Compression.ZipArchive($ms)) "$name>$($j.Name)" } catch {}
    }
}
Get-ChildItem "$Jars\*.jar" | ForEach-Object { $z = [IO.Compression.ZipFile]::OpenRead($_.FullName); Scan-Zip $z $_.Name; $z.Dispose() }
"modids $($have.Count), deps $($deps.Count)"
foreach ($d in $deps) {
    $v = $have[$d.id]
    # FML itself accepts "[1.21,1.21.1)" on 1.21.1
    if ($d.id -eq 'minecraft' -and $d.r -match '^\[1\.21, ?1\.21\.1\)$') { continue }
    if ($d.ty -eq 'required' -and $null -eq $v) { "MISSING  $($d.f) needs $($d.id) $($d.r)" }
    elseif ($d.ty -in 'required', 'optional' -and $v -and -not (Test-Range $v $d.r)) { "RANGE    $($d.f) $($d.ty) $($d.id) $($d.r) have $v" }
    elseif ($d.ty -in 'incompatible', 'discouraged' -and $v -and (Test-Range $v $d.r)) { "$($d.ty.ToUpper()) $($d.f) x $($d.id) $($d.r) have $v" }
}