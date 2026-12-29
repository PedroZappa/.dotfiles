# Authoritative docs: README.md (setup), scripts/setup.sh (bootstrap)
SHELL := /bin/bash
TESTS := $(sort $(wildcard scripts/*/*.test.sh))
ARGS ?=
NVIM ?= nvim
BENCH_FILE ?= $(HOME)/.cache/nvim-bench.log

.PHONY: help test check check-secrets memory-sync nvim-bench install

##@ Help
help: ## Show available targets
	@awk 'BEGIN {FS = ":.*##"} /^[a-zA-Z_-]+:.*##/ {printf "  %-16s %s\n", $$1, $$2}' $(MAKEFILE_LIST)

##@ Testing
test: ## Run dotfiles regression tests
	@for t in $(TESTS); do echo "==> $$t"; "$$t" || exit 1; done

##@ Verification
check: test check-secrets ## Run all checks
	@git diff --check

check-secrets: ## Verify OpenCode credential hygiene and private memory split
	@./scripts/opencode/security-check.sh

memory-sync: ## Sync the private agent-memory repository with origin/main
	@./scripts/opencode/memory-sync.sh

nvim-bench: ## Profile Neovim startup on a real Lua buffer
	@mkdir -p "$(dir $(BENCH_FILE))"
	@rm -f "$(BENCH_FILE)"
	@$(NVIM) --headless nvim/lua/zedro/core/options.lua --startuptime "$(BENCH_FILE)" -c 'qa!' 2>/dev/null
	@grep 'NVIM STARTED' "$(BENCH_FILE)"
	@sort -t' ' -k3 -nr "$(BENCH_FILE)" | head -10

##@ Runtime & tooling
install: ## Create symlinks and OS-local config (ARGS=--dry-run to preview)
	@./scripts/setup.sh $(ARGS)
