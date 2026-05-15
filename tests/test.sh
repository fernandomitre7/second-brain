#!/bin/bash
# Integration test: create reminder → complete it → verify daemon syncs to Tasks/Done/.
# Creates real Apple Reminder and vault files; cleans up on exit.
set -euo pipefail

VAULT="$HOME/Library/Mobile Documents/com~apple~CloudDocs/claude/second-brain"
TASKS_ACTIVE="$VAULT/Tasks/Active"
TASKS_DONE="$VAULT/Tasks/Done"
TASKS_MOC="$VAULT/Memory/Maps/Tasks MOC.md"
LOG="$HOME/Library/Logs/reminders-sync.log"
SYNC_TIMEOUT=15

SLUG="second-brain-test-$(date +%s)"
TASK_ACTIVE="$TASKS_ACTIVE/$SLUG.md"
TASK_DONE="$TASKS_DONE/$SLUG.md"
REMINDER_ID=""
PASS=0

pass() { echo "  ✓ $1"; PASS=$((PASS + 1)); }
fail() { echo "  ✗ $1"; exit 1; }

cleanup() {
    echo ""
    echo "Cleaning up..."
    rm -f "$TASK_ACTIVE" "$TASK_DONE"
    # Remove test entry from Tasks MOC if daemon wrote one
    if [ -f "$TASKS_MOC" ]; then
        grep -v "\[\[$SLUG\]\]" "$TASKS_MOC" > "$TASKS_MOC.tmp" \
            && mv "$TASKS_MOC.tmp" "$TASKS_MOC" \
            || rm -f "$TASKS_MOC.tmp"
    fi
    # Complete the reminder if the daemon didn't (e.g. on test failure)
    if [ -n "$REMINDER_ID" ]; then
        complete-apple-reminder --id "$REMINDER_ID" &>/dev/null || true
    fi
}
trap cleanup EXIT

echo "=== Integration test: reminder → daemon sync ==="
echo "  slug: $SLUG"
echo ""

# 1. Create task file
cat > "$TASK_ACTIVE" <<EOF
---
title: Second Brain Test
status: active
repeat: once
tags: [test]
---

Automated integration test — safe to delete.
EOF
pass "created task file in Tasks/Active/"

# 2. Create Apple Reminder
REMINDER_ID=$(create-apple-reminder --title "Second Brain Test" --slug "$SLUG" 2>/dev/null)
[ -n "$REMINDER_ID" ] || fail "create-apple-reminder returned empty ID"
pass "created Apple Reminder: $REMINDER_ID"

# 3. Inject reminder-id into task file (after tags: line)
awk -v id="$REMINDER_ID" '
    /^tags:/ { print; print "reminder-id: " id; print "reminder-url: " id; next }
    { print }
' "$TASK_ACTIVE" > "$TASK_ACTIVE.tmp" && mv "$TASK_ACTIVE.tmp" "$TASK_ACTIVE"
pass "injected reminder-id into task frontmatter"

# 4. Record log position so we can tail only the new output on failure
LOG_POS=$(wc -c < "$LOG" 2>/dev/null || echo 0)
LOG_TAIL_FROM=$((LOG_POS + 1))

# 5. Complete the reminder
complete-apple-reminder --id "$REMINDER_ID" &>/dev/null
REMINDER_ID=""  # disarm cleanup's fallback complete
pass "marked reminder complete via EventKit"

# 6. Poll for daemon sync
echo "  waiting for daemon sync (up to ${SYNC_TIMEOUT}s)..."
WAITED=0
while [ "$WAITED" -lt "$SYNC_TIMEOUT" ]; do
    [ -f "$TASK_DONE" ] && break
    sleep 1
    WAITED=$((WAITED + 1))
done

if [ ! -f "$TASK_DONE" ]; then
    echo ""
    echo "  daemon log since test start:"
    tail -c "+$LOG_TAIL_FROM" "$LOG" 2>/dev/null | sed 's/^/    /' || true
    fail "timeout after ${SYNC_TIMEOUT}s — file not found in Tasks/Done/"
fi
pass "daemon synced: moved to Tasks/Done/ in ${WAITED}s"

# 7. Verify frontmatter was updated correctly
status=$(grep "^status:" "$TASK_DONE" | awk '{print $2}')
[ "$status" = "done" ] || fail "expected status:done in Done file, got: $status"
pass "frontmatter: status=done"

completed=$(grep "^completed:" "$TASK_DONE" | awk '{print $2}')
[ -n "$completed" ] || fail "completed: field missing in Done file"
pass "frontmatter: completed=$completed"

echo ""
echo "All $PASS integration tests passed."
