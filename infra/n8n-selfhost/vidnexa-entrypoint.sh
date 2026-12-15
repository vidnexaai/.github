#!/bin/sh
set -eu
mkdir -p /home/node/.n8n
chown -R node:node /home/node/.n8n
exec su-exec node /docker-entrypoint.sh "$@"
