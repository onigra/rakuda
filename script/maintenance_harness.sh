#!/usr/bin/env bash
# rakuda メンテナンスハーネス（step 1–4）。push / CI はオーケストレーター（Sting workflow 等）が担う。
set -euo pipefail

RAKUDA_ROOT="${RAKUDA_ROOT:-$HOME/src/github.com/onigra/rakuda}"
BLOG_ROOT="${BLOG_ROOT:-$HOME/src/github.com/onigra/onigra.github.io}"
WORKFLOW_FILE="$RAKUDA_ROOT/.github/workflows/main.yml"
HARNESS_BUILD_DEST=""
SKIP_RUBY_CHECK=0

log() { printf 'HARNESS %s\n' "$*"; }
fail() { log "FAIL $*"; exit 1; }

cleanup() {
  if [[ -n "$HARNESS_BUILD_DEST" && -d "$HARNESS_BUILD_DEST" ]]; then
    rm -rf "$HARNESS_BUILD_DEST"
  fi
}
trap cleanup EXIT

while [[ $# -gt 0 ]]; do
  case "$1" in
    --skip-ruby-check) SKIP_RUBY_CHECK=1 ;;
    --rakuda-root) RAKUDA_ROOT="$2"; WORKFLOW_FILE="$RAKUDA_ROOT/.github/workflows/main.yml"; shift ;;
    --blog-root) BLOG_ROOT="$2"; shift ;;
    -h|--help)
      cat <<'EOF'
Usage: maintenance_harness.sh [--skip-ruby-check] [--rakuda-root PATH] [--blog-root PATH]

Runs: (1) Ruby version check (optional skip) (2) bundle update (3) rake (4) onigra.github.io build.
EOF
      exit 0
      ;;
    *) fail "unknown arg: $1" ;;
  esac
  shift
done

[[ -d "$RAKUDA_ROOT" ]] || fail "rakuda not found: $RAKUDA_ROOT"
[[ -d "$BLOG_ROOT" ]] || fail "blog not found: $BLOG_ROOT"
[[ -f "$WORKFLOW_FILE" ]] || fail "workflow not found: $WORKFLOW_FILE"

current_ruby_version() {
  ruby -r yaml -e "
    j = YAML.load_file(ARGV[0])
    print j.dig('jobs', 'build', 'strategy', 'matrix', 'ruby', 0)
  " "$WORKFLOW_FILE"
}

run_with_project_ruby() {
  local ver
  ver="$(current_ruby_version)"
  if command -v mise >/dev/null 2>&1; then
    mise x "ruby@${ver}" -- "$@"
  else
    "$@"
  fi
}

step_ruby_check() {
  [[ "$SKIP_RUBY_CHECK" -eq 1 ]] && { log "SKIP ruby-version-check"; return 0; }

  local current series latest
  current="$(current_ruby_version)"
  series="${current%.*}"
  log "STEP 1 ruby-version-check current=${current}"

  if ! command -v mise >/dev/null 2>&1; then
    log "WARN mise not found; skipping remote ruby version check"
    return 0
  fi

  latest="$(mise ls-remote ruby 2>/dev/null | awk -v s="^${series}\\." '$0 ~ s { print }' | sort -V | tail -1 || true)"
  if [[ -z "$latest" ]]; then
    log "WARN could not list remote ruby versions for series ${series}"
    return 0
  fi

  if [[ "$latest" == "$current" ]]; then
    log "OK ruby=${current} (latest in ${series}.x)"
  else
    log "INFO newer-ruby-available current=${current} latest=${latest}"
    printf 'HARNESS_RUBY_BUMP_SUGGESTED=%s\n' "$latest"
  fi
}

step_bundle_update() {
  log "STEP 2 bundle-update"
  local lock_before lock_after
  lock_before="$(cksum "$RAKUDA_ROOT/Gemfile.lock" | awk '{print $1}')"
  (
    cd "$RAKUDA_ROOT"
    run_with_project_ruby bundle update
  )
  lock_after="$(cksum "$RAKUDA_ROOT/Gemfile.lock" | awk '{print $1}')"
  if [[ "$lock_before" != "$lock_after" ]]; then
    log "OK Gemfile.lock updated"
    echo "HARNESS_GEMFILE_LOCK_CHANGED=1"
  else
    log "OK Gemfile.lock unchanged"
    echo "HARNESS_GEMFILE_LOCK_CHANGED=0"
  fi
}

step_unit_tests() {
  log "STEP 3 unit-test (rake default)"
  (
    cd "$RAKUDA_ROOT"
    run_with_project_ruby bundle exec rake
  )
  log "OK unit-test"
}

step_integration_build() {
  log "STEP 4 integration-test (onigra.github.io build)"
  HARNESS_BUILD_DEST="$(mktemp -d "${TMPDIR:-/tmp}/rakuda-blog-build.XXXXXX")"
  (
    cd "$RAKUDA_ROOT"
    run_with_project_ruby bundle exec ruby exe/rkd build \
      --source "$BLOG_ROOT" \
      --destination "$HARNESS_BUILD_DEST"
  )
  local html_count
  html_count="$(find "$HARNESS_BUILD_DEST" -name '*.html' | wc -l | tr -d ' ')"
  [[ "$html_count" -gt 0 ]] || fail "integration build produced no HTML"
  log "OK integration-test html_files=${html_count}"
}

step_ruby_check
step_bundle_update
step_unit_tests
step_integration_build
log "DONE steps-1-4 passed (push and CI are not run by this script)"