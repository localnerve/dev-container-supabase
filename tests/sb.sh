#!/usr/bin/env bash
# Tests scripts/sb against a stub `supabase`, so no stack is needed.
set -euo pipefail

repo="$(cd "$(dirname "$0")/.." && pwd)"
sb="$repo/scripts/sb"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

mkdir -p "$work/bin" "$work/app/supabase" "$work/app/src/deep"
cat >"$work/bin/supabase" <<'EOF'
#!/usr/bin/env bash
echo "$*" >>"$SB_LOG"
[[ "$*" == "gen types" ]] && { [[ -n "${GEN_FAIL:-}" ]] && exit 1; echo "export type Database = {}"; }
exit 0
EOF
chmod +x "$work/bin/supabase"
export PATH="$work/bin:$PATH" SB_LOG="$work/log"

fail() { echo "FAIL: $*" >&2; exit 1; }
expect() { # expected-cli-args sb-args...
  local expected="$1"; shift
  : >"$SB_LOG"
  bash "$sb" "$@" >/dev/null 2>&1 </dev/null || fail "sb $* exited non-zero"
  [[ "$(cat "$SB_LOG")" == "$expected" ]] || fail "sb $* ran '$(cat "$SB_LOG")', expected '$expected'"
}

cd "$work/app/src/deep"
if bash "$sb" start >/dev/null 2>&1; then fail "sb start should fail outside a project"; fi

echo '{ "project_id": "app" }' >"$work/app/supabase/config.jsonc"
expect "start" start
expect "stop" stop
expect "status" status
expect "migration new add_users" new add_users
expect "migration up" up
expect "migration list" list
expect "db diff" diff
expect "db diff -f add_users" diff add_users
expect "test db" test
expect "gen types" types src/types.ts
grep -q Database "$work/app/src/types.ts" || fail "types file not written"

# A failed generation must leave existing types alone.
if GEN_FAIL=1 bash "$sb" types src/types.ts >/dev/null 2>&1; then fail "types should fail"; fi
grep -q Database "$work/app/src/types.ts" || fail "types file was clobbered"

# Destructive commands do nothing without a terminal to confirm.
: >"$SB_LOG"
if bash "$sb" reset >/dev/null 2>&1 </dev/null; then fail "reset should need confirmation"; fi
[[ ! -s "$SB_LOG" ]] || fail "reset ran the CLI without confirmation"

# Switch stops everything before starting the target.
mkdir -p "$work/other/supabase"
echo 'project_id = "other"' >"$work/other/supabase/config.toml"
expect "stop --all
--workdir $work/other start" switch "$work/other"

# sb must stay local-only.
if grep -nE '^[^#]*run supabase.*--(remote|linked)' "$sb"; then fail "sb passes --remote"; fi

# The starter's copies must match the originals.
for file in sb bash-functions.sh; do
  cmp -s "$repo/scripts/$file" "$repo/examples/basic-app/.devcontainer/$file" \
    || fail "examples/basic-app/.devcontainer/$file is out of date; run scripts/sync-example.sh"
done

echo "sb tests passed."
