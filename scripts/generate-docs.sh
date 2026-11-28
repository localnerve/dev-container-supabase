#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" &> /dev/null && pwd)
ROOT_DIR=$(cd "$SCRIPT_DIR/.." && pwd)

docker run --rm --network none \
  -v "$ROOT_DIR/docs":/data \
  --entrypoint /mmdc-wrapper \
  derlin/docker-compose-viz-mermaid \
  -i /data/architecture.mmd -o /data/architecture.svg

{
  printf '%s\n' '```mermaid'
  cat "$ROOT_DIR/docs/architecture.mmd"
  printf '%s\n' '```'
} > "$ROOT_DIR/docs/architecture.md"