<# :
@echo off
setlocal
title OBS + NDI Setup
set "SELF=%~f0"
fltmc >nul 2>&1
if errorlevel 1 (
  echo Asking Windows for administrator permission...
  powershell -NoProfile -Command "Start-Process -FilePath $env:SELF -Verb RunAs"
  exit /b
)
powershell -NoProfile -Command "Invoke-Expression ([IO.File]::ReadAllText($env:SELF))"
echo.
pause
exit /b
#>

# ============================================================
#  OBS + NDI setup for Windows (Arm and Intel/AMD)
#
#  Arm PC:        C:\OBS      native Arm OBS (everyday use)
#                 C:\OBS-NDI  x64 OBS + NDI plugin (emulated)
#  Intel/AMD PC:  C:\OBS-NDI  only (runs natively)
#
#  Safe to run again: it replaces program files, keeps settings.
#  To move to a newer version, change the version AND its hash.
# ============================================================

$ErrorActionPreference = 'Stop'
$ProgressPreference    = 'SilentlyContinue'

$ObsVersion = '33.0.3'
$ObsHash = @{
    x64   = '18a68c325adbda6f6082d5281021a8d1e35a6432842800618e8690b71925c107'
    arm64 = 'be4796536a182f2c04c719b6edd7aa704ea4c083d5e511913d380ccfea00facf'
}
$NdiPluginVersion = '6.2.2'
$NdiPluginHash    = 'fae95a46683c7326c14dcc1d8c2782e4f0b510db99e0ea423e6a07142c3ceb6b'

$NdiToolsUrl = 'https://downloads.ndi.tv/Tools/NDI%206%20Tools.exe'
$VcRedistUrl = 'https://aka.ms/vs/17/release/vc_redist.x64.exe'

$Root   = "$env:SystemDrive\"
$ObsDir = Join-Path $Root 'OBS'
$NdiDir = Join-Path $Root 'OBS-NDI'
# Admin-only parent, so other programs cannot swap a file before it runs.
$Work   = Join-Path $env:ProgramFiles ('OBS-NDI-Setup-' + [guid]::NewGuid().ToString('N'))
$Log    = Join-Path $env:PUBLIC 'Documents\OBS-NDI-Setup.log'

function Say($text, $color = 'Gray') { Write-Host $text -ForegroundColor $color }
function Step($text) { Say ''; Say "== $text" 'Cyan' }

