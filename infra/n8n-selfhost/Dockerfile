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
# Use the existing mounted data only. Do not re-import any historical seed workflows.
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
RUN cat > /usr/local/bin/workflow-audit.cjs <<'AUDIT'
'use strict';
// Compare one row at a time. No workflow parameters, names, or credentials in logs.
const {DatabaseSync} = require('node:sqlite');
const {createHash} = require('node:crypto');
const norm = v => typeof v === 'string' ? v.normalize('NFKC').toLowerCase().replace(/[^a-z0-9]+/g,'') : '';
function stable(v) {
 if (Array.isArray(v)) return v.map(stable);
 if (v && typeof v==='object') return Object.fromEntries(Object.keys(v).sort().map(k=>[k,stable(v[k])]));
 return v;
}
function digest(v){return createHash('sha256').update(JSON.stringify(stable(v))).digest('hex')}
const db=new DatabaseSync('/home/node/.n8n/database.sqlite',{readOnly:true});
const group=(m,key,id)=>{if(!m.has(key))m.set(key,[]);m.get(key).push(id)};
const sets={name:new Map(),logic:new Map(),shape:new Map()}, published=[],refs=new Map();
const duplicates=m=>[...m.values()].filter(g=>g.length>1);
function audit(){
 const flags=db.prepare('PRAGMA table_info(workflow_entity)').all().map(c=>c.name);
 const query='SELECT id,name,nodes,connections,settings,active FROM workflow_entity'+(flags.includes('isArchived')?' WHERE isArchived=0':'');
 let count=0, skipped=0, empty=0;
 for(const row of db.prepare(query).iterate()){
  if(!/^[a-zA-Z0-9_-]{1,80}$/.test(row.id)){skipped++;continue}
  count++;
  group(sets.name,norm(row.name),row.id);
  try{
   const nodes=JSON.parse(row.nodes).filter(n=>n.type!=='n8n-nodes-base.stickyNote');
   const edges=JSON.parse(row.connections);
   if(row.active)published.push([row.id,nodes.filter(n=>!n.disabled&&/trigger|webhook|cron|poll|interval/i.test(n.type)).map(n=>n.type.split('.').pop().replace(/[^a-zA-Z0-9_-]/g,'').slice(0,40))]);
   if(!nodes.length){empty++;continue}
   for(const node of nodes){
     const id=node.parameters?.workflowId;
     const ref=typeof id==='string'?id:id?.value;
     if(ref&&/^[a-zA-Z0-9_-]{1,80}$/.test(ref))group(refs,ref,row.id)
   }
   const body=nodes.map(({position,id,notes,notesInFlow,...node})=>node).sort((a,b)=>a.name.localeCompare(b.name));
   group(sets.logic,digest([body,edges,JSON.parse(row.settings||'{}')]),row.id);
   const types=new Map(nodes.map(n=>[n.name,n.type]));
   const links=[];
   for(const [origin,ports] of Object.entries(edges))for(const [channel,bundles] of Object.entries(ports))bundles.forEach((bundle,j)=>(bundle||[]).forEach(e=>links.push([types.get(origin),channel,j,types.get(e.node),e.type,e.index])));
   group(sets.shape,digest([[...types.values()].sort(),links.sort()]),row.id)
  }catch{skipped++}
 }
 const pairs=duplicates(sets.logic);
 const stats={publishedRoutes:0,finalResponse:0,activeCurrent:0,triggerOnly:0};
 const current=db.prepare('SELECT id,nodes,activeVersionId,versionId FROM workflow_entity WHERE active=1 AND isArchived=0');
 for(const row of current.iterate()){
  const list=JSON.parse(row.nodes);
  if(row.activeVersionId!==row.versionId)continue;
  if(/^VNXonDemand1[UI][0-9]{3}$/.test(row.id)){
   stats.activeCurrent++;
   if(list.length===2&&list[0].type==='n8n-nodes-base.executeWorkflowTrigger'&&list[1].type==='n8n-nodes-base.set'&&list.every(t=>!t.credentials&&!t.disabled))stats.triggerOnly++;
  }else if(list.some(t=>t.type==='n8n-nodes-base.executeWorkflow'&&String(t.parameters.workflowId?.value).includes('VNXonDemand1'))){
   stats.publishedRoutes++;
   if(list.some(t=>t.type.endsWith('.chatTrigger')&&t.parameters.options?.responseMode==='lastNode'))stats.finalResponse++;
  }
 }
 console.log('VN_ROUTING',JSON.stringify(stats));
 console.log('VN_AUDIT '+JSON.stringify({count,empty,skipped,publishedCount:published.length,catalogPublished:published.filter(p=>p[0].startsWith('VNXonDemand1')).length,active:published.filter(p=>!p[0].startsWith('VNXonDemand1')),names:duplicates(sets.name),logic:pairs,shapeSizes:duplicates(sets.shape).map(x=>x.length),references:pairs.flat().map(id=>[id,refs.get(id)||[]])}));
}
try{audit()}finally{db.close()}
AUDIT
RUN node --check /usr/local/bin/workflow-audit.cjs
RUN node --check /usr/local/bin/workflow-audit.cjs
RUN cat > /usr/local/bin/low-memory.sh <<'SCRIPT'
#!/bin/sh
set -eu
if [ "$1" != start ]; then exec /usr/local/bin/vidnexa-entrypoint.sh "$@"; fi
# Bounded local inventory, only for an existing volume. No background process.
if [ -f /home/node/.n8n/database.sqlite ]; then
  su-exec node node --no-warnings --max-old-space-size=60 /usr/local/bin/workflow-audit.cjs 2>/dev/null || echo VN_AUDIT_UNAVAILABLE
fi
# One lightweight snapshot after startup, with no resident monitor.
if [ -r /sys/fs/cgroup/memory.stat ]; then
  (sleep 65; awk '$1=="anon" || $1=="file" || $1=="inactive_file" {print "VN_MEMORY_BYTES", $1, $2}' /sys/fs/cgroup/memory.stat) &
fi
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
