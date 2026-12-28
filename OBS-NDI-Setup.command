#!/bin/bash
# ============================================================
#  OBS + NDI setup for macOS (Apple Silicon and Intel)
#
#  Installs OBS, the NDI runtime, NDI Tools and the DistroAV plugin.
#  Run it in Terminal:  bash OBS-NDI-Setup.command
#
#  Safe to run again: an existing OBS and its settings are kept.
#  To move to a newer version, change the version AND its hash.
#  Must work with the bash 3.2 that comes with macOS.
# ============================================================

OBS_VERSION='33.0.3'
OBS_HASH_APPLE='92212873b6f84c54285203cac3f846590ac00dfad76b312cf266100ff5edf0c8'
OBS_HASH_INTEL='45269723d1265563524cb3d635fe090a0b0e1104e3a2eb02ee5355bd16742903'
OBS_MINIMUM='31.1.1'   # oldest OBS that the plugin supports
PLUGIN_VERSION='6.2.2'
PLUGIN_HASH='fd95f2bd8b36b4792aed16627ab44a46a35d3c3da808719d0d897c16c6236e63'

# These links always give the latest version, so the signer is checked instead of a hash.
NDI_RUNTIME_URL='https://downloads.ndi.tv/SDK/NDI_SDK_Mac/libNDI_for_Mac.pkg'
NDI_TOOLS_URL='https://downloads.ndi.tv/Tools/NDIToolsInstaller.pkg'
NDI_TEAM='W8U66ET244'

OBS_APP='/Applications/OBS.app'
NDI_LIB='/usr/local/lib/libndi.dylib'
PLUGIN="$HOME/Library/Application Support/obs-studio/plugins/distroav.plugin"
LOG="$HOME/Library/Logs/OBS-NDI-Setup.log"

say()  { printf '%s\n' "$*"; }
step() { say ''; say "== $*"; }
fail() { say "ERROR: $*"; PROBLEMS+=("$*"); return 1; }

# get_file URL NAME [SHA256] - saves to $WORK/NAME
get_file() {
    say "Downloading $2"
    curl -fL --retry 3 --connect-timeout 30 --progress-bar -o "$WORK/$2" "$1" ||
        { fail "Download failed: $1"; return 1; }
    [ -z "$3" ] || check_hash "$WORK/$2" "$3"
}

check_hash() {
    [ "$(shasum -a 256 < "$1" | cut -d ' ' -f 1)" = "$2" ] ||
        fail "$(basename "$1") does not match its expected hash. It was not used."
}

# check_pkg FILE TEAM - valid, notarised, and signed by that Apple developer team
check_pkg() {
    local signature
    signature=$(pkgutil --check-signature "$1") && spctl --assess --type install "$1" ||
        { fail "$(basename "$1") has no valid signature. It was not opened."; return 1; }
    say "$signature" | grep -q "^ *1\. Developer ID Installer: .*($2)\$" ||
        fail "$(basename "$1") has an unexpected publisher. It was not opened."
}

# version_at_least HAVE WANT
version_at_least() {
    local have want i
    IFS=. read -r -a have <<< "${1%%[!0-9.]*}"
    IFS=. read -r -a want <<< "$2"
    for i in 0 1 2; do
        [ "$((10#${have[i]:-0}))" -gt "$((10#${want[i]:-0}))" ] && return 0
        [ "$((10#${have[i]:-0}))" -lt "$((10#${want[i]:-0}))" ] && return 1
    done
    return 0
}

install_obs() {
    local name hash version partial="${OBS_APP%.app}.partial-$$.app"
    if [ -e "$OBS_APP" ]; then
        version=$(defaults read "$OBS_APP/Contents/Info" CFBundleShortVersionString) ||
            { fail "Could not read the version of $OBS_APP"; return 1; }
        say "OBS $version is already installed, so it was kept."
        version_at_least "$version" "$OBS_MINIMUM" ||
            fail "OBS $version is too old for the NDI plugin. Update it in OBS (Check for Updates)."
        return
    fi

    if [ "$CHIP" = arm64 ]; then name=Apple hash=$OBS_HASH_APPLE; else name=Intel hash=$OBS_HASH_INTEL; fi
    name="OBS-Studio-$OBS_VERSION-macOS-$name.dmg"
    get_file "https://github.com/obsproject/obs-studio/releases/download/$OBS_VERSION/$name" "$name" "$hash" || return 1

    mkdir "$WORK/dmg"
    hdiutil attach -quiet -nobrowse -readonly -mountpoint "$WORK/dmg" "$WORK/$name" ||
        { fail "Could not open $name"; return 1; }
    codesign --verify --deep --strict "$WORK/dmg/OBS.app" && spctl --assess --type execute "$WORK/dmg/OBS.app" ||
        { fail 'OBS has no valid signature. It was not installed.'; return 1; }

    say "Copying to $OBS_APP"
    # Renamed only when complete, so a failed copy never looks installed.
    if ! { ditto "$WORK/dmg/OBS.app" "$partial" && mv "$partial" "$OBS_APP"; }; then
        rm -rf "$partial"
        fail 'Could not copy OBS to Applications. Use an administrator account.'
    fi
}

