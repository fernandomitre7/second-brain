#!/bin/bash
# Structural checks — no side effects, safe to run anytime.
set -euo pipefail

VAULT="$HOME/Library/Mobile Documents/com~apple~CloudDocs/claude/second-brain"
SKILLS_DIR="$HOME/.claude/skills"
PASS=0
FAIL=0

pass() { echo "  ✓ $1"; PASS=$((PASS + 1)); }
fail() { echo "  ✗ $1"; FAIL=$((FAIL + 1)); }

echo "=== Binaries ==="
for bin in create-apple-reminder complete-apple-reminder reminders-daemon \
           create-calendar-event read-calendar-events; do
    if command -v "$bin" &>/dev/null; then
        pass "$bin on PATH ($(command -v "$bin"))"
    else
        fail "$bin not found — run: make install"
    fi
done

echo ""
echo "=== Skills ==="
for skill in create-reminder brain-calendar brain-note brain-project complete-task; do
    target="$SKILLS_DIR/$skill"
    if [ -L "$target" ]; then
        pass "$skill → $(readlink "$target")"
    elif [ -d "$target" ]; then
        fail "$skill is a plain directory, not a symlink — run: make install"
    else
        fail "$skill missing — run: make install"
    fi
done

echo ""
echo "=== Daemon ==="
pid=$(launchctl list | grep "com.mitre.second-brain.reminders-sync" | awk '{print $1}')
if [ -n "$pid" ] && [ "$pid" != "-" ]; then
    pass "running (PID $pid)"
else
    fail "not running — run: launchctl load ~/Library/LaunchAgents/com.mitre.second-brain.reminders-sync.plist"
fi

echo ""
echo "=== Vault ==="
if [ -d "$VAULT" ]; then
    pass "vault exists"
else
    fail "vault not found: $VAULT"
fi
for dir in "Tasks/Active" "Tasks/Done" "Memory/Maps"; do
    if [ -d "$VAULT/$dir" ]; then
        pass "$dir"
    else
        fail "$dir missing"
    fi
done

echo ""
echo "=== Functional ==="
today=$(date +%Y-%m-%d)
if read-calendar-events --start "$today" --end "$today" &>/dev/null; then
    pass "read-calendar-events exits 0"
else
    fail "read-calendar-events failed — check Calendar permission in System Settings"
fi

echo ""
if [ "$FAIL" -eq 0 ]; then
    echo "All $PASS checks passed."
else
    echo "$FAIL/$((PASS + FAIL)) checks failed."
    exit 1
fi
