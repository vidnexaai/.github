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
 console.log('VN_AUDIT '+JSON.stringify({count,empty,skipped,publishedCount:published.length,catalogPublished:published.filter(p=>p[0].startsWith('VNXonDemand1')).length,active:published.filter(p=>!p[0].startsWith('VNXonDemand1')),names:duplicates(sets.name),logic:pairs,shapeSizes:duplicates(sets.shape).map(x=>x.length),references:pairs.flat().map(id=>[id,refs.get(id)||[]])}));
}
try{audit()}finally{db.close()}
AUDIT
RUN node --check /usr/local/bin/workflow-audit.cjs
RUN cat > /usr/local/bin/catalog.cjs <<'INSTALL'
'use strict';
const fs=require('node:fs'),crypto=require('node:crypto'),zlib=require('node:zlib'),assert=require('node:assert/strict');
const {DatabaseSync,backup}=require('node:sqlite');
const root='/home/node/.n8n/',file=root+'database.sqlite';
const n=require('node:module').createRequire('/usr/local/lib/node_modules/n8n/package.json');
let phase='read';
async function check(){
 const compressed=Buffer.from(process.env.VN_PACK_0,'base64');
 assert.equal(crypto.createHash('sha256').update(compressed).digest('hex'),'89c9a47f937cff90447556e8ee270feb72228a78fd961089b7dd1a1ca68c19e3');
 const pkg=JSON.parse(zlib.gunzipSync(compressed));
 const db=new DatabaseSync(file,{readOnly:true});
 const get=db.prepare('SELECT nodes,connections,active,versionId,activeVersionId,isArchived FROM workflow_entity WHERE id=?');
 const owner=get.get(pkg.id);
 assert(owner.active&&!owner.isArchived);
 console.log('CATALOG parent version matches live',owner.versionId===owner.activeVersionId);
 const [gate,parse,guard,call,render]=pkg.nodes;
 const test='conditions';
 const previous=JSON.parse(owner.nodes);
 if(previous.some(t=>t.name===gate.name)){console.log('CATALOG already staged');db.close();return}
 phase='engine';n('reflect-metadata');n('./dist/config');
 const {Expression}=n('n8n-workflow');
 if(Expression.registerLegacyEvaluator)Expression.registerLegacyEvaluator(n('@n8n/tournament').Tournament);
 const engine=new Expression('UTC');
 const evaluate=(value,input)=>engine.resolveSimpleParameterValue(value,{$json:input});
 const condition=(node,input)=>evaluate(node.parameters.conditions.conditions[0].leftValue,input);
 let raw;
 try{raw=n(require('node:path').join(require('node:path').dirname(n.resolve('n8n-nodes-base/package.json')),'dist/nodes/Set/v2/raw.mode.js'))}catch{}
 async function set(node,input){
  const expression=node.parameters.jsonOutput;
  if(!raw)return JSON.parse(evaluate(expression,input));
  const ctx={evaluateExpression:v=>evaluate('='+v,input),continueOnFail:()=>false,getNode:()=>node};
  const result=await raw.execute.call(ctx,{json:input},0,{...node.parameters.options,include:'none'},{jsonOutput:expression.slice(1)},node);
  return result.json;
 }
 console.log('CATALOG native Set module',!!raw);
 phase='gate';
 assert.equal(condition(gate,{chatInput:'hello'}),false);
 for(const chatInput of ['/vn U000 {}','/vn I481 {}','/vn U001 {','/vn I305 []']){
  assert.equal(condition(gate,{chatInput}),true);
  const bad=await set(parse,{chatInput});
  assert.equal(condition(guard,bad),false);
 }
 let verified=0;
 for(let i=0;i<630;i++){
  const code=(i<150?'U':'I')+String(i<150?i+1:i-149).padStart(3,'0');
  const [sample,expected]=pkg.samples[i<150?i%10:10+((i-150)%8)];
  const chatInput='/vn '+code+' '+JSON.stringify(sample);
  phase='route-'+code;
  assert.equal(condition(gate,{chatInput}),true);
  const input=await set(parse,{chatInput});
  assert.equal(condition(guard,input),true);
  const id=evaluate(call.parameters.workflowId.value,input);
  assert.equal(id,'VNXonDemand1'+code);
  const row=get.get(id);
  assert(row.active&&row.activeVersionId===row.versionId&&!row.isArchived);
  const nodes=JSON.parse(row.nodes);
  assert(nodes.length===2&&nodes[0].type==='n8n-nodes-base.executeWorkflowTrigger'&&nodes[1].type==='n8n-nodes-base.set'&&!nodes.some(t=>t.disabled||t.credentials));
  phase='native-'+code;
  const result=await set(nodes[1],input);
  assert(result.ok&&result.catalog_id===code&&result.external_actions===false);
  for(const [k,v] of Object.entries(expected))assert.deepEqual(result.result[k],v);
  phase='format-'+code;
  assert.equal(JSON.parse((await set(render,result)).output).catalog_id,code);
  verified++;
 }
 console.log('CATALOG route and result checks passed',verified);
 phase='conflict-check';
 assert.equal(owner.versionId,owner.activeVersionId);
 const edges=JSON.parse(owner.connections);
 for(const name of pkg.inputs)assert.deepEqual(edges[name].main,[pkg.connections[gate.name].main[1]]);
 assert(pkg.nodes.every(t=>!previous.some(p=>p.id===t.id||p.name===t.name)));
 phase='snapshot';
 const snapshot=root+'before-on-demand-routing.sqlite';
 if(!fs.existsSync(snapshot)){
  const stat=fs.statfsSync(root);
  assert(stat.bavail*stat.bsize>fs.statSync(file).size+40*1024*1024);
  const tmp=snapshot+'.part';await backup(db,tmp);fs.chmodSync(tmp,0o600);
  const check=new DatabaseSync(tmp,{readOnly:true});
  assert.equal(check.prepare('pragma quick_check').get().quick_check,'ok');
  check.close();fs.renameSync(tmp,snapshot);
 }
 db.close();
 fs.writeFileSync('/tmp/approved-workflow-ids.json',JSON.stringify({...pkg,version:owner.versionId}),{flag:'wx',mode:0o600});
}
check().then(()=>process.exit(0)).catch(e=>{console.log('CATALOG stopped',phase,e.name,e.code||'',String(e.message||'').split('\n')[0].slice(0,100).replace(/[^a-zA-Z0-9 .:_-]/g,''));process.exit(1)});
INSTALL
RUN node --check /usr/local/bin/catalog.cjs
RUN cat > /usr/local/bin/release.cjs <<'PUBLISH'
'use strict';
const fs=require('node:fs'),assert=require('node:assert/strict');
const n=require('node:module').createRequire('/usr/local/lib/node_modules/n8n/package.json');
const {DatabaseSync}=require('node:sqlite');
let phase='load',command;
async function draft(){
 const {id,version,nodes,inputs,connections}=JSON.parse(fs.readFileSync('/tmp/approved-workflow-ids.json','utf8'));
 process.argv[2]='publish:workflow';
 n('reflect-metadata');n('./dist/config');
 const {Container}=n('@n8n/di');
 const {PublishWorkflowCommand}=n('./dist/commands/publish/workflow.js');
 phase='setup';
 command=Container.get(PublishWorkflowCommand);
 command.flags={id};await command.init();
 const db=new DatabaseSync('/home/node/.n8n/database.sqlite',{readOnly:true});
 const read=db.prepare('SELECT nodes,connections,active,activeVersionId,versionId,isArchived FROM workflow_entity WHERE id=?');
 const row=read.get(id);
 assert(row.active&&row.versionId===version&&row.activeVersionId===version&&!row.isArchived);
 phase='plan';
 const previous=JSON.parse(row.nodes);
 const edges=JSON.parse(row.connections);
 for(const name of inputs){
  assert.deepEqual(edges[name].main,[connections[nodes[0].name].main[1]]);
  edges[name].main[0][0].node=nodes[0].name;
 }
 Object.assign(edges,connections);
 const owner=await Container.get(n('./dist/services/ownership.service.js').OwnershipService).getInstanceOwner();
 const service=Container.get(n('./dist/workflows/workflow.service.js').WorkflowService);
 const update=Object.assign(new (n('@n8n/db').WorkflowEntity)(),{nodes:[...JSON.parse(row.nodes),...nodes],connections:edges});
 phase='draft';
 await service.update(owner,update,id,{source:'cli',publishIfActive:false});
 phase='confirm';
 const after=read.get(id);
 assert(after.active&&after.activeVersionId===version&&after.versionId!==version);
 const saved=JSON.parse(after.nodes);
 assert.deepEqual(saved.slice(0,previous.length),previous);
 assert.equal(saved.length,previous.length+nodes.length);
 assert.deepEqual(JSON.parse(after.connections),edges);
 console.log('CATALOG verified draft, existing nodes preserved',previous.length,'added',nodes.length);
 db.close();
}
draft().then(()=>command.finally()).catch(async e=>{console.log('CATALOG draft stopped',phase,e.name,String(e.code||''),String(e.message||'').split('\n')[0].slice(0,135).replace(/[^a-zA-Z0-9 .:_-]/g,''));if(command)await command.finally(e);process.exit(1)});
PUBLISH
RUN node --check /usr/local/bin/release.cjs
RUN cat > /usr/local/bin/low-memory.sh <<'SCRIPT'
#!/bin/sh
set -eu
if [ "$1" != start ]; then exec /usr/local/bin/vidnexa-entrypoint.sh "$@"; fi
# Bounded local inventory, only for an existing volume. No background process.
if [ -f /home/node/.n8n/database.sqlite ]; then
  su-exec node node --no-warnings --max-old-space-size=60 /usr/local/bin/workflow-audit.cjs 2>/dev/null || echo VN_AUDIT_UNAVAILABLE
fi
if [ -n "${VN_PACK_0:-}" ] && [ -f /home/node/.n8n/database.sqlite ]; then
  rm -f /tmp/approved-workflow-ids.json
  su-exec node env HOME=/home/node NODE_OPTIONS="--max-old-space-size=292 --max-semi-space-size=2" node --no-warnings /usr/local/bin/catalog.cjs || echo 'CATALOG check halted'
  unset VN_PACK_0 VN_PACK_1 VN_PACK_2 VN_PACK_3 VN_PACK_COUNT
  if [ -f /tmp/approved-workflow-ids.json ] && [ -f /usr/local/bin/release.cjs ]; then
    su-exec node env HOME=/home/node NODE_OPTIONS="--max-old-space-size=300 --max-semi-space-size=2" node --no-warnings /usr/local/bin/release.cjs >/tmp/release.log 2>&1 || echo 'CATALOG draft halted'
    grep '^CATALOG' /tmp/release.log | tail -8 || true
    rm -f /tmp/release.log
  fi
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
