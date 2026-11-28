#!/usr/bin/env bash
set -eu

source "$(dirname "$0")/../scripts/bash-functions.sh"

git() {
  case "$*" in
    "ls-remote --exit-code origin HEAD")
      echo "GCM device sign-in prompt" >&2
      echo "remote HEAD"
      return "$git_status"
      ;;
    "rev-parse --abbrev-ref HEAD") echo main ;;
    "fetch --quiet")
      echo "GCM device sign-in prompt" >&2
      return "$git_status"
      ;;
    "rev-parse HEAD"|"rev-parse @{u}"|"merge-base HEAD @{u}") echo same-sha ;;
    *) echo "Unexpected git invocation: $*" >&2; return 1 ;;
  esac
}

git_status=0
output="$(git-check 2>&1)"
[[ "$output" == *"GCM device sign-in prompt"* ]]
[[ "$output" == *"Git can access the origin remote."* ]]
[[ "$output" != *"remote HEAD"* ]]

git_status=1
if output="$(git-check 2>&1)"; then
  echo "git-check should fail when the remote fails." >&2
  exit 1
fi
[[ "$output" == *"GCM device sign-in prompt"* ]]
[[ "$output" == *"Git could not access the origin remote."* ]]

git_status=0
output="$(git-check-remote 2>&1)"
[[ "$output" == *"GCM device sign-in prompt"* ]]
[[ "$output" == *"Up to date with remote."* ]]

git_status=1
if output="$(git-check-remote 2>&1)"; then
  echo "git-check-remote should fail when fetch fails." >&2
  exit 1
fi
[[ "$output" == *"GCM device sign-in prompt"* ]]
[[ "$output" != *"Up to date with remote."* ]]

echo "Git helper tests passed."
