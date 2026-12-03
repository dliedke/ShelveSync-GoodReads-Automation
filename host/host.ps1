# Edge native messaging host: receives the Goodreads cookie and updates
# shelfsync_config.lua on the Kindle over MTP. ASCII only (Windows PowerShell 5.1).
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$PluginPath = 'koreader', 'plugins', 'shelfsync.koplugin'
$SettingsPath = 'koreader', 'settings'
$ConfigName = 'shelfsync_config.lua'
$CopyFlags = 0x614   # no progress, yes to all, no mkdir prompt, no error UI
$utf8 = New-Object Text.UTF8Encoding($false)
$work = Join-Path $env:TEMP ('shelfsync_' + [guid]::NewGuid().ToString('N'))

function Read-Exact($stream, [int]$count) {
    $buf = New-Object byte[] $count
    $off = 0
    while ($off -lt $count) {
        $n = $stream.Read($buf, $off, $count - $off)
        if ($n -le 0) { throw 'Incomplete message.' }
        $off += $n
    }
    return , $buf
}

function Send-Reply([bool]$ok, [string]$message) {
    $json = @{ ok = $ok; message = $message } | ConvertTo-Json -Compress
    $bytes = $utf8.GetBytes($json)
    $out = [Console]::OpenStandardOutput()
    $out.Write([BitConverter]::GetBytes([int]$bytes.Length), 0, 4)
    $out.Write($bytes, 0, $bytes.Length)
    $out.Flush()
}

function Get-Item2($folder, $name) {
    # The path leaf also matches on USB drives when Explorer hides extensions.
    foreach ($i in $folder.Items()) {
        if ($i.Name -eq $name -or ($i.Path -split '\\')[-1] -eq $name) { return $i }
    }
}

function Open-Path($folder, $path) {
    foreach ($name in $path) {
        $item = Get-Item2 $folder $name
        if (-not $item) { return $null }
        $folder = $item.GetFolder
    }
    return $folder
}

# Finds the one connected Kindle that has the plugin: an MTP device (any storage
# name) or a USB drive labelled Kindle. Other drives are never probed.
function Find-Kindle {
    $found = @()
    foreach ($dev in $shell.NameSpace(17).Items()) {
        if (-not $dev.IsFolder) { continue }
        if ($dev.Path -match '^[A-Za-z]:\\?$') {
            if ($dev.Name -notlike '*Kindle*') { continue }
            $roots = @(@{ Device = $dev.Path; Storage = $null })
        } else {
            if ($dev.Path -notmatch 'usb#|wpd|\\\\\?\\') { continue }
            $roots = @($dev.GetFolder.Items() | Where-Object { $_.IsFolder } |
                ForEach-Object { @{ Device = $dev.Path; Storage = $_.Name } })
        }
        foreach ($r in $roots) {
            $base = if ($r.Storage) { Open-Path $dev.GetFolder @($r.Storage) } else { $dev.GetFolder }
            if ($base -and (Open-Path $base $PluginPath)) { $found += $r }
        }
    }
    if ($found.Count -eq 0) { throw 'No Kindle with the ShelfSync plugin found. Connect it by USB and unlock it.' }
    if ($found.Count -gt 1) { throw 'More than one device with the ShelfSync plugin is connected. Leave only one.' }
    return $found[0]
}

function Open-Device($path) {
    foreach ($dev in $shell.NameSpace(17).Items()) {
        if ($dev.Path -ne $kindle.Device) { continue }
        $full = if ($kindle.Storage) { @($kindle.Storage) + $path } else { $path }
        $folder = Open-Path $dev.GetFolder $full
        if ($folder) { return $folder }
    }
    throw 'Kindle disconnected or KOReader folder not found.'
}
# Copies a device file to a fresh local folder; returns its bytes once complete.
function Read-DeviceFile($folder, $name) {
    $item = Get-Item2 $folder $name
    if (-not $item) { return $null }
    $size = [int64]$item.ExtendedProperty('System.Size')
    $dir = Join-Path $work ([guid]::NewGuid().ToString('N'))
    [void](New-Item -ItemType Directory $dir)
    $shell.NameSpace($dir).CopyHere($item, $CopyFlags)
    $file = Join-Path $dir $name
    for ($i = 0; $i -lt 60; $i++) {
        Start-Sleep -Milliseconds 250
        if (Test-Path -LiteralPath $file) {
            try {
                $b = [IO.File]::ReadAllBytes($file)
                if ($b.Length -gt 0 -and $b.Length -eq $size) { return , $b }
            } catch [IO.IOException] {}
        }
    }
    throw "Timed out reading $name from the Kindle."
}

