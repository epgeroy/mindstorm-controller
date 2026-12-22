#!/usr/bin/env bash
# Exercise the real QML entry point without a desktop, Bluetooth or a live session.
set -euo pipefail

script=$(realpath -- "$0")
cd -- "${script%/*}/.."
tmp=$(mktemp -d "${TMPDIR:-/tmp}/mindlink.XXXXXXXX")
trap 'rm -rf -- "$tmp"' EXIT

# Resolve version-manager shims before isolating the app's settings.
node_bin=$(node -p process.execPath)
ln -s "$node_bin" "$tmp/node"
cat > "$tmp/busctl" <<'EOF'
#!/bin/sh
case "$*" in
    *GetManagedObjects)
        printf '%s\n' '{"data":[{}]}'
        touch "$XDG_RUNTIME_DIR/inventory-read"
        ;;
    *) exit 1 ;;
esac
EOF
ln -s /usr/bin/false "$tmp/bluetoothctl"
chmod +x "$tmp/busctl"
export PATH="$tmp:$PATH"
export HOME="$tmp" XDG_RUNTIME_DIR="$tmp" XDG_CONFIG_HOME="$tmp/config"
export XDG_DATA_HOME="$tmp/data" XDG_STATE_HOME="$tmp/state" XDG_CACHE_HOME="$tmp/cache"
export DBUS_SESSION_BUS_ADDRESS="unix:path=$tmp/no-bus" DBUS_SYSTEM_BUS_ADDRESS="unix:path=$tmp/no-bus"
unset DISPLAY WAYLAND_DISPLAY
export QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software NO_COLOR=1

# A healthy window stays open until timeout. Binding errors can still occur
# after Quickshell reports a successful load.
log="$tmp/startup.log"
status=0
timeout -k 2s 3s qs -p "$PWD/ui/shell.qml" >"$log" 2>&1 || status=$?
if [[ $status != 124 ]] || ! grep -Fq 'Configuration Loaded' "$log" ||
    grep -Eq '^[[:space:]]*(ERROR|FATAL|CRIT|WARN.*(\.qml|QML|qml:|Error:|[Bb]inding loop))' "$log"; then
    cat "$log" >&2
    printf 'Mindlink UI failed to stay open with a clean QML log (status %s).\n' "$status" >&2
    exit 1
fi
if [[ ! -f $tmp/inventory-read ]]; then
    cat "$log" >&2
    printf 'Mindlink backend did not request the simulated Bluetooth inventory.\n' >&2
    exit 1
fi
printf 'Mindlink UI loaded offscreen without QML errors; backend requested Bluetooth inventory.\n'
