// Tests the actual embedded page with controlled network timing.
// Requires Node.js. Text rendering is tested separately in Chromium.
const fs=require('fs'),path=require('path'),vm=require('vm'),assert=require('assert');
const source=fs.readFileSync(path.join(__dirname,'../VIMO_ESP32C3/WebUI.h'),'utf8');
const script=source.split('<script>')[1].split('</script>')[0].replace('refresh();setInterval(refresh,2000);','');
function environment(){
 const nodes=new Map();
 const node=id=>{if(!nodes.has(id))nodes.set(id,{value:'',disabled:false,textContent:'',style:{},classList:{add(){},remove(){}},replaceChildren(){},append(){},setAttribute(){}});return nodes.get(id)};
 node('personality').value='curious';node('focusMinutes').value='25';
 const requests=[];
 const ctx=vm.createContext({document:{getElementById:node,activeElement:null,createElement:()=>node(Symbol())},TextEncoder,AbortController,
  btoa:s=>Buffer.from(s,'binary').toString('base64'),setTimeout:()=>0,clearTimeout(){},setInterval(){},confirm:()=>true,
  fetch:(url,options)=>new Promise(resolve=>requests.push({url,options,resolve})),console});
 ctx.window=ctx;ctx.sessionStorage={getItem:()=>'',setItem(){}};ctx.prompt=()=>null;
 vm.runInContext(script,ctx);vm.runInContext('initialized=true',ctx);
 return {ctx,node,requests,run:code=>vm.runInContext(code,ctx)};
}
const state=personality=>({personality,storageOk:true,device:'VIMO-TEST',focus:{phase:'idle',completed:0},clock:{valid:false},touch:{raw:0,ready:true,pressed:false},message:{text:''},displayOk:true,version:'1.5.0',routines:[]});
const response=j=>({ok:true,json:async()=>j});
async function main(){
 const e=environment();
 e.run('applyPersonalityState('+JSON.stringify(state('calm'))+',0)');
 assert.equal(e.node('personality').value,'calm');
 // Old polling response returns AFTER a newer successful selection.
 const old=e.run('refresh()');assert.equal(e.requests[0].url,'/api/state');
 e.node('personality').value='playful';const save=e.run('savePersonalitySelection()');
 assert(e.node('personality').disabled);
 assert.deepEqual(JSON.parse(e.requests[1].options.body),{action:'personality',value:'playful'});
 e.requests[1].resolve(response({ok:true}));await save;
 e.requests[0].resolve(response(state('calm')));await old;
 assert.equal(e.node('personality').value,'playful');assert(!e.node('personality').disabled);
 // Old polling while save is still pending cannot change the selection.
 const poll=e.run('refresh()');e.node('personality').value='curious';const pending=e.run('savePersonalitySelection()');
 e.requests[2].resolve(response(state('playful')));await poll;
 assert.equal(e.node('personality').value,'curious');assert(e.node('personality').disabled);
 e.requests[3].resolve(response({ok:true}));await pending;
 // Failed write restores the last confirmed choice and shows failure.
 e.node('personality').value='calm';const failed=e.run('savePersonalitySelection()');
 e.requests[4].resolve({ok:false,json:async()=>({ok:false,error:'Could not save personality'})});await failed;
 assert.equal(e.node('personality').value,'curious');assert(e.node('personalityStatus').textContent.includes('ما انحفظ'));
 // A new page uses the device's saved choice, not an HTML default.
 const fresh=environment();fresh.run('applyPersonalityState('+JSON.stringify(state('playful'))+',0)');
 assert.equal(fresh.node('personality').value,'playful');

 e.run('messageBitmap=()=>btoa(String.fromCharCode(...new Uint8Array(672)))');
 // The click handler keeps explicit leading/trailing newlines and sends only
 // a body-sized bitmap. Avoid network I/O by capturing the actual action.
 e.run('action=async data=>{globalThis.sent=data;return true}');e.node('message').value='\nمرحبا\n';await e.node('sendMessage').onclick();
 assert.equal(e.ctx.sent.text,'\nمرحبا\n');assert.equal(e.ctx.sent.bitmapHeight,42);
 await e.node('sleep').onclick();assert.equal(e.ctx.sent.action,'sleep');
 await e.node('wake').onclick();assert.equal(e.ctx.sent.action,'wake');
 console.log('PASS: OLED sleep/wake actions; personality stale-response races, failed save, reload and newline-preserving message payload.');
}
main().catch(e=>{console.error(e);process.exitCode=1});
