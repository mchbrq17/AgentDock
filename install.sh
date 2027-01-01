#!/bin/sh
# Build the widget and start it at every login. "./install.sh uninstall" undoes it.
set -e
cd "$(dirname "$0")"
label=local.agentdock
plist="$HOME/Library/LaunchAgents/$label.plist"
bin="$HOME/.local/bin/AgentDock"
domain="gui/$(id -u)"

launchctl bootout "$domain/$label" 2>/dev/null || true
if [ "$1" = uninstall ]; then
    rm -f "$plist" "$bin"
    exit 0
fi

swift build -c release
mkdir -p "$(dirname "$bin")" "$(dirname "$plist")"
cp .build/release/AgentDock "$bin"
cat > "$plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key><string>$label</string>
    <key>ProgramArguments</key><array><string>$bin</string></array>
    <key>RunAtLoad</key><true/>
    <key>ProcessType</key><string>Interactive</string>
</dict>
</plist>
PLIST
# bootout finishes asynchronously, so retry briefly
for _ in 1 2 3 4 5; do
    launchctl bootstrap "$domain" "$plist" 2>/dev/null && exit 0
    sleep 1
done
launchctl bootstrap "$domain" "$plist"
