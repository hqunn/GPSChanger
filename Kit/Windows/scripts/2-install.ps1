# Step 2, and the weekly Refresh.bat: signs the app with the tester's own Apple ID and installs it.
# Installing over the old app keeps its pairing file and favorites. Never delete the app first.
param([switch]$Refresh)
. (Join-Path $PSScriptRoot "common.ps1")

# plumesign logs debug details by default; show only its normal messages.
$env:RUST_LOG = "info"

# These two print straight to the window: capturing their output would hide the questions.
function Invoke-SignIn {
    Write-Host "`nSign in with your own Apple ID. It goes to Apple, not to the person who made this app." -ForegroundColor Cyan
    Write-Host "The password is visible while you type it, so make sure nobody is watching.`n"
    # Without an email on the command line, plumesign only prints its help.
    $Email = (Read-Host "Apple ID email").Trim()
    if ($Email -notmatch "^[^\s@]+@[^\s@]+$") { Stop-WithFix "That is not an email address." @("Run this file again and type your full Apple ID email.") }
    & $SignTool account login --username $Email
}

function Invoke-Install {
    Write-Host "`nSigning and installing. Keep the iPhone unlocked...`n"
    & $SignTool sign --package $Ipa --apple-id --register-and-install --udid (Get-ConnectionNumber $Udid)
}

if ($Refresh) { Write-Host "Weekly refresh: renewing GPSChanger for 7 more days`n" }
else { Write-Host "Step 2 of 3: installing GPSChanger`n" }

Assert-Files @($SignTool, $Ipa)
$Udid = Get-IPhone
Write-Ok "iPhone connected"

# The sign-in is saved in %APPDATA%\PlumeImpactor, so this is normally needed only once.
if ((Get-ToolOutput $SignTool @("account", "list")) -notmatch "Saved accounts") {
    Invoke-SignIn
    if ($LASTEXITCODE -ne 0) {
        Stop-WithFix "The sign-in did not work." @("Check the email, password and 6-digit code, then run this file again.")
    }
    Write-Ok "Signed in"
}

Invoke-Install
if ($LASTEXITCODE -ne 0) {
    Write-Host "`nThat did not work. Apple sometimes asks you to sign in again." -ForegroundColor Yellow
    if ((Read-Host "Sign in again and retry? (Y/N)") -match "^\s*y") {
        Invoke-SignIn
        if ($LASTEXITCODE -eq 0) { Invoke-Install }
    }
}
if ($LASTEXITCODE -ne 0 -or -not (Get-InstalledAppId $Udid)) {
    Stop-WithFix "The app was not installed." @(
        "Read the message above. Common causes:",
        "- The iPhone was locked, or Developer Mode is off: run 1-Check-PC-and-iPhone.bat.",
        "- This iPhone already has 3 apps signed with a free Apple ID: delete one of the others.",
        "Then run this file again.")
}
Write-Ok "Installed"

if ($Refresh) {
    Write-Host "`nDone. Open GPSChanger once to check it. Run this again within 7 days." -ForegroundColor Green
    exit 0
}
Write-Host "`nOn the iPhone:" -ForegroundColor Green
Write-Host "1. Open Settings > General > VPN & Device Management."
Write-Host "2. Tap your Apple ID and tap Trust."
Write-Host "Then run 3-Pair-iPhone.bat"