function Get-File($Url, $Name, $Sha256) {
    $path = Join-Path $Work $Name
    Say "Downloading $Name"
    & curl.exe -fL --retry 3 --connect-timeout 30 --progress-bar -o $path $Url
    if ($LASTEXITCODE -ne 0) { throw "Download failed (curl code $LASTEXITCODE): $Url" }
    if ($Sha256) {
        $actual = (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash
        if ($actual -ne $Sha256) { throw "$Name does not match its expected hash. It was not used." }
    }
    return $path
}

function Assert-Signed($Path, $Publisher) {
    $sig = Get-AuthenticodeSignature -LiteralPath $Path
    if ($sig.Status -ne 'Valid') { throw "$Path has no valid digital signature. It was not run." }
    $signer = $sig.SignerCertificate.Subject
    if ($Publisher -and $signer -notlike "*$Publisher*") { throw "Unexpected publisher: $signer" }
    Say "Signed by: $signer"
}

function Assert-NotRunning {
    while (Get-Process -Name obs64 -ErrorAction SilentlyContinue) {
        Say 'OBS is open. Close it, then press Enter to continue.' 'Yellow'
        [void](Read-Host)
    }
}

function Expand-Into($Zip, $Target) {
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $temp = Join-Path $Work ([IO.Path]::GetFileNameWithoutExtension($Zip))
    [IO.Compression.ZipFile]::ExtractToDirectory($Zip, $temp)
    [void](New-Item -ItemType Directory -Force -Path $Target)
    Get-ChildItem -LiteralPath $temp -Force | Copy-Item -Destination $Target -Recurse -Force
}

function New-DesktopShortcut($Name, $Dir, $Arguments) {
    $bin   = Join-Path $Dir 'bin\64bit'
    $shell = New-Object -ComObject WScript.Shell
    $link  = $shell.CreateShortcut((Join-Path ([Environment]::GetFolderPath('CommonDesktopDirectory')) "$Name.lnk"))
    $link.TargetPath       = Join-Path $bin 'obs64.exe'
    $link.WorkingDirectory = $bin
    $link.Arguments        = $Arguments
    $link.Save()
}

function Install-Obs($Arch, $Target) {
    $name = "OBS-Studio-$ObsVersion-Windows-$Arch.zip"
    $zip  = Get-File "https://github.com/obsproject/obs-studio/releases/download/$ObsVersion/$name" $name $ObsHash[$Arch]
    Say "Extracting to $Target"
    Expand-Into $zip $Target
    if (-not (Test-Path (Join-Path $Target 'bin\64bit\obs64.exe'))) { throw "obs64.exe is missing from $Target" }
}

function Get-NdiRuntime {
    # Read from the registry, because this window started before NDI was installed.
    $dirs = @([Environment]::GetEnvironmentVariable('NDI_RUNTIME_DIR_V6', 'Machine'))
    $dirs += Join-Path $env:ProgramFiles 'NDI\NDI 6 Runtime\v6'
    $dirs += Join-Path $env:ProgramFiles 'NDI\NDI 6 Tools\Runtime'
    foreach ($d in $dirs) {
        if ($d) {
            $dll = Join-Path $d 'Processing.NDI.Lib.x64.dll'
            if (Test-Path $dll) { return $dll }
        }
    }
}

function Install-NdiTools {
    $exe = Get-File $NdiToolsUrl 'NDI-Tools.exe'
    Assert-Signed $exe
    Say 'The NDI setup window is opening. Read the licence and click through it.' 'Yellow'
    $p = Start-Process -FilePath $exe -Wait -PassThru
    if ($p.ExitCode -notin 0, 3010) { throw "NDI Tools setup ended with code $($p.ExitCode)" }
}

$problems = @()
try { [void](Start-Transcript -Path $Log -Force) } catch { }

try {
    [void](New-Item -ItemType Directory -Path $Work)
    # The registry gives the real chip type, even inside an emulated program.
    $cpu   = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Environment').PROCESSOR_ARCHITECTURE
    if ($cpu -notin 'ARM64', 'AMD64') { throw "Unsupported processor type: $cpu" }
    $isArm = $cpu -eq 'ARM64'
    Say "Processor type: $cpu" 'Green'
    Assert-NotRunning

    Step 'Microsoft Visual C++ runtime'
    try {
        # Microsoft's x64 package also carries the Arm64 files.
        $vc = Get-File $VcRedistUrl 'vc_redist.x64.exe'
        Assert-Signed $vc 'Microsoft Corporation'
        $p = Start-Process -FilePath $vc -ArgumentList '/install', '/quiet', '/norestart' -Wait -PassThru
        # 1638 = newer version already there, 3010 = restart needed
        if ($p.ExitCode -notin 0, 1638, 3010) { throw "Setup ended with code $($p.ExitCode)" }
        Say 'Done' 'Green'
    } catch { $problems += "Visual C++ runtime: $_"; Say "$_" 'Red' }

    if ($isArm) {
        Step 'OBS for Arm (everyday use)'
        try {
            Install-Obs 'arm64' $ObsDir
            New-DesktopShortcut 'OBS' $ObsDir ''
            Say 'Done' 'Green'
        } catch { $problems += "OBS for Arm: $_"; Say "$_" 'Red' }
    }

    Step 'NDI Tools'
    try {
        Install-NdiTools
        Say 'Done' 'Green'
    } catch {
        $problems += "NDI Tools: $_ (get it by hand from https://ndi.video/tools/)"
        Say "$_" 'Red'
    }

    Step 'OBS with NDI'
    try {
        Install-Obs 'x64' $NdiDir
        $name = "distroav-$NdiPluginVersion-windows-x64-portable.zip"
        $zip  = Get-File "https://github.com/DistroAV/DistroAV/releases/download/$NdiPluginVersion/$name" $name $NdiPluginHash
        Expand-Into $zip $NdiDir

        # Portable mode keeps these settings separate, inside C:\OBS-NDI\config
        [void](New-Item -ItemType File -Force -Path (Join-Path $NdiDir 'portable_mode.txt'))
        $config = Join-Path $NdiDir 'config'
        [void](New-Item -ItemType Directory -Force -Path $config)
        & icacls.exe $config /grant '*S-1-5-32-545:(OI)(CI)M' | Out-Null
        if ($LASTEXITCODE -ne 0) { throw "Could not make $config writable" }
        New-DesktopShortcut 'OBS (NDI)' $NdiDir '--portable'

        # Lets NDI devices reach this copy of OBS, on Private networks only
        $rule = 'OBS (NDI) - private network'
        Get-NetFirewallRule -DisplayName $rule -ErrorAction SilentlyContinue | Remove-NetFirewallRule
        [void](New-NetFirewallRule -DisplayName $rule -Direction Inbound -Action Allow -Profile Private -Program (Join-Path $NdiDir 'bin\64bit\obs64.exe'))
        Say 'Done' 'Green'
    } catch { $problems += "OBS with NDI: $_"; Say "$_" 'Red' }

    Step 'Checks'
    $dll = Get-NdiRuntime
    if ($dll) { Say "NDI runtime found: $dll" 'Green' }
    else { $problems += 'The NDI runtime was not found, so NDI Source may be missing in OBS.' }
    if (Get-NetConnectionProfile -ErrorAction SilentlyContinue | Where-Object { $_.NetworkCategory -eq 'Public' }) {
        Say 'Your network is set to Public, which can hide NDI sources.' 'Yellow'
        Say 'If it is your own trusted network, set it to Private in Settings > Network.' 'Yellow'
    }
} catch {
    $problems += "$_"
} finally {
    Remove-Item -LiteralPath $Work -Recurse -Force -ErrorAction SilentlyContinue
}

Say ''
if ($problems.Count) {
    Say 'FINISHED WITH PROBLEMS:' 'Red'
    foreach ($item in $problems) { Say " - $item" 'Red' }
} else {
    Say 'ALL DONE. Restart the PC, then open "OBS (NDI)" from the desktop.' 'Green'
    Say 'Click + under Sources and look for "NDI Source".' 'Green'
}
Say "Log: $Log"
try { [void](Stop-Transcript) } catch { }
