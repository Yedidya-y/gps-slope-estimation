# Copies the newest GPSTest log from an Android phone connected by USB.
# The phone must be unlocked, with USB mode set to file transfer.
# The log contains exact coordinates: choose a folder outside the repository.
param([Parameter(Mandatory)] [string] $Destination)
$ErrorActionPreference = 'Stop'

$shell = New-Object -ComObject Shell.Application
$phones = @($shell.Namespace(17).Items() | Where-Object { -not $_.IsFileSystem -and $_.IsFolder })
if (-not $phones) { throw 'No phone found. Unlock it and set USB mode to file transfer.' }

$logs = foreach ($phone in $phones) {
    foreach ($storage in @($phone.GetFolder.Items())) {
        $folder = $storage
        foreach ($name in 'Download', 'GPSTest') {
            if ($folder) { $folder = @($folder.GetFolder.Items() | Where-Object { $_.Name -eq $name })[0] }
        }
        if ($folder) { $folder.GetFolder.Items() | Where-Object { $_.Name -like 'gnss_log_*' -and $_.Name -notlike '*.json' } }
    }
}
if (-not $logs) { throw 'No GPSTest log in Download\GPSTest. Is file output switched on in the app?' }
$log = @($logs | Sort-Object Name)[-1]      # names contain the date and time

New-Item -ItemType Directory -Force $Destination | Out-Null
$Destination = (Resolve-Path $Destination).Path
$base = [IO.Path]::GetFileNameWithoutExtension($log.Name)
if (Get-ChildItem $Destination -Filter "$base*") { throw "$base was already copied." }
$shell.Namespace($Destination).CopyHere($log, 16)

# The copy runs in the background: wait until the size stops changing.
$deadline = (Get-Date).AddMinutes(5); $last = -1
while ($true) {
    Start-Sleep -Seconds 2
    $file = Get-ChildItem $Destination -Filter "$base*" | Select-Object -First 1
    if ($file -and $file.Length -gt 0 -and $file.Length -eq $last) { break }
    if ($file) { $last = $file.Length }
    if ((Get-Date) -gt $deadline) { throw 'Copying took too long.' }
}
$file.FullName
