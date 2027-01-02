# Authoritative docs: README.md (setup), scripts/setup.sh (bootstrap)
SHELL := /bin/bash
TESTS := $(sort $(wildcard scripts/*/*.test.sh))
ARGS ?=
NVIM ?= nvim
BENCH_FILE ?= $(HOME)/.cache/nvim-bench.log
COLORS_GEN := scripts/colors/generate.py

.PHONY: help test check check-colors check-secrets check-memory check-memory-layout memory-sync nvim-bench install wizard zd-ui colors

##@ Help
help: ## Show available targets
	@awk 'BEGIN {FS = ":.*##"} /^[a-zA-Z_-]+:.*##/ {printf "  %-16s %s\n", $$1, $$2}' $(MAKEFILE_LIST)

##@ Testing
test: ## Run dotfiles regression tests
	@printf '%s\0' $(TESTS) | xargs -0 -n1 -P4 sh -c 'printf "==> %s\n" "$$1"; "$$1"' _

##@ Verification
check: test check-colors check-secrets check-memory check-memory-layout ## Run all checks
	@git diff --check

check-memory-layout: ## Verify private memory is not a gitlink in public dotfiles
	@./scripts/opencode/memory-layout.sh

check-colors: ## Verify generated color configs match colors/zedro-dracula.toml
	@python3 $(COLORS_GEN) --check

check-secrets: ## Verify OpenCode credential hygiene and private memory split
	@./scripts/opencode/security-check.sh

check-memory: ## Audit staged changes in the private agent-memory repository
	@./scripts/opencode/memory-audit.sh

memory-sync: ## Sync the private agent-memory repository with origin/main
	@./scripts/opencode/memory-sync.sh

nvim-bench: ## Profile Neovim startup on a real Lua buffer
	@mkdir -p "$(dir $(BENCH_FILE))"
	@rm -f "$(BENCH_FILE)"
	@$(NVIM) --headless nvim/lua/zedro/core/options.lua --startuptime "$(BENCH_FILE)" -c 'qa!' 2>/dev/null
	@grep 'NVIM STARTED' "$(BENCH_FILE)"
	@sort -t' ' -k3 -nr "$(BENCH_FILE)" | head -10

##@ Interactive menus
wizard: ## Run the opt-in Zedros-Vault workflow wizard (ARGS='--list' etc.)
	@node scripts/opencode/vault-wizard.mjs $(ARGS)

zd-ui: ## Preview and switch status-bar icons, separators, and tmux presentation (ARGS='--list', etc.)
	@python3 scripts/zd-ui/zd-ui.py $(ARGS)

##@ Runtime & tooling
colors: ## Render generated color configs from colors/zedro-dracula.toml
	@python3 $(COLORS_GEN)

install: ## Create symlinks and OS-local config (ARGS=--dry-run to preview)
	@./scripts/setup.sh $(ARGS)
