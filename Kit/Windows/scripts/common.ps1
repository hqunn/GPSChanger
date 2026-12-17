# Shared helpers. Plain ASCII and Windows PowerShell 5.1 only, so it runs on any Windows 10/11 PC.
$Root = Split-Path -Parent $PSScriptRoot
$Tools = Join-Path $Root "tools"
$DeviceTool = Join-Path $Tools "idevice-tools.exe"
$ListTool = Join-Path $Tools "idevice_id.exe"
$SignTool = Join-Path $Tools "plumesign.exe"
$Ipa = Join-Path (Split-Path -Parent $Root) "GPSChanger.ipa"

function Write-Ok($Text) { Write-Host "[OK]   $Text" -ForegroundColor Green }

# Shows one clear fix and ends the script.
function Stop-WithFix($Problem, $Fix) {
    Write-Host ""
    Write-Host "[STOP] $Problem" -ForegroundColor Red
    foreach ($Line in $Fix) { Write-Host "       $Line" -ForegroundColor Yellow }
    exit 1
}

# Runs a program and returns everything it printed as one text.
function Get-ToolOutput($Program, [string[]]$Arguments) {
    $Old = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    try { return (& $Program @Arguments 2>&1 | ForEach-Object { "$_" } | Out-String) }
    finally { $ErrorActionPreference = $Old }
}

function Assert-Files([string[]]$Paths) {
    foreach ($Path in $Paths) {
        if (-not (Test-Path -LiteralPath $Path)) {
            Stop-WithFix "Missing file: $Path" @(
                "Right-click the zip, choose Extract All, and run the files from the extracted folder.",
                "Keep the Windows folder inside the GPSChanger folder.",
                "If it is still missing, look in Windows Security > Protection history.")
        }
        Unblock-File -LiteralPath $Path
    }
}

function Test-AppleService {
    $Client = New-Object System.Net.Sockets.TcpClient
    try { return $Client.ConnectAsync("127.0.0.1", 27015).Wait(3000) }
    catch { return $false }
    finally { $Client.Close() }
}

# Returns the ID of the one iPhone connected by cable, or stops with a fix.
function Get-IPhone {
    Assert-Files @($DeviceTool, $ListTool)
    if (-not (Test-AppleService)) {
        Start-Process "ms-windows-store://pdp/?ProductId=9NP83LWLPZ9K"
        Stop-WithFix "Windows cannot talk to iPhones yet." @(
            "1. Install 'Apple Devices' from the Microsoft Store page that just opened.",
            "2. Open it once with the iPhone connected.",
            "3. Run this file again.")
    }
    $Ids = @()
    $IsUsb = $false
    foreach ($Line in (Get-ToolOutput $ListTool @()) -split "`n") {
        if ($Line -match "connection_type:") { $IsUsb = $Line -match "connection_type: Usb" }
        if ($IsUsb -and $Line -match 'udid: "([^"]+)"') { $Ids += $Matches[1] }
    }
    $Ids = @($Ids | Sort-Object -Unique)
    if ($Ids.Count -eq 0) {
        Stop-WithFix "No iPhone found on the USB cable." @(
            "1. Connect the iPhone with a cable and unlock it.",
            "2. Tap Trust on the iPhone and enter its passcode.",
            "3. Run this file again.")
    }
    if ($Ids.Count -gt 1) { Stop-WithFix "More than one iPhone or iPad is connected." @("Leave only one connected and run this file again.") }
    return $Ids[0]
}

# plumesign's --udid option really wants the connection number, which changes each time the cable is plugged in.
function Get-ConnectionNumber($Udid) {
    $Devices = Get-ToolOutput $ListTool @()
    if ($Devices -match "connection_type: Usb,\s*udid: `"$([regex]::Escape($Udid))`",\s*device_id: (\d+)") { return $Matches[1] }
    Stop-WithFix "The iPhone was disconnected." @("Connect it again, unlock it, and run this file again.")
}

# Signing with a free Apple ID can change the app's ID, so look up the installed one.
function Get-InstalledAppId($Udid) {
    $Apps = Get-ToolOutput $DeviceTool @("--udid", $Udid, "instproxy", "lookup")
    if ($Apps -match "(?im)^\s*(\S*gpschanger\S*)\s*$") { return $Matches[1] }
    return $null
}
