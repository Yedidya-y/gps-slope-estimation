# Starts the recorder on the USB tethering connection to the phone.
# Windows asks for administrator approval twice: to open the port, and to close it
# when the recorder stops (Ctrl+C).
#
# With a phone hotspot instead of a cable, pass this computer's address on it:
#   .\start_recorder.ps1 -Address 192.168.x.x
param([string] $Address)
$ErrorActionPreference = 'Stop'

if (-not $Address) {
    $usb = Get-NetAdapter | Where-Object { $_.Status -eq 'Up' -and $_.InterfaceDescription -match 'Remote NDIS' } |
        Select-Object -First 1
    if (-not $usb) { throw 'No USB tethering found. Turn on USB tethering on the phone.' }
    $Address = (Get-NetIPAddress -InterfaceIndex $usb.InterfaceIndex -AddressFamily IPv4).IPAddress
}
if (-not (Get-NetIPAddress -IPAddress $Address -ErrorAction SilentlyContinue)) {
    throw "$Address is not an address of this computer."
}

$javaHome = (cmd /c 'java -XshowSettings:properties -version 2>&1' | Select-String 'java\.home = (.+)').Matches[0].Groups[1].Value.Trim()
$java = Join-Path $javaHome 'bin\java.exe'
$firewall = Join-Path $PSScriptRoot 'firewall.ps1'

function Set-RecorderRule([string] $Arguments) {
    $process = Start-Process powershell.exe -Verb RunAs -Wait -PassThru -WindowStyle Hidden `
        -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$firewall`" $Arguments"
    if ($process.ExitCode -ne 0) { throw 'Changing the firewall rule failed.' }
}

Set-RecorderRule "-Action Add -Address $Address -Java `"$java`""
try {
    & $java (Join-Path $PSScriptRoot 'PhoneRecorder.java') $Address (Join-Path $PSScriptRoot '..\data\stationary')
} finally {
    Set-RecorderRule '-Action Remove'
}
