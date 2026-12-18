// Execute the actual embedded parent-page JavaScript with a controlled local
// transport and clock. No robot, internet, storage or credentials are used.
// Run: node tests/kids/test_web_ui.js
'use strict';
const fs = require('fs');
const path = require('path');
const vm = require('vm');
const assert = require('assert/strict');
const source = fs.readFileSync(path.join(__dirname, '../../VIMO_ESP32C3/kids/assets/parent_page.html'), 'utf8');
const embedded = fs.readFileSync(path.join(__dirname, '../../VIMO_ESP32C3/kids/KidsWebPage.h'), 'utf8');
const script = embedded.split('<script>')[1].split('</script>')[0]
  .replace("applyLanguage('ar');refreshStatus();", "applyLanguage('ar');");
const token = 'a'.repeat(64), renewedToken = 'b'.repeat(64), ticket = 'c'.repeat(32);
const standardSettings = {name:'ليان',age:7,language:'ar',daily_minutes:180,break_minutes:40,
  bedtime_enabled:true,bedtime_start:1320,bedtime_end:420,sound_level:1};

function environment() {
  const nodes = new Map(), all = [], events = new Map(), timers = new Map(), requests = [];
  let now = 1800000000000, timerId = 0;
  const pixels = new Uint8ClampedArray(128 * 16 * 4);
  pixels[0] = 255; pixels[7*4] = 255; pixels[2047*4] = 255;
  const create = (id, tag='div', attrs='') => {
    const dataset = {};
    for(const [,key,value] of attrs.matchAll(/data-([a-z-]+)="([^"]*)"/g))
      dataset[key.replace(/-([a-z])/g,(_,c)=>c.toUpperCase())] = value;
    const element = {id,tagName:tag.toUpperCase(),dataset,disabled:false,checked:false,
      hidden:/\bhidden\b/.test(attrs),value:(attrs.match(/value="([^"]*)"/)||[])[1]||'',
      type:(attrs.match(/type="([^"]*)"/)||[])[1]||'text',textContent:'',attributes:{},
      setAttribute(key,value){this.attributes[key]=value;},addEventListener(key,fn){this[key]=fn;},
      getContext(){return {fillRect(){},fillText(){},measureText(text){return {width:text.length*4,
        actualBoundingBoxAscent:10,actualBoundingBoxDescent:3};},getImageData(){return {data:pixels};}};}};
    if(id)nodes.set(id,element);all.push(element);return element;
  };
  for(const [,tag,attrs] of source.matchAll(/<(\w+)\s+([^>]*?)>/g))
    create((attrs.match(/\bid="([^"]+)"/)||[])[1],tag,attrs);
  const node=id=>{assert(nodes.has(id),'Unknown actual DOM id: '+id);return nodes.get(id);};
  node('enrollLanguage').value='ar';node('childLanguage').value='ar';
  const body = create('__body','body'), documentElement={lang:'ar',dir:'rtl'};
  const setTimer = (fn,delay) => {const id=++timerId;timers.set(id,{fn,due:now+delay});return id;};
  class FakeDate extends Date {constructor(...args){super(...(args.length?args:[now]));}static now(){return now;}}
  const ctx = vm.createContext({document:{getElementById:node,documentElement,body,
    fonts:{ready:Promise.resolve()},querySelectorAll(selector){
      if(selector==='[data-i18n]')return all.filter(e=>e.dataset.i18n);
      if(selector==='[data-eye]')return all.filter(e=>e.dataset.eye);
      if(selector==='button,input,select')return all.filter(e=>['BUTTON','INPUT','SELECT'].includes(e.tagName));
      throw new Error('Unexpected DOM query: '+selector);
    }},TextEncoder,Uint8Array,AbortController,Date:FakeDate,console,
    btoa:s=>Buffer.from(s,'binary').toString('base64'),confirm:()=>true,
    setTimeout:setTimer,clearTimeout:id=>timers.delete(id),
    fetch:(url,options)=>new Promise((resolve,reject)=>{
      const req={url,options,resolve,reject};requests.push(req);
      if(options.signal){if(options.signal.aborted)reject(new Error('aborted'));
        else options.signal.addEventListener('abort',()=>reject(new Error('aborted')),{once:true});}
    })});
  ctx.window={addEventListener:(name,fn)=>events.set(name,fn)};
  vm.runInContext(script,ctx);
  return {ctx,node,all,requests,timers,events,run:code=>vm.runInContext(code,ctx),
    respond(index,status,data){assert(requests[index],'Missing request '+index);
      requests[index].resolve({ok:status>=200&&status<300,status,json:async()=>data});},
    advance(ms){now+=ms;for(const [id,timer] of [...timers])if(timer.due<=now){timers.delete(id);timer.fn();}},
    session(){vm.runInContext(`adoptSession({token:'${token}',expires_seconds:600})`,ctx);},
    status(configured=true,active=false,parent_window=false){vm.runInContext(
      `knownStatus=${JSON.stringify({configured,active,parent_window,locked_reason:'none'})};renderStatus()`,ctx);},
    settings(){vm.runInContext(`fillSettings({settings:${JSON.stringify(standardSettings)}})`,ctx);}};
}
async function until(predicate, label='condition') {
  for(let i=0;i<80;i++){if(predicate())return;await Promise.resolve();}
  throw new Error('Did not settle: '+label);
}
let checked=0;
async function check(name, body){await body();checked++;console.log('PASS '+name);}

async function main(){
  await check('generated page contains the tested source and no remote assets or persisted sessions',()=>{
    assert.equal(script,source.split('<script>')[1].split('</script>')[0]
      .replace("applyLanguage('ar');refreshStatus();", "applyLanguage('ar');"));
    assert(!embedded.includes('__VIMO_KIDS_FONT_WOFF__'));
    assert(embedded.includes('data:font/woff;base64,'));
    assert(!/(localStorage|sessionStorage|document\.cookie|X-Device-Key|Authorization)/.test(script));
    assert(!/(?:src|href)=["']https?:/i.test(source));
    assert(!/type=["']time/.test(source),'time must be explicit numeric hours/minutes');
  });
  await check('Arabic/Persian digits and strict six-digit PIN validation',()=>{
    const e=environment();assert.equal(e.run("pin('٠١٢٣٤٥')"),'012345');
    assert.equal(e.run("pin('۰۱۲۳۴۵')"),'012345');
    for(const value of ['12345','1234567','12a456','+12345','1e2345'])
      assert.throws(()=>e.run(`pin(${JSON.stringify(value)})`),/pinError/);
  });
  await check('UTF-8 name bounds, control characters and exact numeric bounds',()=>{
    const e=environment();e.node('childName').value='س'.repeat(24);assert.equal(e.run("childName('childName')").length,24);
    e.node('childName').value='س'.repeat(25);assert.throws(()=>e.run("childName('childName')"),/nameError/);
    e.node('childName').value='أ\nب';assert.throws(()=>e.run("childName('childName')"),/nameError/);
    e.node('childAge').value='١٤';assert.equal(e.run("integer('childAge',1,14)"),14);
    for(const value of ['0','15','7.1','7e0']){e.node('childAge').value=value;assert.throws(()=>e.run("integer('childAge',1,14)"));}
  });
  await check('name bitmap is exactly 128x16 packed MSB first',async()=>{
    const e=environment();const result=await e.run("nameBitmap('ليان','namePreview','ar')");
    const bytes=Buffer.from(result,'base64');assert.equal(bytes.length,256);assert.equal(bytes[0],129);assert.equal(bytes[255],1);
  });
  await check('same-origin authenticated request and public status keep credentials separate',async()=>{
    const e=environment();e.session();const pending=e.run("request('/time','POST',{epoch_ms:123,timezone_offset_minutes:180})");
    const q=e.requests[0];assert.equal(q.url,'/v1/kids/time');assert.equal(q.options.method,'POST');
    assert.equal(q.options.headers['X-Kids-Session'],token);assert.equal(q.options.headers['Content-Type'],'application/json');
    assert.equal(q.options.credentials,'same-origin');assert.equal(q.options.mode,'same-origin');assert.equal(q.options.redirect,'error');
    e.respond(0,200,{ok:true});await pending;
    const status=e.run("request('/status','GET',null,false)");assert(!e.requests[1].options.headers['X-Kids-Session']);
    e.respond(1,200,{ok:true,configured:true,active:false,parent_window:false});await status;
    await assert.rejects(e.run("request('https://elsewhere.invalid/steal')"),/serverError/);
    assert.equal(e.requests.length,2);
  });
  await check('mutation success requires explicit server acknowledgement',async()=>{
    const e=environment();e.session();let pending=e.run("request('/enter','POST',{})");
    e.respond(0,200,{});await assert.rejects(pending,/serverError/);
    pending=e.run("request('/enter','POST',{})");e.respond(1,200,{ok:false});await assert.rejects(pending,/serverError/);
    pending=e.run("request('/enter','POST',{})");e.respond(2,200,null);await assert.rejects(pending,/serverError/);
  });
  await check('401 removes the RAM session; rate-limit and storage errors remain distinct',async()=>{
    const e=environment();e.session();let pending=e.run("request('/settings')");
    e.respond(0,401,{ok:false});await assert.rejects(pending,/authError/);assert.equal(e.run('sessionToken'),'');
    for(const [status,key] of [[429,'tooMany'],[503,'storageError']]){
      e.session();pending=e.run("request('/settings')");e.respond(e.requests.length-1,status,{ok:false});
      await assert.rejects(pending,new RegExp(key));
    }
  });
  await check('asynchronous PIN verification uses one POST then bounded secret-ticket polling',async()=>{
    const e=environment();const pending=e.run("authRequest('/login',{pin:'123456'},false)");
    e.respond(0,202,{ok:true,pending:true,request_id:ticket});await until(()=>e.timers.size>=2);
    e.advance(300);await until(()=>e.requests.length===2);assert.equal(e.requests[1].url,'/v1/kids/auth?request_id='+ticket);
    assert(!e.requests[1].options.headers['X-Kids-Session']);
    e.respond(1,200,{ok:true,pending:true});await until(()=>e.timers.size>=2);e.advance(300);
    await until(()=>e.requests.length===3);e.respond(2,200,{ok:true,pending:false,token,expires_seconds:600});
    const result=await pending;assert.equal(result.token,token);
    assert.equal(e.requests.filter(q=>q.options.method==='POST').length,1);assert.equal(e.timers.size,0);
  });
  await check('invalid auth tickets never become request URLs',async()=>{
    const e=environment();const pending=e.run("authRequest('/login',{pin:'123456'},false)");
    e.respond(0,202,{ok:true,pending:true,request_id:'../../steal'});await assert.rejects(pending,/serverError/);
    assert.equal(e.requests.length,1);
  });
  await check('network and auth deadlines abort without automatic POST retries',async()=>{
    const e=environment();e.session();const pending=e.run("request('/exit','POST',{})");
    const rejected=assert.rejects(pending,/networkError/);e.advance(12000);await rejected;assert.equal(e.requests.length,1);
    const a=environment();const login=a.run("authRequest('/login',{pin:'123456'},false)");
    const rejectedLogin=assert.rejects(login,/networkError|pendingTimeout/);a.advance(30000);await rejectedLogin;
    assert.equal(a.requests.length,1);
  });
  await check('manual settings payload has no PIN and enforces daily, break and time ranges',async()=>{
    const e=environment();e.settings();const body=await e.run('settingsPayload()');
    assert.equal(body.bedtime_start,1320);assert.equal(body.bedtime_end,420);assert.equal(body.break_minutes,40);
    assert.equal(Buffer.from(body.name_bitmap,'base64').length,256);assert(!('pin' in body));
    e.node('dailyMinutes').value=1440;assert.equal((await e.run('settingsPayload()')).daily_minutes,1440);
    for(const [id,value] of [['dailyMinutes',1441],['breakMinutes',29],['breakMinutes',46],['bedStartHour',24],['bedEndMinute',60]]){
      e.settings();e.node(id).value=value;await assert.rejects(e.run('settingsPayload()'));
    }
    e.settings();e.node('bedEndHour').value=22;e.node('bedEndMinute').value=0;await assert.rejects(e.run('settingsPayload()'),/timeError/);
  });
  await check('pending actions disable inputs, prevent duplicate writes, and display errors without success',async()=>{
    const e=environment();e.session();e.status();
    const pending=e.run("run(async()=>{await request('/enter','POST',{});feedback('modeChanged','success')})");
    assert.equal(e.run('working'),true);assert(e.node('childName').disabled);assert(e.node('enterKids').disabled);
    await e.run("run(async()=>request('/enter','POST',{}))");assert.equal(e.requests.length,1);
    e.respond(0,503,{ok:false});await pending;assert.equal(e.run('working'),false);assert(!e.node('childName').disabled);
    assert.equal(e.node('feedback').dataset.kind,'error');assert.equal(e.node('feedback').textContent,e.run("tr('storageError')"));
  });
  await check('settings form reads back the saved values before claiming success',async()=>{
    const e=environment();e.session();e.status();e.settings();e.node('dailyMinutes').value='90';
    e.node('settingsForm').onsubmit({preventDefault(){}});await until(()=>e.requests.length===1);
    assert.equal(e.requests[0].options.method,'PUT');assert.equal(JSON.parse(e.requests[0].options.body).daily_minutes,90);
    assert.notEqual(e.node('feedback').dataset.kind,'success');e.respond(0,200,{ok:true});
    await until(()=>e.requests.length===2);assert.equal(e.requests[1].url,'/v1/kids/settings');
    e.respond(1,200,{ok:true,settings:{...standardSettings,daily_minutes:90}});await until(()=>!e.run('working'));
    assert.equal(e.node('dailyMinutes').value,90);assert.equal(e.node('feedback').dataset.kind,'success');
  });
  await check('PIN change adopts renewed token and clears both entered PINs',async()=>{
    const e=environment();e.session();e.status();e.node('currentPin').value='123456';e.node('newPin').value='654321';
    e.node('pinForm').onsubmit({preventDefault(){}});await until(()=>e.requests.length===1);
    assert.deepEqual(JSON.parse(e.requests[0].options.body),{current_pin:'123456',new_pin:'654321'});
    e.respond(0,200,{ok:true,token:renewedToken,expires_seconds:600});await until(()=>!e.run('working'));
    assert.equal(e.run('sessionToken'),renewedToken);assert.equal(e.node('currentPin').value,'');assert.equal(e.node('newPin').value,'');
  });
  await check('expired and page-hidden sessions are discarded without persisting a token',async()=>{
    const e=environment();e.session();e.status();e.advance(600000);
    assert.equal(e.run('sessionToken'),'');assert(e.node('settingsSection').hidden);
    await assert.rejects(e.run("request('/settings')"),/sessionExpired/);assert.equal(e.requests.length,0);
    e.session();e.events.get('pagehide')();assert.equal(e.run('sessionToken'),'');assert.equal(e.timers.size,0);
  });
  await check('malformed public status cannot enable enrollment; closed window sends no enrollment request',async()=>{
    const e=environment();let pending=e.run('refreshStatus()');e.respond(0,200,{ok:true});await pending;
    assert.equal(e.run('knownStatus'),null);assert.equal(e.node('feedback').dataset.kind,'error');
    e.status(false,false,false);assert(e.node('enrollSubmit').disabled);assert(!e.node('modeStatus').textContent.includes(e.run("tr('locked')")));
    e.node('enrollForm').onsubmit({preventDefault(){}});await until(()=>!e.run('working'));assert.equal(e.requests.length,1);
    assert.equal(e.node('feedback').textContent,e.run("tr('closedWindow')"));
  });
  console.log(`PASS: ${checked} parent-page integration scenarios, zero robot/network operations.`);
}
main().catch(error=>{console.error(error);process.exitCode=1;});
