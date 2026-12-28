# OBS + NDI Setup

One file per system that downloads, installs and sets up OBS Studio with NDI:

- **Windows:** `OBS-NDI-Setup.cmd`, including Windows on Arm PCs (NVIDIA RTX Spark, Snapdragon)
- **macOS 13 or newer:** `OBS-NDI-Setup.command`, for Apple Silicon and Intel

## Why it exists

### Windows

The standard OBS installer is for Intel and AMD PCs, and the NDI plugin (DistroAV) has no Windows Arm build. On an Arm PC this script installs two copies of OBS:

| Copy | Location | Use |
| --- | --- | --- |
| Arm OBS | `C:\OBS` | Everyday recording and streaming |
| x64 OBS with the NDI plugin | `C:\OBS-NDI` | NDI, through Windows' emulation |

On an Intel or AMD PC it installs only `C:\OBS-NDI`, which runs natively there.

It also installs NDI Tools and the Microsoft Visual C++ runtime, adds desktop shortcuts, and adds a firewall rule for the NDI copy of OBS on Private networks.

### macOS

The NDI plugin runs natively on both kinds of Mac, so one copy of OBS is enough. The script installs:

- OBS in `/Applications`. If OBS is already there, it is kept as it is.
- The NDI runtime, which the plugin needs and NDI Tools does not include
- NDI Tools
- The NDI plugin (DistroAV), for the current user only

## Usage

### Windows

1. Copy `OBS-NDI-Setup.cmd` to the Windows PC and double-click it.
2. Approve the administrator prompt.
3. Accept the licence in the NDI Tools window.
4. Restart, open **OBS (NDI)**, click **+** under Sources and look for **NDI Source**.

Running it again is safe: program files are replaced and OBS settings are kept.

Log file: `C:\Users\Public\Documents\OBS-NDI-Setup.log`

### macOS

1. Copy `OBS-NDI-Setup.command` to the Mac's Downloads folder.
2. Open Terminal and run the line below. Do not use `sudo`. Double-clicking a downloaded copy may be blocked, because the script is not signed.

   ```bash
   bash ~/Downloads/OBS-NDI-Setup.command
   ```

3. Two NDI installers open, one after the other. In each, accept the licence, keep the suggested location, enter your password, then close the installer.
4. Open **OBS**. Click **Allow** if macOS asks about devices on your local network or incoming connections. Without this, NDI sources may not appear.
5. Click **+** under Sources and look for **NDI Source**.

Running it again is safe: OBS and its settings are kept, and the NDI parts are installed again.

Log file: `~/Library/Logs/OBS-NDI-Setup.log`

## Updating versions

OBS and DistroAV are pinned near the top of each script. Change the version and its SHA-256 hash together. To get a hash on Windows:

```powershell
Get-FileHash .\OBS-Studio-33.0.3-Windows-arm64.zip
```

On a Mac, where OBS has one hash for Apple Silicon and one for Intel:

```bash
shasum -a 256 OBS-Studio-33.0.3-macOS-Apple.dmg
```

On a Mac this only affects new installs. An existing OBS updates itself.

## Status

### Windows

- Tested on Linux with the Windows commands simulated. Not yet run on a real Windows PC.
- The NDI plugin under Arm emulation is unconfirmed. Test it before a live event.
- The OBS virtual camera is not registered. Run `core\win-dshow\data\virtualcam-install.bat` in the OBS folder as administrator if you need it.

### macOS

- Run on an Apple Silicon Mac that already had OBS 33.0.3. The NDI parts installed, and the OBS log shows the plugin loaded with full NDI features.
- The step that installs OBS itself was tested with both the Apple Silicon and Intel downloads, copying to a test folder instead of `/Applications`.
- Receiving video from a real NDI source is not tested yet. Test it before a live event.
- Not run on an Intel Mac.

## Development

Keep `OBS-NDI-Setup.cmd` in ASCII with Windows (CRLF) line endings. `.gitattributes` enforces the line endings, because batch files can break without them. `OBS-NDI-Setup.command` needs LF line endings and must work with bash 3.2, the version macOS includes.
