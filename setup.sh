#!/bin/bash
# Sets an installed WinApps up to use rustytsc: rustytsc itself, the translator, the icons and
# winapps.conf. It shows what it will change and asks before it does. Running it again is harmless.
#
#   ./setup.sh          for rustytsc
#   ./setup.sh --undo   back to FreeRDP (rustytsc stays installed)
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
conf=$HOME/.config/winapps/winapps.conf
backup=$conf.before-rustytsc
translator=$HOME/.local/bin/freerdp-rustytsc
releases=https://github.com/HLalumiere/rustytsc/releases
repositories=https://hlalumiere.github.io/rustytsc
needed=1.10.0
# As it is written in winapps.conf, which is a shell script: $HOME stays as it is.
# shellcheck disable=SC2016
command_line='FREERDP_COMMAND="$HOME/.local/bin/freerdp-rustytsc"'
pass_line='RDP_PASS=""'

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

die() { echo "setup.sh: $*" >&2; exit 1; }

confirm() {
    local answer=
    read -r -p "Go on? [y/N] " answer || true
    [[ $answer == [yY]* ]] || { echo "Nothing changed."; exit 0; }
}

# line KEY FILE: the last line that sets it, the one that counts.
line() { grep -aE "^[[:space:]]*(export[[:space:]]+)?$1=" "$2" | tail -n 1 || true; }

# value KEY FILE: what it is set to. WinApps runs this file in the same way.
value() { (set +eu; unset "$1"; . "$2" > /dev/null 2>&1; printf '%s' "${!1:-}"); }

# set_lines FREERDP_COMMAND-LINE RDP_PASS-LINE: puts both in winapps.conf, and leaves the rest.
set_lines() {
    COMMAND=$1 PASS=$2 LC_ALL=C awk '
        function put(key) { if (!done[key]++) print ENVIRON[key] }
        /^[[:space:]]*(export[[:space:]]+)?FREERDP_COMMAND=/ { put("COMMAND"); next }
        /^[[:space:]]*(export[[:space:]]+)?RDP_PASS=/ { put("PASS"); next }
        { print }
        END { put("COMMAND"); put("PASS") }' "$conf" > "$tmp/conf"
    bash -n "$tmp/conf" || die "winapps.conf would be broken, so it was left as it is"
    # Written into, not replaced: it may be a link, and it keeps its permissions.
    cat "$tmp/conf" > "$conf"
}

rustytsc_version() { rustytsc --version 2> /dev/null | grep -oE '[0-9]+(\.[0-9]+)+' | head -n 1 || true; }

rustytsc_ok() {
    local have
    have=$(rustytsc_version)
    [ -n "$have" ] && [ "$(printf '%s\n' "$needed" "$have" | sort -V | head -n 1)" = "$needed" ]
}

# The end of the package's file name for this system; empty where there is none.
package_suffix() {
    [ "$(uname -m)" = x86_64 ] || return 0
    (
        set +u
        . /etc/os-release
        # The code name also tells the systems made from Ubuntu or Debian.
        case ${UBUNTU_CODENAME:-${DEBIAN_CODENAME:-${VERSION_CODENAME:-$ID$VERSION_ID}}} in
            noble) echo "+ubuntu24.04_amd64.deb" ;;
            resolute) echo "+ubuntu26.04_amd64.deb" ;;
            trixie) echo "+debian13_amd64.deb" ;;
            *) [ "$ID" != fedora ] || echo ".fc$VERSION_ID.x86_64.rpm" ;;
        esac
    )
}

# Sets file to the latest release's package for this system.
find_package() {
    local suffix
    suffix=$(package_suffix)
    [ -n "$suffix" ] || die "install rustytsc $needed or later first, as a package: $releases"
    curl -fsSL -o "$tmp/SHA256SUMS" "$releases/latest/download/SHA256SUMS" || die "can't reach $releases"
    file=$(awk -v end="$suffix" '{ sub(/^\*/, "", $2) }
        substr($2, length($2) - length(end) + 1) == end { print $2; exit }' "$tmp/SHA256SUMS")
    [[ $file =~ ^rustytsc[A-Za-z0-9._+-]*$ ]] || die "the latest release has no package for this system: see $releases"
}

# Sets repo to rustytsc's package repository for the package in file, and repo_path to where the
# system keeps it.
find_repository() {
    repo_path=/etc/apt/sources.list.d/rustytsc.sources
    case $file in
        *+ubuntu24.04_*) repo=$repositories/apt/noble.sources ;;
        *+ubuntu26.04_*) repo=$repositories/apt/resolute.sources ;;
        *+debian13_*) repo=$repositories/apt/trixie.sources ;;
        *.rpm) repo=$repositories/rpm/rustytsc.repo repo_path=/etc/yum.repos.d/rustytsc.repo ;;
    esac
}

