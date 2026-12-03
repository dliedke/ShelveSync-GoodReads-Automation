# Registers the native messaging host for Edge (current user only).
$id = 'cjocgdaoohkbpbhkhgmnabkcdknkfmnh'
$name = 'com.shelfsync.goodreads_cookie'
$json = Join-Path $PSScriptRoot "host\$name.json"
$manifest = [ordered]@{
    name = $name
    description = 'ShelfSync Goodreads cookie updater'
    path = Join-Path $PSScriptRoot 'host\host.bat'
    type = 'stdio'
    allowed_origins = @("chrome-extension://$id/")
} | ConvertTo-Json
[IO.File]::WriteAllText($json, $manifest)
$key = "HKCU:\Software\Microsoft\Edge\NativeMessagingHosts\$name"
New-Item -Path $key -Force | Out-Null
Set-Item -Path $key -Value $json
Write-Host "Host registered. Load the folder '$PSScriptRoot\extension' in edge://extensions (expected ID: $id)."
