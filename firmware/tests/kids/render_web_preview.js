// Render the actual compiled page against explicit, in-process fixtures.
// All requests are intercepted: this never talks to a real VIMO or the internet.
// Requires Playwright + Chromium. Optional env: VIMO_CHROMIUM_BIN.
'use strict';
const fs=require('fs'),path=require('path'),assert=require('assert/strict');
// Keep Chromium's temporary profile inside the writable test workspace.
process.env.TMPDIR=path.join(__dirname,'ui_browser_tmp');
fs.mkdirSync(process.env.TMPDIR,{recursive:true});
const playwright=require(path.join(process.env.CODEX_PRIMARY_RUNTIME_NODE_MODULES||'', 'playwright'));
const assets=path.join(__dirname,'../../VIMO_ESP32C3/kids/assets');
const header=fs.readFileSync(path.join(assets,'../KidsWebPage.h'),'utf8');
const html=header.slice(header.indexOf('<!doctype html>'),header.lastIndexOf('</html>')+7);
const profile={name:'ليان',age:7,language:'ar',daily_minutes:180,break_minutes:40,
  bedtime_enabled:true,bedtime_start:1320,bedtime_end:420,sound_level:1};
async function main(){
  const browser=await playwright.chromium.launch({headless:true,
    executablePath:process.env.VIMO_CHROMIUM_BIN||'/usr/bin/chromium',args:['--no-sandbox']});
  const results=[];
  try{
    for(const scenario of [
      {name:'parent-enroll-ar-mobile',width:390,height:844,language:'ar',dark:false,enrolled:false},
      {name:'parent-settings-ar-mobile',width:390,height:844,language:'ar',dark:false,enrolled:true},
      {name:'parent-settings-en-desktop',width:1100,height:850,language:'en',dark:false,enrolled:true},
      {name:'parent-settings-ar-dark',width:390,height:844,language:'ar',dark:true,enrolled:true},
      {name:'parent-enroll-ar-small',width:320,height:700,language:'ar',dark:false,enrolled:false},
    ]){
      const page=await browser.newPage({viewport:{width:scenario.width,height:scenario.height},
        colorScheme:scenario.dark?'dark':'light',reducedMotion:'reduce'});
      const errors=[],requests=[];page.on('pageerror',e=>errors.push(e.message));
      await page.route('**/*',async route=>{
        const request=route.request(),url=new URL(request.url());requests.push({path:url.pathname,method:request.method()});
        if(url.origin!=='http://vimo-ui.test')throw new Error('Unexpected external request '+request.url());
        let body;
        if(url.pathname==='/kids'){await route.fulfill({status:200,contentType:'text/html; charset=utf-8',body:html});return;}
        if(url.pathname==='/v1/kids/status')body={ok:true,configured:scenario.enrolled,active:false,parent_window:!scenario.enrolled,locked_reason:'none'};
        else if(url.pathname==='/v1/kids/login'){assert.equal(JSON.parse(request.postData()).pin,'123456');body={ok:true,token:'a'.repeat(32),expires_seconds:600};}
        else if(url.pathname==='/v1/kids/settings')body={ok:true,settings:profile,remaining_seconds:10800,progress:{xp:45,level:3}};
        else throw new Error('Unexpected fixture endpoint '+url.pathname);
        await route.fulfill({status:200,contentType:'application/json',body:JSON.stringify(body)});
      });
      await page.goto('http://vimo-ui.test/kids');
      await page.locator(scenario.enrolled?'#loginSection':'#enrollSection').waitFor({state:'visible'});
      if(scenario.enrolled){await page.locator('#loginPin').fill('123456');await page.locator('#loginForm button[type=submit]').click();
        await page.locator('#settingsSection').waitFor({state:'visible'});await page.waitForFunction(()=>!working);}
      else{await page.locator('#enrollName').fill(profile.name);}
      if(scenario.language==='en')await page.locator('#pageLanguage').click();
      await page.evaluate(()=>document.fonts.ready);
      const audit=await page.evaluate(()=>({width:document.documentElement.clientWidth,scrollWidth:document.documentElement.scrollWidth,
        font:document.fonts.check('14px VimoKids'),lang:document.documentElement.lang,
        namePixels:[...document.querySelector('canvas#'+(document.querySelector('#settingsSection').hidden?'enrollPreview':'namePreview')).getContext('2d').getImageData(0,0,128,16).data].filter((v,i)=>i%4===0&&v>112).length}));
      assert.equal(audit.scrollWidth,audit.width,scenario.name+' horizontal overflow');assert(audit.font,scenario.name+' bundled font');
      assert(audit.namePixels>0,scenario.name+' child bitmap is blank');assert.equal(audit.lang,scenario.language);
      assert.deepEqual(errors,[]);
      await page.screenshot({path:path.join(assets,scenario.name+'.png'),fullPage:true});
      results.push({scenario:scenario.name,...audit,requests});await page.close();
    }
    fs.writeFileSync(path.join(assets,'web-preview-validation.json'),JSON.stringify({fixtureOnly:true,scenarios:results},null,2)+'\n');
    console.log('PASS: '+results.length+' actual Chromium layouts, embedded font, AR/EN, light/dark, 320–1100px; no external requests.');
  }finally{await browser.close();}
}
main().catch(error=>{console.error(error);process.exitCode=1;});