# MTP ignores the "yes to all" flag, so overwriting always prompts. Moving the
# old file off the device first leaves nothing to overwrite.
function Write-DeviceFile([string]$source, [byte[]]$bytes) {
    $name = [IO.Path]::GetFileName($source)
    $item = Get-Item2 (Open-Device $PluginPath) $name
    if ($item) {
        $dir = Join-Path $work ([guid]::NewGuid().ToString('N'))
        [void](New-Item -ItemType Directory $dir)
        $shell.NameSpace($dir).MoveHere($item, $CopyFlags)
        for ($i = 0; $i -lt 60; $i++) {
            if (-not (Get-Item2 (Open-Device $PluginPath) $name)) { break }
            Start-Sleep -Milliseconds 250
        }
        if ($i -eq 60) { throw 'Could not remove the old config from the Kindle.' }
    }
    (Open-Device $PluginPath).CopyHere($source, $CopyFlags)
    $want = [Convert]::ToBase64String($bytes)
    for ($i = 0; $i -lt 10; $i++) {
        Start-Sleep -Seconds 1
        try {
            $got = Read-DeviceFile (Open-Device $PluginPath) $name
            if ($got -and [Convert]::ToBase64String($got) -eq $want) { return $true }
        } catch {}
    }
    return $false
}

try {
    $in = [Console]::OpenStandardInput()
    $len = [BitConverter]::ToInt32((Read-Exact $in 4), 0)
    if ($len -le 0 -or $len -gt 1MB) { throw 'Invalid message size.' }
    $cookie = [string](($utf8.GetString((Read-Exact $in $len)) | ConvertFrom-Json).cookie)

    if ($cookie -match '[\x00-\x1f\x7f]') { throw 'Cookie contains invalid characters.' }
    if ($cookie -notmatch '(^|; )at-main=' -or $cookie -notmatch '(^|; )session-id=') {
        throw 'Goodreads session not found. Sign in using Edge.'
    }

    [void](New-Item -ItemType Directory $work)
    $shell = New-Object -ComObject Shell.Application
    $kindle = Find-Kindle
    $plugin = Open-Device $PluginPath
    $oldBytes = Read-DeviceFile $plugin $ConfigName
    if (-not $oldBytes) { throw "$ConfigName does not exist in the plugin folder." }
    $old = $utf8.GetString($oldBytes)

    # Only the goodreads.cookie string is replaced; everything else is preserved.
    $rx = [regex]'(?s)(\bgoodreads\s*=\s*\{[^{}]*?\bcookie\s*=\s*)(''(?:\\.|[^''\\])*''|"(?:\\.|[^"\\])*")'
    $m = $rx.Matches($old)
    if ($m.Count -ne 1) { throw 'Field goodreads.cookie not found in the config.' }
    $g = $m[0].Groups[2]
    $lua = "'" + $cookie.Replace('\', '\\').Replace("'", "\'") + "'"
    $new = $old.Substring(0, $g.Index) + $lua + $old.Substring($g.Index + $g.Length)
    $newBytes = $utf8.GetBytes($new)

    # Keep the previous version, readable only through this user's profile.
    $bakDir = Join-Path $env:LOCALAPPDATA 'ShelfSyncCookie'
    [void](New-Item -ItemType Directory -Force $bakDir)
    [IO.File]::WriteAllBytes((Join-Path $bakDir 'shelfsync_config.bak.lua'), $oldBytes)

    $local = Join-Path $work $ConfigName
    [IO.File]::WriteAllBytes($local, $newBytes)
    $done = $false; $why = ''
    try { $done = Write-DeviceFile $local $newBytes } catch { $why = $_.Exception.Message }
    if (-not $done) {
        [IO.File]::WriteAllBytes($local, $oldBytes)
        $restored = $false
        try { $restored = Write-DeviceFile $local $oldBytes } catch {}
        if ($restored) { throw "Write failed; previous config restored. $why" }
        throw "Write failed and the config was NOT restored. Copy the backup from $bakDir. $why"
    }

    $msg = 'Config updated and verified. Restart KOReader.'
    try {
        $s = Read-DeviceFile (Open-Device $SettingsPath) 'goodreadssync_settings.lua'
        if ($s -and $utf8.GetString($s) -match '"session_cookie"\]\s*=\s*"[^"]') {
            $msg += ' WARNING: a cookie saved in the ShelfSync menu takes priority over the config; clear it there.'
        }
    } catch {}
    Send-Reply $true $msg
} catch {
    Send-Reply $false $_.Exception.Message
} finally {
    if (Test-Path -LiteralPath $work) { Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue }
}
