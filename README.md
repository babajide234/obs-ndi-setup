# OBS + NDI Setup

One file that downloads, installs and sets up OBS Studio with NDI on Windows, including Windows on Arm PCs (NVIDIA RTX Spark, Snapdragon).

## Why it exists

The standard OBS installer is for Intel and AMD PCs, and the NDI plugin (DistroAV) has no Windows Arm build. On an Arm PC this script installs two copies of OBS:

| Copy | Location | Use |
| --- | --- | --- |
| Arm OBS | `C:\OBS` | Everyday recording and streaming |
| x64 OBS with the NDI plugin | `C:\OBS-NDI` | NDI, through Windows' emulation |

On an Intel or AMD PC it installs only `C:\OBS-NDI`, which runs natively there.

It also installs NDI Tools and the Microsoft Visual C++ runtime, adds desktop shortcuts, and adds a firewall rule for the NDI copy of OBS on Private networks.

## Usage

1. Copy `OBS-NDI-Setup.cmd` to the Windows PC and double-click it.
2. Approve the administrator prompt.
3. Accept the licence in the NDI Tools window.
4. Restart, open **OBS (NDI)**, click **+** under Sources and look for **NDI Source**.

Running it again is safe: program files are replaced and OBS settings are kept.

Log file: `C:\Users\Public\Documents\OBS-NDI-Setup.log`

## Updating versions

OBS and DistroAV are pinned near the top of the script. Change the version and its SHA-256 hash together. To get a hash:

```powershell
Get-FileHash .\OBS-Studio-33.0.3-Windows-arm64.zip
```

## Status

- Tested on Linux with the Windows commands simulated. Not yet run on a real Windows PC.
- The NDI plugin under Arm emulation is unconfirmed. Test it before a live event.
- The OBS virtual camera is not registered. Run `core\win-dshow\data\virtualcam-install.bat` in the OBS folder as administrator if you need it.

## Development

Keep `OBS-NDI-Setup.cmd` in ASCII with Windows (CRLF) line endings. `.gitattributes` enforces the line endings, because batch files can break without them.
