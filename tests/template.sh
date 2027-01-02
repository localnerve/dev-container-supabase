#!/usr/bin/env bash
# Tests scripts/template against a throwaway copy of the lab. Needs only Git.
set -euo pipefail

repo="$(cd "$(dirname "$0")/.." && pwd)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
export GIT_CONFIG_GLOBAL=/dev/null GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t

fail() { echo "FAIL: $*" >&2; exit 1; }
commit() { git -C "$1" add -A && git -C "$1" commit -qm "$2"; }
fails() { if "$@" >"$work/out" 2>&1; then fail "expected failure: $*"; fi; }

# A lab with one released version.
lab="$work/lab"
src="examples/basic-app/.devcontainer"
mkdir -p "$lab/scripts" "$lab/$src"
cp "$repo/scripts/template" "$lab/scripts/"
for file in Dockerfile sb bash-functions.sh devcontainer.json; do cp -p "$repo/$src/$file" "$lab/$src/"; done
git init -q "$lab"; commit "$lab" one; git -C "$lab" tag v1
template="$lab/scripts/template"

# new
app="$work/my app"; mkdir "$app"; git init -q "$app"; echo node_modules >"$app/.gitignore"
bash "$template" new "$app" >/dev/null
for file in Dockerfile sb bash-functions.sh devcontainer.json; do
  cmp -s "$lab/$src/$file" "$app/.devcontainer/$file" || fail "new did not copy $file"
done
grep -qx "version=v1" "$app/.devcontainer/template-version" || fail "no version stamp"
grep -qx ".devcontainer/.gitidentity" "$app/.gitignore" || fail ".gitidentity not ignored"
fails bash "$template" new "$app"
commit "$app" start

# Nothing to do yet.
bash "$template" diff "$app" >"$work/out" || fail "diff should succeed"
grep -q "Nothing to update" "$work/out" || fail "diff should be empty"
bash "$template" update "$app" >"$work/out"
grep -q "Already up to date" "$work/out" || fail "update should be a no-op"

# The project customizes its config; the lab changes a version and sb.
sed -i.bak 's/"forwardPorts": \[/"forwardPorts": [3000, /' "$app/.devcontainer/devcontainer.json"; rm "$app/.devcontainer/"*.bak
commit "$app" ports
sed -i.bak 's/"SUPABASE_VERSION": "[^"]*"/"SUPABASE_VERSION": "9.9.9"/' "$lab/$src/devcontainer.json"; rm "$lab/$src/"*.bak
echo "# changed" >>"$lab/$src/sb"
fails bash "$template" update "$app"
grep -q "uncommitted" "$work/out" || fail "an uncommitted template should be refused"
commit "$lab" two; git -C "$lab" tag v2

# diff reports without changing anything.
fails bash "$template" diff "$app"
grep -q '9.9.9' "$work/out" || fail "diff did not show the new version"
[[ -z "$(git -C "$app" status --porcelain)" ]] || fail "diff changed the project"

# update merges, keeping the project's port.
bash "$template" update "$app" >/dev/null
grep -q '9.9.9' "$app/.devcontainer/devcontainer.json" || fail "version not updated"
grep -q '\[3000, ' "$app/.devcontainer/devcontainer.json" || fail "project's port was lost"
grep -qx "# changed" "$app/.devcontainer/sb" || fail "sb not updated"
grep -qx "version=v2" "$app/.devcontainer/template-version" || fail "stamp not updated"

# A dirty project is refused.
fails bash "$template" update "$app"
commit "$app" updated

# Changes to template-owned files are protected, unless forced.
echo "# mine" >>"$app/.devcontainer/sb"; commit "$app" mine
echo "# three" >>"$lab/$src/Dockerfile"; commit "$lab" three
fails bash "$template" update "$app"
grep -q "its own changes to: sb" "$work/out" || fail "did not name the changed file"
[[ -z "$(git -C "$app" status --porcelain)" ]] || fail "a refused update changed the project"
bash "$template" update --force "$app" >/dev/null
if grep -q "# mine" "$app/.devcontainer/sb"; then fail "--force did not replace sb"; fi
commit "$app" forced

# The same line changed on both sides is a conflict, not a silent pick.
sed -i.bak 's/9\.9\.9/8.0.0/' "$app/.devcontainer/devcontainer.json"; rm "$app/.devcontainer/"*.bak; commit "$app" pin
sed -i.bak 's/9\.9\.9/10.0.0/' "$lab/$src/devcontainer.json"; rm "$lab/$src/"*.bak; commit "$lab" four
fails bash "$template" update "$app"
grep -q "CONFLICT" "$work/out" || fail "conflict not reported"
grep -q '<<<<<<< this project' "$app/.devcontainer/devcontainer.json" || fail "no conflict markers"

# A project copied by hand needs --from.
old="$work/old"; mkdir -p "$old/.devcontainer"; git init -q "$old"
for file in Dockerfile sb bash-functions.sh devcontainer.json; do git -C "$lab" show "v1:$src/$file" >"$old/.devcontainer/$file"; done
commit "$old" start
fails bash "$template" update "$old"
grep -q -- "--from" "$work/out" || fail "should suggest --from"
bash "$template" update --from v1 "$old" >"$work/out"
grep -q "rm .devcontainer/template-version" "$work/out" || fail "undo must remove a new stamp"
grep -q '10.0.0' "$old/.devcontainer/devcontainer.json" || fail "--from did not update"

echo "template tests passed."