# From the repository: the system's updates then bring rustytsc's too.
install_from_repository() {
    # One that is there already may be the user's own version of it.
    if [ ! -e "$repo_path" ]; then
        curl -fsSL -o "$tmp/repository" "$repo" || die "can't reach $repo"
        sudo install -m 644 "$tmp/repository" "$repo_path"
    fi
    case $repo_path in
        *.sources)
            # (Another repository's trouble is no reason to stop.)
            sudo apt-get update || echo "Not every package list could be updated: going on."
            sudo apt-get install -y rustytsc || die "rustytsc couldn't be installed from $repo_path"
            ;;
        *.repo) sudo dnf install -y --refresh rustytsc || die "rustytsc couldn't be installed from $repo_path" ;;
    esac
    check_installed
}

check_installed() {
    hash -r
    rustytsc_ok || die "rustytsc was installed, but 'rustytsc --version' doesn't say $needed or later"
}

install_rustytsc() {
    echo "Downloading $file"
    curl -fL --progress-bar -o "$tmp/$file" "$releases/latest/download/$file" || die "the download failed"
    (cd "$tmp" && sha256sum --check --ignore-missing --strict SHA256SUMS) || die "the download is damaged, and wasn't installed"
    # apt reads the package as a user of its own.
    chmod 755 "$tmp"
    case $file in
        *.deb) sudo apt-get install -y "$tmp/$file" ;;
        *.rpm) sudo dnf install -y "$tmp/$file" ;;
    esac
    chmod 700 "$tmp"
    check_installed
}

check_closed() {
    ! pgrep -u "$UID" -x 'freerdp-rustyts|xfreerdp3?|wlfreerdp3?|sdl3?-freerdp3?' > /dev/null ||
        die "close the Windows programs first"
}

