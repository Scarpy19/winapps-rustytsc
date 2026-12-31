#!/bin/bash
# No connection, desktop notifications or changes to the user's settings.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export HOME=$tmp XDG_RUNTIME_DIR=$tmp REMOVABLE_MEDIA=$tmp/missing
export PATH=$tmp:$PATH RUSTYTSC=$tmp/client VERSION=1.14.1
stub() {
    printf '#!/bin/bash\nexit %s\n' "$2" > "$tmp/$1"
    chmod +x "$tmp/$1"
}
stub notify-send 0
cat > "$RUSTYTSC" <<'EOF'
#!/bin/bash
set -eu
if [[ $1 == --version ]]; then
    touch "$HOME/checked"
    echo "rustytsc $VERSION"
    exit
fi
printf '%s\n' "$@" > "$HOME/args"
tr -d '\r' < "${!#}" > "$HOME/settings"
if [[ -n ${SESSION_CHECK:-} ]]; then
    [[ $1 == --wait ]]
    shift
    "$SESSION_CHECK" --check "$@" > "$HOME/report"
fi
EOF
chmod +x "$RUSTYTSC"
run() {
    ./freerdp-rustytsc /v:example.invalid:3389 /u:test "$@"
    [[ ! -e $(tail -1 "$tmp/args") ]]
}
reject() {
    rm -f "$tmp/args"
    local rc=0
    ./freerdp-rustytsc /v:example.invalid "$@" 2>"$tmp/error" || rc=$?
    [[ $rc == 2 && ! -e $tmp/args && -s $tmp/error ]]
}
word='/app:program:WINWORD.EXE,hidef:on,name:Word,cmd:"C:\one, two.docx"'
VERSION=1.10.2 run "$word" /kbd:0 --remoteapp-restore=repeat
[[ ! -e $tmp/checked ]]
if grep -E 'rustytsc |^--plain-windows' "$tmp/settings" "$tmp/args"; then exit 1; fi
grep -Fxq -- '--app-args="C:\one, two.docx"' "$tmp/args"
grep -Fxq -- '--app=WINWORD.EXE' "$tmp/args"
grep -Fxq -- '--wait' "$tmp/args"

VERSION=1.12.0 run /kbd:layout:0x0000040A,unicode --plain-windows --remoteapp-restore=programs "$word"
grep -Fxq -- --plain-windows "$tmp/args"
grep -Fxq 'rustytsc keyboard layout:i:1034' "$tmp/settings"
grep -Fxq 'rustytsc local text:i:1' "$tmp/settings"
grep -Fxq 'rustytsc remoteapp restore:i:1' "$tmp/settings"
cp "$tmp/settings" "$tmp/word"
run /app:program:EXCEL.EXE /kbd:1033 /kbd:001034 --local-text --remoteapp-restore=programs --plain-windows
cmp "$tmp/word" "$tmp/settings"
run "$word" --remoteapp-restore=never
grep -Fxq 'rustytsc remoteapp restore:i:2' "$tmp/settings"

run /t:Windows /kbd:layout:1034 /kbd:unicode --plain-windows --remoteapp-restore=never
grep -Fxq -- --title=Windows "$tmp/args"
grep -Fxq 'rustytsc keyboard layout:i:1034' "$tmp/settings"
grep -Fxq 'rustytsc local text:i:1' "$tmp/settings"
if grep -E 'remoteapp restore|^--plain-windows' "$tmp/settings" "$tmp/args"; then exit 1; fi
for flag in /kbd: /kbd:layout: /kbd:0xg /kbd:0x80000000 /kbd:2147483648 /kbd:999999999999999999999 \
    /kbd:unicode, /kbd:1034,,unicode '/kbd:1+2' /kbd:unicode,remap --remoteapp-restore=all \
    $'/kbd:1034\nbad' /p:forbidden --unknown; do
    reject "$flag"
done
for flag in /kbd:1034 /kbd:unicode --plain-windows --remoteapp-restore=never; do
    VERSION=1.11.0 reject "$word" "$flag"
    grep -Fq '1.12.0' "$tmp/error"
done
VERSION=unknown reject /kbd:unicode
[[ $(RUSTYTSC=true ./freerdp-rustytsc /v:check "$word" --plain-windows) == 1.12.0 ]]
[[ -z $(RUSTYTSC=true ./freerdp-rustytsc /v:check --plain-windows) ]]

# Exercise setup's preflight with a fake installation and no network or sudo.
if (( UID != 0 )); then
    mkdir -p "$HOME/.config/winapps"
    conf=$HOME/.config/winapps/winapps.conf
    ln -s "$RUSTYTSC" "$tmp/rustytsc"
    stub winapps 0
    stub pgrep 1
    stub curl 1
    export XDG_SESSION_TYPE=wayland
    echo 'RDP_FLAGS="/cert:tofu"' > "$conf"
    VERSION=1.10.2 ./setup.sh <<< n > "$tmp/plan"
    grep -Fq 'Nothing changed.' "$tmp/plan"
    echo 'RDP_FLAGS_NON_WINDOWS="--plain-windows"' >> "$conf"
    if VERSION=1.10.2 ./setup.sh <<< n > "$tmp/plan" 2>&1; then exit 1; fi
    grep -Eq "can't reach|install rustytsc 1.12.0" "$tmp/plan"
    VERSION=1.14.1 ./setup.sh <<< n > "$tmp/plan"
    grep -Fq 'Nothing changed.' "$tmp/plan"
fi
echo "Translator tests passed"
