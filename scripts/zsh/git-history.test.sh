#!/usr/bin/env bash
# Regression checks for non-flattened merge history and branch-annotated glgg.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DOTFILES="$(cd "$SCRIPT_DIR/../.." && pwd)"
tmp="$(mktemp -d "${TMPDIR:-/tmp}/git-history-test.XXXXXX")"
trap 'rm -rf "$tmp"' EXIT

export GIT_CONFIG_GLOBAL="$DOTFILES/.gitconfig"
export GIT_AUTHOR_NAME=Test GIT_AUTHOR_EMAIL=test@example.com
export GIT_COMMITTER_NAME=Test GIT_COMMITTER_EMAIL=test@example.com

failures=0
check() {
  local label=$1 expr=$2
  if eval "$expr"; then
    printf 'PASS %s\n' "$label"
  else
    printf 'FAIL %s\n' "$label" >&2
    failures=$((failures + 1))
  fi
}

check 'global merges do not fast-forward' '[[ "$(git config --get merge.ff)" == false ]]'
check 'global pulls are fast-forward only' '[[ "$(git config --get pull.ff)" == only ]]'

alias_def="$(grep -E '^alias glgg=' "$DOTFILES/.zshrc" || true)"
for flag in --graph --all --decorate --parents; do
  check "zsh glgg includes $flag" '[[ "$alias_def" == *"$flag"* ]]'
done
nushell_alias="$(grep -E '^alias glgg =' "$DOTFILES/nushell/config.nu" || true)"
for flag in --graph --all --decorate --parents; do
  check "nushell glgg includes $flag" '[[ "$nushell_alias" == *"$flag"* ]]'
done

git init -q -b main "$tmp/repo"
cd "$tmp/repo"
echo base > base.txt
git add base.txt
git commit -qm 'base commit'

git checkout -qb feature
echo feature > feature.txt
git add feature.txt
git commit -qm 'feature commit'

git checkout -q main
git merge -q --no-edit feature
check 'fast-forwardable merge still creates a two-parent commit' \
  '[[ $(git rev-list --parents -n1 HEAD | wc -w | tr -d " ") -eq 3 ]]'

mkdir -p "$tmp/zdotdir"
printf '%s\n' "$alias_def" > "$tmp/zdotdir/.zshrc"
glgg_out="$(ZDOTDIR="$tmp/zdotdir" zsh -i -c "cd '$tmp/repo'; glgg")"
check 'glgg graph shows both branch labels' \
  '[[ "$glgg_out" == *"HEAD -> main"* && "$glgg_out" == *"feature"* && "$glgg_out" == *"*"* ]]'
check 'glgg shows the merge commit message' \
  '[[ "$glgg_out" == *"Merge branch '\''feature'\''"* ]]'

printf '%s\n' "$glgg_out" > "$tmp/glgg.out"
check 'glgg prints parent hashes' \
  'grep -qE "^\\* +[0-9a-f]{7} [0-9a-f]{7} [0-9a-f]{7} " "$tmp/glgg.out"'

# Pulling upstream commits must fast-forward without creating a merge commit,
# even while merge.ff=false keeps explicit branch merges two-parent.
git clone -q "$tmp/repo" "$tmp/clone"
git -C "$tmp/repo" commit -q --allow-empty -m 'upstream commit'
(cd "$tmp/clone" && GIT_EDITOR=false git pull -q)
check 'pull fast-forwards to upstream' \
  '[[ "$(git -C "$tmp/clone" rev-parse HEAD)" == "$(git -C "$tmp/repo" rev-parse HEAD)" ]]'
check 'pull does not create a two-parent commit' \
  '[[ $(git -C "$tmp/clone" rev-list --parents -n1 HEAD | wc -w | tr -d " ") -eq 2 ]]'

git -C "$tmp/clone" commit -q --allow-empty -m 'local commit'
git -C "$tmp/repo" commit -q --allow-empty -m 'another upstream commit'
check 'diverged pull refuses instead of creating a merge commit' \
  '! (cd "$tmp/clone" && GIT_EDITOR=false git pull -q 2>/dev/null)'

if (( failures > 0 )); then
  printf '%d check(s) failed\n' "$failures" >&2
  exit 1
fi
