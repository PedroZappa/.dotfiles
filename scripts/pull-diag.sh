#!/usr/bin/env bash
# Diagnose why `git pull` fails in ~/.dotfiles on another host.
# Refreshes remote-tracking refs with `git fetch` but never modifies the
# working tree, index, or local branch.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

section() { printf '\n=== %s ===\n' "$*"; }

section 'status'
git status -sb

section 'remotes'
git remote -v

git fetch origin --prune

section 'graph'
git log --graph --oneline --decorate --all -15

branch="$(git branch --show-current)"
upstream="$(git rev-parse --abbrev-ref --symbolic-full-name '@{upstream}' 2>/dev/null || printf 'origin/main')"
section "divergence on ${branch} (< local only, > upstream only)"
git log --oneline --left-right "${branch}...${upstream}" || true

section 'pull/merge/submodule config'
for key in pull.ff pull.rebase merge.ff submodule.recurse rebase.autoStash; do
  printf '%-22s ' "$key"
  git config --show-origin --get "$key" 2>/dev/null || printf '(unset)\n'
done

section 'submodules'
git submodule status
for sub in scripts/zemoji scripts/env/zEnv_projects; do
  if [[ -e "$sub/.git" ]]; then
    printf -- '--- %s ---\n' "$sub"
    git -C "$sub" status --short --branch
  else
    printf -- '--- %s (not initialized) ---\n' "$sub"
  fi
done

section 'interpretation'
cat <<'EOF'
- "Not possible to fast-forward" with < commits: local branch has commits
  upstream lacks, and pull.ff=only refuses to merge. Inspect them, then
  rebase/push intentionally or reset --hard to upstream after confirming.
- "local changes would be overwritten": stash or commit host-local edits
  (zd-ui choices, .tmux.conf, generated color configs) before pulling.
- Submodule errors: resolve inside scripts/zemoji or scripts/env/zEnv_projects;
  submodule.recurse=true makes git pull recurse into them.
EOF