# install_ndi URL NAME RECEIPT - opens Apple's Installer, so the user can accept the licence
install_ndi() {
    get_file "$1" "$2" && check_pkg "$WORK/$2" "$NDI_TEAM" || return 1
    say 'The installer window is opening. Read the licence, click through it, then close it.'
    say 'Keep the suggested install location.'
    open -nW "$WORK/$2" || { fail "Could not open $2"; return 1; }
    pkgutil --pkg-info "$3" > /dev/null 2>&1 || fail "$2 was not installed. Run this script again."
}

install_plugin() {
    local name="distroav-$PLUGIN_VERSION-macos-universal.pkg"
    get_file "https://github.com/DistroAV/DistroAV/releases/download/$PLUGIN_VERSION/$name" "$name" "$PLUGIN_HASH" || return 1
    installer -pkg "$WORK/$name" -target CurrentUserHomeDirectory || fail 'The NDI plugin was not installed.'
}

check_install() {
    [ -d "$PLUGIN" ] || fail "The NDI plugin is missing from $PLUGIN"
    if [ ! -e "$NDI_LIB" ]; then
        fail "The NDI runtime is missing from $NDI_LIB, so NDI Source will not work."
    elif ! lipo "$NDI_LIB" -verify_arch "$CHIP"; then
        fail "The NDI runtime does not support this Mac ($CHIP)."
    else
        say "NDI runtime found: $NDI_LIB"
    fi
}

cleanup() {
    [ ! -d "$WORK/dmg/OBS.app" ] || hdiutil detach -quiet "$WORK/dmg" || hdiutil detach -quiet -force "$WORK/dmg"
    rm -rf "$WORK"
}

main() {
    PROBLEMS=()
    [ "$(uname)" = Darwin ] || { say 'This script is for macOS.'; exit 1; }
    [ "$(id -u)" -ne 0 ] || { say 'Run this without sudo. The plugin is installed for your own user.'; exit 1; }
    version_at_least "$(sw_vers -productVersion)" 13.0 || { say 'OBS needs macOS 13 or newer.'; exit 1; }

    WORK=$(mktemp -d) || exit 1
    trap cleanup EXIT
    trap 'exit 130' INT TERM
    mkdir -p "$HOME/Library/Logs"
    exec > >(tee "$LOG") 2>&1

    # uname reports x86_64 on Apple Silicon when run under Rosetta.
    CHIP=x86_64
    [ "$(sysctl -n hw.optional.arm64 2>/dev/null)" != 1 ] || CHIP=arm64
    say "Processor type: $CHIP"

    while pgrep -xq OBS; do
        say 'OBS is open. Close it, then press Enter to continue.'
        read -r || exit 1
    done

    step 'OBS';           install_obs
    step 'NDI runtime';   install_ndi "$NDI_RUNTIME_URL" NDI-Runtime.pkg com.newtek.libndi
    step 'NDI Tools';     install_ndi "$NDI_TOOLS_URL" NDI-Tools.pkg com.newtek.NDI-Tools
    step 'NDI plugin';    install_plugin
    step 'Checks';        check_install

    say ''
    say "Log: $LOG"
    if [ ${#PROBLEMS[@]} -gt 0 ]; then
        say 'FINISHED WITH PROBLEMS:'
        printf ' - %s\n' "${PROBLEMS[@]}"
        exit 1
    fi
    say 'ALL DONE. Open OBS and click Allow if macOS asks about your local network.'
    say 'Click + under Sources and look for "NDI Source".'
}

# Sourcing the file loads the functions without installing anything, for testing.
[ "${BASH_SOURCE[0]}" != "$0" ] || main
