# Step 3: creates the pairing file over USB, copies it into the app and deletes it from this PC.
. (Join-Path $PSScriptRoot "common.ps1")

Write-Host "Step 3 of 3: pairing the app with this iPhone`n"
$Udid = Get-IPhone
Write-Ok "iPhone connected"

$AppId = Get-InstalledAppId $Udid
if (-not $AppId) { Stop-WithFix "GPSChanger is not installed." @("Run 2-Install-App.bat first.") }

# The file holds a private key to this iPhone, so it never stays on the PC.
$File = Join-Path $env:LOCALAPPDATA ("gpschanger-" + [guid]::NewGuid().ToString("N") + ".plist")
try {
    # The name must match PairingStore.hostname in the app.
    $Pairing = Get-ToolOutput $DeviceTool @("--udid", $Udid, "remotepairing_lockdown", "pair", "gpschanger", $File)
    if (-not (Test-Path -LiteralPath $File)) {
        Stop-WithFix "Pairing failed." @("Unlock the iPhone, check that Developer Mode is on, and run this file again.", "", $Pairing.Trim())
    }
    Write-Ok "Pairing file created"

    $Copy = Get-ToolOutput $DeviceTool @("--udid", $Udid, "afc", "--documents", $AppId, "upload", $File, "/Documents/rppairing.plist")
    $Listing = Get-ToolOutput $DeviceTool @("--udid", $Udid, "afc", "--documents", $AppId, "list", "/Documents")
    if ($Listing -notmatch "rppairing\.plist") {
        Stop-WithFix "Could not copy the pairing file into the app." @("Close GPSChanger on the iPhone and run this file again.", "", $Copy.Trim())
    }
    Write-Ok "Pairing file copied into the app"
} finally {
    if (Test-Path -LiteralPath $File) { Remove-Item -LiteralPath $File -Force }
}

Write-Host "`nThe PC part is finished. Now on the iPhone:" -ForegroundColor Green
Write-Host "1. Connect to Wi-Fi and open GPSChanger. The Setup screen opens."
Write-Host "2. Tap Get Clash Mi and install it (skip 2-4 if you have LocalDevVPN; just turn it on)."
Write-Host "3. Back in GPSChanger, tap Add the VPN profile, then save and select loopback.yaml in Clash Mi."
Write-Host "4. Turn the VPN on in Clash Mi and tap Allow."
Write-Host "5. In GPSChanger, tap Check now and wait for 5 green ticks."