setup() {
    local plan=() file='' repo='' repo_path='' answer='' flags result keep='' app=() common

    [ "${XDG_SESSION_TYPE:-}" != x11 ] || die "rustytsc needs Wayland. On X11, stay with FreeRDP."
    command -v winapps > /dev/null || [ -x "$HOME/.local/bin/winapps" ] ||
        die "WinApps isn't installed. Set it up first: https://github.com/winapps-org/winapps"

    [ -n "${XDG_RUNTIME_DIR:-}" ] || die "XDG_RUNTIME_DIR isn't set: run this in your desktop session"

    # Check the two combinations WinApps actually launches. With "true" the
    # translator reports any higher minimum version before we install a client.
    common=$(value RDP_FLAGS "$conf")
    for flags in RDP_FLAGS_NON_WINDOWS RDP_FLAGS_WINDOWS; do
        app=()
        [[ $flags == RDP_FLAGS_WINDOWS ]] || app=(/app:program:check)
        # shellcheck disable=SC2046,SC2086 # WinApps splits them into words too.
        result=$(RUSTYTSC=true "$here/freerdp-rustytsc" /v:check $common $(value "$flags" "$conf") "${app[@]}" 2>&1) ||
            die "RDP_FLAGS or $flags in winapps.conf: ${result#freerdp-rustytsc: }"
        [[ $result != 1.12.0 ]] || needed=$result
    done

    if ! rustytsc_ok; then
        find_package
        find_repository
        if [ ! -e "$repo_path" ]; then
            echo "rustytsc isn't installed, or is older than $needed. It has a package repository: with that"
            echo "added, new versions come with your system's updates. Without it, only this version is installed."
            read -r -p "Add the repository? [y/N] " answer || true
            [[ $answer == [yY]* ]] || repo=''
        fi
        if [ -n "$repo" ]; then
            [ -e "$repo_path" ] || plan+=("add rustytsc's package repository: $repo, as $repo_path")
            plan+=("install rustytsc from its package repository (asks for your password, for sudo)")
        else
            plan+=("install $file from rustytsc's latest release (asks for your password, for sudo)")
        fi
    fi
    { [ ! -L "$translator" ] && [ -x "$translator" ] && cmp -s "$here/freerdp-rustytsc" "$translator"; } ||
        plan+=("put the translator in $translator")
    [ "$(value FREERDP_COMMAND "$conf")" = "$translator" ] || plan+=("winapps.conf: $command_line")
    [ -z "$(value RDP_PASS "$conf")" ] || plan+=("winapps.conf: $pass_line (rustytsc asks for the password, and can remember it)")
    # A password set since makes an earlier one out of date; without one, that may be the only
    # place that still has it.
    [ -e "$backup" ] && [ -z "$(value RDP_PASS "$conf")" ] || keep=1
    [ -z "$keep" ] || plan+=("keep winapps.conf as it is now in $backup, the password included")
    plan+=("name the windows in the Windows programs' launchers, for their icons (may ask for your password, for sudo)")

    echo "This will:"
    printf '  - %s\n' "${plan[@]}"
    confirm

    # winapps.conf comes last: if something fails before, WinApps works as it did.
    if [ -n "$repo" ]; then install_from_repository; elif [ -n "$file" ]; then install_rustytsc; fi
    mkdir -p "${translator%/*}"
    # An old link would otherwise be followed.
    rm -f "$translator"
    install -m 755 "$here/freerdp-rustytsc" "$translator"
    bash "$here/fix-icons.sh"
    [ -z "$keep" ] || install -m 600 "$conf" "$backup"
    set_lines "$command_line" "$pass_line"
    [ "$(value FREERDP_COMMAND "$conf")" = "$translator" ] && [ -z "$(value RDP_PASS "$conf")" ] ||
        die "winapps.conf doesn't give the values just written: look at FREERDP_COMMAND and RDP_PASS in it"
    echo "Done, with rustytsc $(rustytsc_version). Open a Windows program to try it."
}

# old KEY: the line that sets it as the backup does.
old() {
    local found
    found=$(line "$1" "$backup")
    # Not on a line of its own: written anew.
    [ -n "$found" ] || found=$1=$(printf '%q' "$(value "$1" "$backup")")
    printf '%s\n' "$found"
}

undo() {
    local command pass old_command
    [ -f "$backup" ] || die "$backup isn't there, so there is nothing to go back to"
    old_command=$(old FREERDP_COMMAND)
    command=$(value FREERDP_COMMAND "$backup")
    pass=$(value RDP_PASS "$backup")
    # Set up by hand before this script: WinApps finds FreeRDP by itself with nothing set.
    [[ $command != *freerdp-rustytsc* ]] || { old_command='FREERDP_COMMAND=""'; command=''; }

    echo "This will:"
    echo "  - put FREERDP_COMMAND and RDP_PASS in winapps.conf back as they were"
    echo "  - put the launchers back as they were (may ask for your password, for sudo)"
    echo "  - remove $translator and $backup"
    confirm

    set_lines "$old_command" "$(old RDP_PASS)"
    [ "$(value FREERDP_COMMAND "$conf")" = "$command" ] && [ "$(value RDP_PASS "$conf")" = "$pass" ] ||
        die "winapps.conf didn't come out as it was. The one from before is still in $backup"
    bash "$here/fix-icons.sh" --undo
    rm -f "$translator" "$backup"
    echo "Done. WinApps needs FreeRDP 3 installed; rustytsc is still installed too."
    [ -n "$pass" ] || [ -n "$(value RDP_ASKPASS "$conf")" ] ||
        echo "There was no password to put back: set RDP_PASS in winapps.conf, or FreeRDP can't log in."
}

case ${1:-} in '' | --undo) ;; *) echo "usage: setup.sh [--undo]" >&2; exit 2 ;; esac
[ "$UID" != 0 ] || die "run it as your own user, without sudo"
[ -f "$conf" ] || die "$conf isn't there. Set WinApps up first: https://github.com/winapps-org/winapps"
[ -w "$conf" ] || die "$conf can't be written to"
bash -n "$conf" || die "$conf has an error in it: correct it first"
check_closed
if [ "${1:-}" = --undo ]; then undo; else setup; fi
