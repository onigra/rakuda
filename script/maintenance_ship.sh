#!/usr/bin/env bash
# rakuda メンテナンス step 5–6: 変更があれば commit / push し CI を待つ。
set -euo pipefail

RAKUDA_ROOT="${RAKUDA_ROOT:-$HOME/src/github.com/onigra/rakuda}"
BRANCH="${BRANCH:-main}"
GITHUB_REPO="${GITHUB_REPO:-onigra/rakuda}"

log() { printf 'SHIP %s\n' "$*"; }
fail() { log "FAIL $*"; exit 1; }

[[ -d "$RAKUDA_ROOT/.git" ]] || fail "not a git repo: $RAKUDA_ROOT"

cd "$RAKUDA_ROOT"

if [[ -z "$(git status --porcelain)" ]]; then
  log "no_changes"
  exit 0
fi

git status --short
git add -u
if git diff --cached --quiet; then
  log "no_staged_changes (untracked only?)"
  exit 1
fi

MSG="${COMMIT_MESSAGE:-bundle update などメンテナンス変更}"
git commit -m "$MSG"
SHA="$(git rev-parse --short HEAD)"
log "pushed_commit=${SHA}"

git push origin "HEAD:${BRANCH}"

run_id="$(gh run list --repo "$GITHUB_REPO" --branch "$BRANCH" --limit 1 --json databaseId --jq '.[0].databaseId')"
[[ -n "$run_id" && "$run_id" != "null" ]] || fail "could not find CI run for push"

log "watching_run=${run_id}"
gh run watch "$run_id" --repo "$GITHUB_REPO" --exit-status
log "CI success run=${run_id} sha=${SHA}"