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
ENTRYPOINT ["tini","--","/usr/local/bin/vidnexa-entrypoint.sh"]
CMD ["start"]
