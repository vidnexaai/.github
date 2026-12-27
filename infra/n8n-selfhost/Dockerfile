FROM alpine:3.22 AS helper
RUN apk add --no-cache su-exec

FROM n8nio/n8n:3.6.8
USER root

# Bound simultaneous editor file streams during startup on the 512 MB service.
# Only patch the known release and fail the build if the code shape differs.
RUN node <<'PATCH'
const fs = require("node:fs");
const base = "/usr/local/lib/node_modules/n8n";
const file = base + "/dist/commands/start.js";
if (require(base + "/package.json").version !== "3.6.8") throw Error("Unexpected n8n release");
const original = fs.readFileSync(file, "utf8");
const statement = /await\s+Promise\.all\(\[\s*compileFile\((["'])index\.html\1\),\s*\.\.\.files\.map\(compileFile\),?\s*\]\);/g;
if ((original.match(statement) || []).length !== 1) throw Error("Unexpected asset compilation code");
const replacement = [
  'await compileFile("index.html");',
  'for (let offset = 0; offset < files.length; offset += 8) {',
  '  await Promise.all(files.slice(offset, offset + 8).map(compileFile));',
  '}',
  'console.info("Editor assets ready in batches of eight");',
].join("\n");
fs.writeFileSync(file, original.replace(statement, replacement));
PATCH
RUN node --check /usr/local/lib/node_modules/n8n/dist/commands/start.js

COPY --from=helper /sbin/su-exec /sbin/su-exec
COPY vidnexa-entrypoint.sh /usr/local/bin/vidnexa-entrypoint.sh
# Use the existing mounted data only. No seed import in this test image.
RUN chmod 0755 /usr/local/bin/vidnexa-entrypoint.sh
# Use the matching n8n launcher to start JS only when a task arrives.
COPY --from=n8nio/runners:3.6.8 /usr/local/bin/task-runner-launcher /usr/local/bin/
COPY --from=n8nio/runners:3.6.8 /etc/n8n-task-runners.json /etc/n8n-task-runners.json
RUN mkdir -p /home/runner && chown 65532:65532 /home/runner
RUN node <<'CONFIG'
const fs = require('fs');
const path = '/etc/n8n-task-runners.json';
const config = JSON.parse(fs.readFileSync(path));
const js = config['task-runners'].find(t => t['runner-type'] === 'javascript');
const entry = require.resolve('@n8n/task-runner/start', {paths:['/usr/local/lib/node_modules/n8n']});
const i = js.args.findIndex(x=>x.endsWith('/start.js'));
if (i < 0) throw Error('Unknown JS runner configuration');
js.args[i] = entry;
js.command = process.execPath;
js['env-overrides'].N8N_RUNNERS_HEALTH_CHECK_SERVER_HOST = '127.0.0.1';
js['env-overrides'].NODE_FUNCTION_ALLOW_BUILTIN = '';
js['env-overrides'].NODE_FUNCTION_ALLOW_EXTERNAL = '';
config['task-runners'] = [js];
fs.writeFileSync(path, JSON.stringify(config));
CONFIG
RUN cat > /usr/local/bin/low-memory.sh <<'SCRIPT'
#!/bin/sh
set -eu
if [ "$1" != start ]; then exec /usr/local/bin/vidnexa-entrypoint.sh "$@"; fi
# Skip remote editor catalog and release polling. Keep installed nodes available.
export N8N_VERIFIED_PACKAGES_ENABLED=false N8N_VERSION_NOTIFICATIONS_ENABLED=false
export N8N_RUNNERS_MODE=external N8N_RUNNERS_BROKER_LISTEN_ADDRESS=127.0.0.1
N8N_RUNNERS_AUTH_TOKEN=$(node -p 'require("node:crypto").randomBytes(32).toString("hex")')
export N8N_RUNNERS_AUTH_TOKEN
export N8N_RUNNERS_MAX_CONCURRENCY=1 N8N_CONCURRENCY_PRODUCTION_LIMIT=1
export NODE_OPTIONS="$NODE_OPTIONS --max-old-space-size=324 --max-semi-space-size=1"
(
  cd /home/runner
  exec su-exec 65532:65532 env -i PATH="$PATH" HOME=/home/runner \
    N8N_RUNNERS_AUTH_TOKEN="$N8N_RUNNERS_AUTH_TOKEN" \
    N8N_RUNNERS_TASK_BROKER_URI=http://127.0.0.1:5679 \
    N8N_RUNNERS_MAX_CONCURRENCY=1 N8N_RUNNERS_AUTO_SHUTDOWN_TIMEOUT=15 \
    NODE_OPTIONS="--max-old-space-size=${N8N_RUNNERS_MAX_OLD_SPACE_SIZE:-64} --max-semi-space-size=1" \
    /usr/local/bin/task-runner-launcher javascript
) &
exec /usr/local/bin/vidnexa-entrypoint.sh "$@"
SCRIPT
RUN node --optimize-for-size --no-maglev --no-turbofan -v && \
    sed -i 's|^exec su-exec node /docker-entrypoint.sh .*|exec su-exec node /usr/local/bin/node --optimize-for-size --no-maglev --no-turbofan /usr/local/bin/n8n "$@"|' /usr/local/bin/vidnexa-entrypoint.sh && \
    grep -q optimize-for-size /usr/local/bin/vidnexa-entrypoint.sh
RUN chmod 0755 /usr/local/bin/low-memory.sh && sh -n /usr/local/bin/low-memory.sh
ENTRYPOINT ["tini","--","/usr/local/bin/low-memory.sh"]
CMD ["start"]
