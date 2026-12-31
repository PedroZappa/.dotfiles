#!/usr/bin/env bash
# Deterministic specs for the opt-in Zedros-Vault wizard.
# No Obsidian launch, TTY, or vault mutation.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
NO_COLOR=1 VAULTWIZARD_FAIL=0 node "$SCRIPT_DIR/vault-wizard.test.mjs"
