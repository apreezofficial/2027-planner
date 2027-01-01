// Runs the PHP API and cron against local stand-ins. Run: node --test backend/tests/
import {test,before,after} from 'node:test';
import assert from 'node:assert/strict';
import {spawn,execFile} from 'node:child_process';
import {promisify} from 'node:util';
import http from 'node:http';
import crypto from 'node:crypto';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';

const here=import.meta.dirname,pub=path.join(here,'../public');
const secret='t'.repeat(40),root=fs.mkdtempSync(path.join(os.tmpdir(),'planner-api-'));
const db=path.join(root,'db'),b64=b=>Buffer.from(b).toString('base64url');
const file=(table,key)=>path.join(db,table,crypto.createHmac('sha256',secret).update(table+':'+key).digest('hex')+'.json');
const put=(table,key,value)=>{fs.mkdirSync(path.join(db,table),{recursive:true});fs.writeFileSync(file(table,key),JSON.stringify(value))};
const get=(table,key)=>fs.existsSync(file(table,key))?JSON.parse(fs.readFileSync(file(table,key))):null;
const now=()=>Math.floor(Date.now()/1000);

let upstream,base,php,api,hits=[],groq=[];
const env=()=>({...process.env,PLANNER_SERVER_SECRET:secret,PLANNER_STORAGE:db,PLANNER_WEB_URL:'https://planner.test/',GROQ_API_KEY:'test-key',AI_DAILY_LIMIT:'4',PLANNER_TEST_UPSTREAM:base});
const prepend=['-d','auto_prepend_file='+path.join(here,'upstream.php')];

/** A browser's side of web push: its keys, and how it opens a message. */
function device(name){
 const dh=crypto.createECDH('prime256v1');dh.generateKeys();
 const auth=crypto.randomBytes(16);
 return {endpoint:base+'/push/'+name,p256dh:b64(dh.getPublicKey()),auth:b64(auth),open(body){
  const salt=body.subarray(0,16),from=body.subarray(21,86),sealed=body.subarray(86);
  const derive=(key,s,info,n)=>Buffer.from(crypto.hkdfSync('sha256',key,s,info,n));
  const ikm=derive(dh.computeSecret(from),auth,Buffer.concat([Buffer.from('WebPush: info\0'),dh.getPublicKey(),from]),32);
  const d=crypto.createDecipheriv('aes-128-gcm',derive(ikm,salt,'Content-Encoding: aes128gcm\0',16),derive(ikm,salt,'Content-Encoding: nonce\0',12));
  d.setAuthTag(sealed.subarray(-16));
  const plain=Buffer.concat([d.update(sealed.subarray(0,-16)),d.final()]);
  assert.equal(plain.at(-1),2);
  return JSON.parse(plain.subarray(0,-1));
 }};
}
const call=async(action,{user='ada',method='GET',body}={})=>{
 const r=await fetch(api+'/index.php?action='+action,{method,headers:{...(user?{Authorization:'Bearer '+session(user)}:{}),'Content-Type':'application/json'},body:body&&JSON.stringify(body)});
 return {status:r.status,body:await r.json()};
};
const session=u=>crypto.createHash('sha256').update(u).digest('hex');
const save=(d,reminders,user)=>call('push',{user,method:'PUT',body:{endpoint:d.endpoint,p256dh:d.p256dh,auth:d.auth,reminders}});
const reminder=(id,at,title=id)=>({id,at,title,body:'10:00 AM',date:'2027-01-04'});
const run=async(args,options)=>(await promisify(execFile)('php',args,options)).stdout;
const cron=()=>run([...prepend,path.join(pub,'cron.php')],{env:env(),cwd:os.tmpdir()});

before(async()=>{
 upstream=http.createServer((q,r)=>{const parts=[];q.on('data',c=>parts.push(c));q.on('end',()=>{
  const body=Buffer.concat(parts);
  if(q.url==='/groq'){const next=groq.shift();next.seen={headers:q.headers,body:JSON.parse(body)};r.writeHead(next.status,next.headers??{});r.end(JSON.stringify(next.body??{}));return}
  hits.push({url:q.url,headers:q.headers,body});
  r.writeHead(q.url.includes('gone')?410:201);r.end();
 })}).listen(0,'127.0.0.1');
 await new Promise(r=>upstream.once('listening',r));
 base='http://127.0.0.1:'+upstream.address().port;
 for(const u of ['ada','bola']){put('users',u,{id:u,email:u+'@example.com',name:u});put('sessions',session(u),{user:u,expires:now()+999})}
 const port=20000+crypto.randomInt(20000);api='http://127.0.0.1:'+port;
 php=spawn('php',[...prepend,'-S','127.0.0.1:'+port,'-t',pub],{env:env(),stdio:'ignore'});
 for(let i=0;i<50;i++){try{await fetch(api);break}catch{await new Promise(r=>setTimeout(r,100))}}
});
after(()=>{php.kill();upstream.close();fs.rmSync(root,{recursive:true,force:true})});

