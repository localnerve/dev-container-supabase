#!/usr/bin/env bash
# Copy the shared helpers into the starter's .devcontainer, which has to be
# self-contained. Edit the originals in scripts/, then run this.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
for file in sb bash-functions.sh; do
  cat "$root/scripts/$file" >"$root/examples/basic-app/.devcontainer/$file"
done
echo "Synced sb and bash-functions.sh to examples/basic-app/.devcontainer"
