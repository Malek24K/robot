import {PGlite} from '@electric-sql/pglite';
import fs from 'node:fs';
const db=new PGlite();
await db.exec(`CREATE ROLE anon;CREATE ROLE authenticated;CREATE SCHEMA auth;
CREATE TABLE auth.users(id uuid PRIMARY KEY,raw_user_meta_data jsonb DEFAULT '{}');
CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS $$ SELECT nullif(current_setting('request.jwt.claim.sub',true),'')::uuid $$;`);
const root=new URL('../backend/',import.meta.url).pathname;
await db.exec(fs.readFileSync(root+'supabase.sql','utf8'));
await db.exec(fs.readFileSync(root+'v12_couple.sql','utf8'));
console.log('Both SQL migrations applied.');
const users=['10000000-0000-4000-8000-000000000001','10000000-0000-4000-8000-000000000002','10000000-0000-4000-8000-000000000003'];
for(let i=0;i<3;i++)await db.query('INSERT INTO auth.users(id,raw_user_meta_data) VALUES($1,$2)',[users[i],JSON.stringify({display_name:['A','B','C'][i]})]);
async function who(i){await db.exec(`RESET ROLE;SET request.jwt.claim.sub='${users[i]}';SET ROLE authenticated;`);}
async function rpc(name,args=[],types=[]){return (await db.query(`SELECT public.${name}(${args.map((_,i)=>'$'+(i+1)+'::'+types[i]).join(',')}) AS result`,args)).rows[0].result;}
function assert(v,msg){if(!v)throw Error(msg);console.log('PASS '+msg);}
await who(0);const a=await rpc('nuno_dashboard_v2');
await who(1);const b=await rpc('nuno_dashboard_v2');
await who(0);await rpc('nuno_request_friend',[b.profile.friend_code],['text']);
await who(1);const request=(await rpc('nuno_dashboard_v2')).friends[0];await rpc('nuno_respond_friend',[request.id,true],['uuid','boolean']);
await who(0);let pair=await rpc('nuno_couple_request',[users[1]],['uuid']);assert(pair.ok,'pair request');
assert(!(await rpc('nuno_couple_respond',[pair.id,true],['uuid','boolean'])).ok,'requester cannot self-accept');
await who(2);assert(!(await rpc('nuno_couple_respond',[pair.id,true],['uuid','boolean'])).ok,'outsider cannot accept');
await who(1);assert((await rpc('nuno_couple_respond',[pair.id,true],['uuid','boolean'])).ok,'recipient accepts');
assert((await rpc('nuno_dashboard_v2')).couple.accepted,'mutual pair visible');
const secretA='a'.repeat(64),secretB='b'.repeat(64);
const robotB=await rpc('nuno_register_robot',['B',secretB],['text','text']);
await who(0);const robotA=await rpc('nuno_register_robot',['A',secretA],['text','text']);
const frames=[Buffer.alloc(672,170).toString('base64')];const mid='20000000-0000-4000-8000-000000000001';
const args=[users[1],'أنا فخور فيك','letter',mid,JSON.stringify(frames),true];const types=['uuid','text','text','uuid','jsonb','boolean'];
let sent=await rpc('nuno_send_message_v2',args,types);assert(sent.ok,'Arabic couple message with frame');
assert((await rpc('nuno_send_message_v2',args,types)).duplicate,'retry is idempotent');
assert(!(await rpc('nuno_send_message_v2',[...args.slice(0,4),'["bad"]',true],types)).ok,'bad frame rejected');
let changed=[...args];changed[1]='Different';assert(!(await rpc('nuno_send_message_v2',changed,types)).ok,'reused ID cannot change content');
await db.exec('RESET ROLE;SET ROLE anon;');
try{await rpc('nuno_couple_remove');throw Error('Unexpected anon permission');}catch(e){assert(e.message.includes('permission denied'),'anon cannot manage pairs');}
try{await db.query('SELECT * FROM public.nuno_messages');throw Error('Unexpected table permission');}catch(e){assert(e.message.includes('permission denied'),'direct table access denied');}
try{await rpc('nuno_device_poll_v2',[robotB.device_id,secretA,null,true],['uuid','text','uuid','boolean']);throw Error('Unexpected credentials accepted');}catch(e){assert(e.message.includes('INVALID_DEVICE'),'wrong robot secret rejected');}
let polled=await rpc('nuno_device_poll_v2',[robotB.device_id,secretB,null,true],['uuid','text','uuid','boolean']);assert(polled.ok&&polled.message.id===sent.id&&polled.message.frames[0]===frames[0],'only recipient robot gets correct frame');
assert(!JSON.stringify(polled).includes('أنا'),'device response omits plaintext message');
await db.exec('RESET ROLE;UPDATE public.nuno_robots SET last_poll=now()-interval \'20 seconds\';SET ROLE anon;');
let wrongAck=await rpc('nuno_device_poll_v2',[robotA.device_id,secretA,sent.id,false],['uuid','text','uuid','boolean']);
await who(0);assert((await rpc('nuno_dashboard_v2')).messages[0].robot_delivered_at===null,'other robot cannot acknowledge');
await db.exec('RESET ROLE;UPDATE public.nuno_robots SET last_poll=now()-interval \'20 seconds\';SET ROLE anon;');
await rpc('nuno_device_poll_v2',[robotB.device_id,secretB,sent.id,false],['uuid','text','uuid','boolean']);
await who(0);assert((await rpc('nuno_dashboard_v2')).messages[0].robot_delivered_at!==null,'offered message ACK recorded');
await db.exec('RESET ROLE;SET ROLE anon;');
const nid='20000000-0000-4000-8000-000000000002';const nudge=await rpc('nuno_device_nudge',[robotA.device_id,secretA,nid],['uuid','text','uuid']);assert(nudge.ok,'paired head touch sends heart');
assert((await rpc('nuno_device_nudge',[robotA.device_id,secretA,nid],['uuid','text','uuid'])).duplicate,'nudge retries do not duplicate');
await who(0);assert((await rpc('nuno_couple_remove')).ok,'unlink');
assert((await rpc('nuno_dashboard_v2')).messages.length===2,'unlink preserves message history');
await db.exec('RESET ROLE;UPDATE public.nuno_robots SET last_poll=now()-interval \'20 seconds\';SET ROLE anon;');
assert((await rpc('nuno_device_poll_v2',[robotB.device_id,secretB,null,true],['uuid','text','uuid','boolean'])).message===null,'unlink stops undelivered couple message');
assert(!(await rpc('nuno_device_nudge',[robotA.device_id,secretA,'20000000-0000-4000-8000-000000000003'],['uuid','text','uuid'])).ok,'unlink stops device nudge');
await db.close();console.log('All backend checks passed.');
