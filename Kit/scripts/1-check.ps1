# Step 1: checks the PC, the cable and Developer Mode. Changes nothing except showing the Developer Mode switch.
. (Join-Path $PSScriptRoot "common.ps1")

Write-Host "Step 1 of 3: checking this PC and the iPhone`n"
Assert-Files @($DeviceTool, $ListTool, $SignTool, $Ipa)
Write-Ok "All files are here"

$Udid = Get-IPhone
Write-Ok "iPhone connected"

$Status = Get-ToolOutput $DeviceTool @("--udid", $Udid, "amfi", "status")
if ($Status -match "Enabled: true") {
    Write-Ok "Developer Mode is on"
    Write-Host "`nAll good. Now run 2-Install-App.bat" -ForegroundColor Green
    exit 0
}
if ($Status -notmatch "Enabled: false") {
    Stop-WithFix "The iPhone did not answer." @("Unlock it, tap Trust if it asks, and run this file again.", "", $Status.Trim())
}

# Makes the Developer Mode switch appear in Settings.
Get-ToolOutput $DeviceTool @("--udid", $Udid, "amfi", "show") | Out-Null
Stop-WithFix "Developer Mode is off." @(
    "On the iPhone:",
    "1. Open Settings > Privacy & Security > Developer Mode (at the bottom).",
    "2. Turn it on and tap Restart.",
    "3. After the restart, unlock the iPhone, tap Turn On and enter the passcode.",
    "4. Run this file again.")
