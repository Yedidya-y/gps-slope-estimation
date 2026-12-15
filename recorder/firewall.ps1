# Adds or removes the one Windows Firewall rule the recorder needs. Requires administrator rights.
# The rule covers only Java, port 8443, this computer's address on the phone
# connection, and devices on that same connection.
param(
    [Parameter(Mandatory)] [ValidateSet('Add', 'Remove')] [string] $Action,
    [string] $Address,
    [string] $Java
)
$ErrorActionPreference = 'Stop'
$name = 'GPS Phone Recorder'

Get-NetFirewallRule -DisplayName $name -ErrorAction SilentlyContinue | Remove-NetFirewallRule
if ($Action -eq 'Add') {
    New-NetFirewallRule -DisplayName $name -Direction Inbound -Action Allow -Protocol TCP -LocalPort 8443 `
        -Program $Java -LocalAddress $Address -RemoteAddress LocalSubnet | Out-Null
}
