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
const root='/home/node/.n8n/', file=root+'database.sqlite';
const n=require('node:module').createRequire('/usr/local/lib/node_modules/n8n/package.json');
let phase='init';
async function run(){
 const raw=Buffer.from([0,1,2,3].map(i=>process.env['VN_PACK_'+i]).join(''),'base64');
 assert.equal(crypto.createHash('sha256').update(raw).digest('hex'),'1ff2607d4850bed4db2aeafdc12fe6274c01e8567a3f6aee5916763d56a91592');
 const [all,cases]=JSON.parse(zlib.gunzipSync(raw));
 const count=Number(process.env.VN_PACK_COUNT);
 assert([18,630].includes(count));
 const batch=count===18?[...all.slice(0,10),...all.slice(150,158)]:all;
 const db=new DatabaseSync(file,{readOnly:true});
 const rows=db.prepare('SELECT id,name,active FROM workflow_entity').all();
 assert(rows.length>=1);
 const missing=[];
 const match=(actual,expected)=>actual.length===2&&actual.every((a,i)=>a.type===expected[i].type&&a.name===expected[i].name&&JSON.stringify(a.parameters)===JSON.stringify(expected[i].parameters)&&!a.disabled);
 const find=db.prepare('SELECT name,nodes,connections,active FROM workflow_entity WHERE id=?');
 for(const w of batch){
   phase='check-'+w.id.slice(-4);
   const row=find.get(w.id);
   if(row){
     assert.equal(row.name,w.name);assert(match(JSON.parse(row.nodes),w.nodes));
     assert.deepEqual(JSON.parse(row.connections),w.connections);
   }else{
     assert(!rows.some(r=>r.name.toLowerCase()===w.name.toLowerCase()));
     missing.push(w);
   }
 }
 const active=batch.filter(w=>find.get(w.id)?.active).length;
 console.log('CATALOG preflight',count,'missing',missing.length,'published',active);
 if(active===count){db.close();return}
 phase='engine';
 n('reflect-metadata');n('./dist/config');
 const {Expression}=n('n8n-workflow');
 if(Expression.registerLegacyEvaluator)Expression.registerLegacyEvaluator(n('@n8n/tournament').Tournament);
 for(let i=0;i<18;i++){
   phase='expression-'+i;
   const w=all[i<10?i:i+140];
   const [input,expected]=cases[i];
   const data={$json:input};
   const v=new Expression('UTC').resolveSimpleParameterValue(w.nodes[1].parameters.jsonOutput,data);
   const parsed=typeof v==='string'?JSON.parse(v):v;
   assert(parsed?.ok&&parsed.external_actions===false);
   for(const [key,value] of Object.entries(expected))assert.equal(JSON.stringify(parsed.result[key]),JSON.stringify(value));
 }
 console.log('CATALOG 18 family expression checks passed');
 phase='snapshot';
 const snapshot=root+'pre-catalog-'+count+'.sqlite';
 if(!fs.existsSync(snapshot)){
   const stat=fs.statfsSync(root);
   assert(stat.bavail*stat.bsize>fs.statSync(file).size+48*1024*1024);
   const tmp=snapshot+'.part';
   await backup(db,tmp);
   fs.chmodSync(tmp,0o600);
   const check=new DatabaseSync(tmp,{readOnly:true});
   assert.equal(check.prepare('pragma quick_check').get().quick_check,'ok');
   check.close();fs.renameSync(tmp,snapshot);
 }
 db.close();
 phase='import';
 if(missing.length){
   const dir=fs.mkdtempSync('/tmp/wf-');
   try{
    fs.writeFileSync(dir+'/input.json',JSON.stringify(missing),{mode:0o600});
    const result=require('node:child_process').spawnSync('n8n',['import:workflow','--input='+dir+'/input.json'],{timeout:60000,encoding:'utf8',maxBuffer:1500000});
    console.log('CATALOG import status',result.status,'count',missing.length);
    if(result.status!==0)console.log('CATALOG import diagnostics',result.signal||'',String(result.stderr||result.stdout).split('\n').filter(t=>/error|failed|invalid|cannot/i.test(t)).slice(-2).map(t=>t.slice(0,100)).join(' '));
    assert.equal(result.status,0);
   }finally{fs.rmSync(dir,{recursive:true,force:true})}
 }
 const after=new DatabaseSync(file,{readOnly:true});
 const stmt=after.prepare('SELECT name,nodes,connections,active FROM workflow_entity WHERE id=?');
 let ready=0; const ids=[];
 for(const w of batch){
   const row=stmt.get(w.id);
   if(!row||row.name!==w.name||!match(JSON.parse(row.nodes),w.nodes))continue;
   assert.deepEqual(JSON.parse(row.connections),w.connections);
   ready++;if(!row.active)ids.push(w.id);
 }
 console.log('CATALOG saved and compared',ready,'of',count);
 after.close();
 if(ready===count&&ids.length)fs.writeFileSync('/tmp/approved-workflow-ids.json',JSON.stringify(ids),{flag:'wx',mode:0o600});
}
run().then(()=>process.exit(0)).catch(e=>{console.log('CATALOG stopped',phase,e.name,String(e.code||''),String(e.message||'').slice(0,95).replace(/[^a-zA-Z0-9 .:_-]/g,''));process.exit(1)});
INSTALL
RUN node --check /usr/local/bin/catalog.cjs
RUN cat > /usr/local/bin/release.cjs <<'PUBLISH'
'use strict';
const fs=require('node:fs'),assert=require('node:assert/strict');
const n=require('node:module').createRequire('/usr/local/lib/node_modules/n8n/package.json');
const {DatabaseSync}=require('node:sqlite');
let phase='load',command,done=0;
async function publish(){
 const ids=JSON.parse(fs.readFileSync('/tmp/approved-workflow-ids.json','utf8'));
 assert(ids.length<=630&&ids.length>0&&new Set(ids).size===ids.length&&ids.every(id=>/^VNXonDemand1[UI][0-9]{3}$/.test(id)));
 process.argv[2]='publish:workflow';
 n('reflect-metadata');n('./dist/config');
 const {Container}=n('@n8n/di');
 const {PublishWorkflowCommand}=n('./dist/commands/publish/workflow.js');
 phase='setup';
 command=Container.get(PublishWorkflowCommand);
 command.flags={id:ids[0]};
 await command.init();
 const db=new DatabaseSync('/home/node/.n8n/database.sqlite',{readOnly:true});
 const check=db.prepare('SELECT active, activeVersionId, versionId, isArchived FROM workflow_entity WHERE id=?');
 phase='publish';
 const start=Date.now();
 for(const id of ids){
  const row=check.get(id);
  assert(!row.active&&!row.activeVersionId&&!row.isArchived&&row.versionId);
  command.flags={id,versionId:row.versionId};
  await command.run();
  const state=check.get(id);
  assert(state.active&&state.activeVersionId===row.versionId);
  done++;
  if(done%100===0)console.log('CATALOG published',done,'elapsed',Date.now()-start);
  if(Date.now()-start>42000)break;
 }
 db.close();
 console.log('CATALOG verified active versions',done,'of',ids.length,'in',Date.now()-start,'ms');
}
publish().then(()=>command.finally()).catch(async e=>{console.log('CATALOG release stopped',phase,done,e.name,String(e.code||''),String(e.message||'').slice(0,125).replace(/[^a-zA-Z0-9 .:_-]/g,''));if(command)await command.finally(e);process.exit(1)});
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
  su-exec node env HOME=/home/node NODE_OPTIONS="--max-old-space-size=250 --max-semi-space-size=2" node --no-warnings /usr/local/bin/catalog.cjs || echo 'CATALOG import halted'
  unset VN_PACK_0 VN_PACK_1 VN_PACK_2 VN_PACK_3 VN_PACK_COUNT
  if [ -f /tmp/approved-workflow-ids.json ] && [ -f /usr/local/bin/release.cjs ]; then
    su-exec node env HOME=/home/node NODE_OPTIONS="--max-old-space-size=300 --max-semi-space-size=2" node --no-warnings /usr/local/bin/release.cjs >/tmp/release.log 2>&1 || echo 'CATALOG publish halted'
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
