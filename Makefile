SHELL := /bin/bash
BIN_DIR        := $(HOME)/.local/bin
BUILD_DIR      := bin
SKILLS_DIR     := $(HOME)/.claude/skills
LAUNCH_AGENTS  := $(HOME)/Library/LaunchAgents
PLIST_LABEL    := com.mitre.second-brain.reminders-sync
PLIST_DEST     := $(LAUNCH_AGENTS)/$(PLIST_LABEL).plist
LOG_PATH       := $(HOME)/Library/Logs/reminders-sync.log

SOURCES := create-apple-reminder complete-apple-reminder reminders-daemon \
           create-calendar-event read-calendar-events
TARGETS := $(addprefix $(BUILD_DIR)/, $(SOURCES))

SWIFT_FLAGS := -framework EventKit -framework Foundation

.PHONY: all build install uninstall clean check test

all: build

$(BUILD_DIR):
	mkdir -p $@

$(BUILD_DIR)/create-apple-reminder: scripts/create-apple-reminder.swift | $(BUILD_DIR)
	swiftc $< -o $@ $(SWIFT_FLAGS)

$(BUILD_DIR)/complete-apple-reminder: scripts/complete-apple-reminder.swift | $(BUILD_DIR)
	swiftc $< -o $@ $(SWIFT_FLAGS)

$(BUILD_DIR)/reminders-daemon: scripts/reminders-daemon.swift | $(BUILD_DIR)
	swiftc $< -o $@ $(SWIFT_FLAGS)

$(BUILD_DIR)/create-calendar-event: scripts/create-calendar-event.swift | $(BUILD_DIR)
	swiftc $< -o $@ $(SWIFT_FLAGS)

$(BUILD_DIR)/read-calendar-events: scripts/read-calendar-events.swift | $(BUILD_DIR)
	swiftc $< -o $@ $(SWIFT_FLAGS)

build: $(TARGETS)

install: build
	@echo "→ Installing binaries to $(BIN_DIR)"
	@mkdir -p $(BIN_DIR)
	@cp $(TARGETS) $(BIN_DIR)/
	@echo "→ Symlinking skills to $(SKILLS_DIR)"
	@mkdir -p $(SKILLS_DIR)
	@for skill in skills/*/; do \
		name=$$(basename $$skill); \
		target=$(SKILLS_DIR)/$$name; \
		if [ -d "$$target" ] && [ ! -L "$$target" ]; then \
			echo "  backing up $$target → $$target.bak"; \
			mv "$$target" "$$target.bak"; \
		fi; \
		ln -sf "$$(pwd)/$$skill" "$$target"; \
		echo "  linked: $$target → $$(pwd)/$$skill"; \
	done
	@echo "→ Installing LaunchAgent"
	@-launchctl unload $(PLIST_DEST) 2>/dev/null; true
	@sed -e 's|{{BINARY_PATH}}|$(BIN_DIR)/reminders-daemon|g' \
	     -e 's|{{LOG_PATH}}|$(LOG_PATH)|g' \
	     launchagents/$(PLIST_LABEL).plist.template > $(PLIST_DEST)
	@launchctl load $(PLIST_DEST)
	@echo "→ Done. Daemon loaded."

uninstall:
	@echo "→ Unloading daemon"
	@-launchctl unload $(PLIST_DEST) 2>/dev/null; true
	@rm -f $(PLIST_DEST)
	@echo "→ Removing binaries"
	@for bin in $(SOURCES); do rm -f $(BIN_DIR)/$$bin; done
	@echo "→ Removing skill symlinks"
	@for skill in skills/*/; do \
		name=$$(basename $$skill); \
		rm -f $(SKILLS_DIR)/$$name; \
	done
	@echo "→ Done"

clean:
	rm -rf $(BUILD_DIR)

# Structural checks — no side effects, safe to run anytime
check:
	@bash tests/check.sh

# Integration test — creates a real reminder and task file, cleans up on exit
test:
	@bash tests/test.sh
