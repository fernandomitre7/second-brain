# second-brain

Personal knowledge system: Obsidian vault + Apple integrations (Reminders, Calendar) + Claude Code skills.

## What this is

A set of Swift binaries and Claude Code skills that wire together:

- **Obsidian vault** on iCloud Drive — structured notes, projects, and tasks in Markdown
- **Apple Reminders** — task reminders linked to vault task files, synced bidirectionally
- **Apple Calendar** — event creation and reading via EventKit
- **Claude Code** — skills that invoke the binaries, so natural language like "remind me to X" or "what's on my calendar" triggers the full workflow

No AppleScript. No osascript. All Apple integrations use EventKit directly.

## Architecture

```
Claude Code (skills in ~/.claude/skills/)
    ↓
Swift binaries (~/.local/bin/)
    ↓
EventKit (direct API)
    ↓
Apple Reminders / Apple Calendar
```

A background daemon (`reminders-daemon`) subscribes to `EKEventStoreChangedNotification` and syncs completed reminders back to the vault automatically:

```
Reminder marked complete (Mac or iOS)
    ↓ iCloud sync
EKEventStoreChangedNotification
    ↓ 1s debounce
reminders-daemon
    ↓
Tasks/Active/<slug>.md → Tasks/Done/<slug>.md
Tasks MOC updated
```

## Requirements

- macOS 13+
- Xcode Command Line Tools: `xcode-select --install`
- `~/.local/bin` on your `$PATH` (add `export PATH="$HOME/.local/bin:$PATH"` to `~/.zprofile`)
- Claude Code with filesystem MCP connected to your vault

## Installation

```bash
git clone https://github.com/fernandomitre7/second-brain ~/code/second-brain
cd ~/code/second-brain
make install
```

`make install` will:
1. Compile all Swift binaries → `bin/` (local, gitignored)
2. Copy binaries to `~/.local/bin/`
3. Symlink `skills/*/` to `~/.claude/skills/` (backs up existing directories as `.bak`)
4. Install and load the reminders-sync LaunchAgent

## Vault path

The daemon expects the Obsidian vault at the default iCloud Drive location:

```
~/Library/Mobile Documents/com~apple~CloudDocs/claude/second-brain
```

## Binaries

| Binary | Purpose |
|---|---|
| `create-apple-reminder` | Create an Apple Reminder via EventKit, returns `x-apple-reminder://UUID` |
| `complete-apple-reminder` | Mark a reminder complete by UUID |
| `reminders-daemon` | Background daemon: watches for completed reminders → moves task files to Done, updates MOC |
| `create-calendar-event` | Create a Calendar event via EventKit, returns event UID |
| `read-calendar-events` | Read Calendar events by date range |

## Skills

Skills are Claude Code instruction files that tell Claude how to use the binaries and interact with the vault.

| Skill | Trigger phrases |
|---|---|
| `create-reminder` | "remind me to X", "create a reminder for X" |
| `complete-task` | "mark X as done", "complete task X" |
| `brain-calendar` | "add event to calendar", "what's on my calendar" |
| `brain-note` | "create a note about X", "save this as a note" |
| `brain-project` | "promote X to a project", "research X for project Y" |

## Vault structure

```
second-brain/
├── + Inbox/              ← capture anything, process later
├── Memory/
│   ├── Maps/             ← MOCs (navigational hubs)
│   └── Notes/            ← concepts, research, learning
├── Records/              ← health, documents, finances
├── Projects/
│   ├── Active/
│   ├── Simmering/
│   └── Complete/
├── Tasks/
│   ├── Active/
│   └── Done/
└── x Archive/
```

## Daemon log

```bash
tail -f ~/Library/Logs/reminders-sync.log
```

## Testing

```bash
make check   # structural checks — binaries on PATH, skills symlinked, daemon running, vault exists
make test    # integration test — creates a real reminder, verifies daemon syncs it to Tasks/Done/
```

`make check` has no side effects. `make test` creates a temporary Apple Reminder and task file and cleans both up on exit (pass or fail).

### Unit tests

The pure logic in `reminders-daemon.swift` — `TaskFile` frontmatter parsing, `MOCUpdater` string manipulation, date formatting — is a natural unit test target. This will be implemented when the project graduates to a proper Swift package (`second-brain-mcp`), where a test target can be added without restructuring the current single-file scripts.

## Other commands

```bash
make build      # compile only, no install
make clean      # remove bin/
make uninstall  # remove binaries, symlinks, and LaunchAgent
```

## Related

- [second-brain-mcp](https://github.com/fernandomitre7/second-brain-mcp) *(planned)* — evolution of this system as a Swift MCP server, compatible with Claude Desktop, Claude Code, and a future UI
