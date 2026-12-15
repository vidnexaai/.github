#!/bin/sh
set -eu

mkdir -p /home/node/.n8n
chown -R node:node /home/node/.n8n

SEED_MARKER="/home/node/.n8n/.vidnexa_workflows_seed_v2"
SEED_FILE="/opt/vidnexa-seed/workflows.json"

if [ -f "$SEED_FILE" ] && [ ! -f "$SEED_MARKER" ]; then
  echo "Importing VidNexa workflow seed..."
  if su-exec node n8n import:workflow --input="$SEED_FILE"; then
    touch "$SEED_MARKER"
    chown node:node "$SEED_MARKER"
    echo "VidNexa workflow seed imported."
  else
    echo "VidNexa workflow seed import failed; will retry on next restart." >&2
  fi
fi

exec su-exec node /docker-entrypoint.sh "$@"