test('push and planning need a signed-in account',async()=>{
 assert.equal((await call('push',{user:null})).status,401);
 assert.equal((await call('plan',{user:null,method:'POST',body:{}})).status,401);
});
test('a due reminder reaches every device of that account, once',async()=>{
 const phone=device('phone'),laptop=device('laptop'),other=device('other');
 assert.equal((await save(phone,[])).status,200);
 assert.equal((await save(laptop,[reminder('gym',now()-5,'Gym 💪'),reminder('later',now()+600),reminder('old',now()-7200)])).status,200);
 await save(other,[],'bola');
 assert.equal((await call('push')).body.running,false);
 hits=[];assert.equal(await cron(),'');await cron();
 assert.deepEqual(hits.map(h=>h.url).sort(),['/push/laptop','/push/phone']);
 const hit=hits.find(h=>h.url==='/push/phone');
 assert.deepEqual(phone.open(hit.body),{title:'Gym 💪',body:'10:00 AM',tag:'gym',date:'2027-01-04'});
 assert.deepEqual(get('devices',laptop.endpoint).reminders.map(r=>r.id),['later']);
 assert.equal((await call('push')).body.running,true);

 // The signature must verify with the key browsers subscribe with.
 const [,jwt,k]=hit.headers.authorization.match(/^vapid t=(.+), k=(.+)$/),[h,p,s]=jwt.split('.');
 assert.equal(k,(await call('push')).body.key);
 const raw=Buffer.from(k,'base64url');
 const key=crypto.createPublicKey({format:'jwk',key:{kty:'EC',crv:'P-256',x:b64(raw.subarray(1,33)),y:b64(raw.subarray(33))}});
 assert.ok(crypto.verify('sha256',Buffer.from(h+'.'+p),{key,dsaEncoding:'ieee-p1363'},Buffer.from(s,'base64url')));
 assert.equal(JSON.parse(Buffer.from(p,'base64url')).aud,base);
});
test('a device that unsubscribed is forgotten',async()=>{
 const d=device('gone');await save(d,[reminder('x',now()-1)],'bola');
 await cron();assert.equal(get('devices',d.endpoint),null);
});
test('only the owner can test or remove a device, and only real push services are allowed',async()=>{
 const d=device('mine');await save(d,[]);
 assert.equal((await call('push-test',{user:'bola',method:'POST',body:{endpoint:d.endpoint}})).status,404);
 await call('push-remove',{user:'bola',method:'POST',body:{endpoint:d.endpoint}});
 assert.ok(get('devices',d.endpoint));
 assert.equal((await call('push-test',{method:'POST',body:{endpoint:d.endpoint}})).status,200);
 await call('push-remove',{method:'POST',body:{endpoint:d.endpoint}});
 assert.equal(get('devices',d.endpoint),null);
 for(const endpoint of ['http://127.0.0.1:1/x','https://example.com/x','https://fcm.googleapis.com.evil.test/x','https://fcm.googleapis.com@evil.test/x'])
  assert.equal((await save({...d,endpoint},[])).status,422,endpoint);
});
test('planning goes to Groq, falls back when busy, and stops at the daily limit',async()=>{
 const answer={reply:'Start small.',changes:[{kind:'habit',title:'Read'}]};
 const ok={status:200,body:{choices:[{message:{content:JSON.stringify(answer)}}]}};
 const body={context:'Today: 2027-01-01',messages:[{role:'user',content:'Help me read more'}]};
 const ask=()=>call('plan',{method:'POST',body});
 let a={...ok};groq=[a];
 assert.deepEqual((await ask()).body,answer);
 assert.equal(a.seen.headers.authorization,'Bearer test-key');
 assert.equal(a.seen.body.model,'openai/gpt-oss-120b');
 assert.match(a.seen.body.messages[0].content,/Today: 2027-01-01/);
 const busy={status:429,headers:{'retry-after':'7'}};a={...ok};groq=[{...busy},a];
 assert.equal((await ask()).status,200);assert.equal(a.seen.body.model,'openai/gpt-oss-20b');
 groq=[{...busy},{...busy}];
 const waited=await ask();assert.equal(waited.status,429);assert.match(waited.body.error,/7 seconds/);
 groq=[{status:200,body:{choices:[{message:{content:'{"reply":'}}]}}];
 assert.equal((await ask()).status,502);
 groq=[];assert.equal((await ask()).status,429);
});
test('cron finds the private settings file and cannot be opened from the web',async()=>{
 assert.equal((await fetch(api+'/cron.php')).status,404);
 const home=path.join(root,'home');fs.cpSync(pub,path.join(home,'public_html/api'),{recursive:true});
 fs.writeFileSync(path.join(home,'planner-config.php'),`<?php return ['PLANNER_SERVER_SECRET'=>'${secret}','PLANNER_STORAGE'=>'${home}/db'];`);
 const clean=Object.fromEntries(Object.entries(process.env).filter(([k])=>!/^PLANNER|^GROQ/.test(k)));
 assert.equal(await run([path.join(home,'public_html/api/cron.php')],{env:clean,cwd:home}),'');
 assert.ok(fs.readdirSync(path.join(home,'db/system')).length>0);
});
