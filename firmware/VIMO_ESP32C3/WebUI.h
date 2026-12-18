#pragma once
#include <Arduino.h>

const char CONTROL_PAGE[] PROGMEM = R"VIMOPAGE(<!doctype html>
<html lang="ar" dir="rtl"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>VIMO — رفيقك الصغير</title>
<style>
:root{color-scheme:light;font-family:Tahoma,Arial,sans-serif;background:#f3f5fb;color:#172b46}*{box-sizing:border-box}body{margin:0;padding:22px 16px 48px}main{max-width:720px;margin:auto}header{display:flex;justify-content:space-between;gap:10px;align-items:center}h1{font:900 40px Arial;margin:10px 0;color:#155e75}h2{font-size:19px;margin:0 0 15px}.sub{color:#52657c;line-height:1.8;font-size:14px}.card{background:white;border:1px solid #e0e8f2;border-radius:20px;padding:21px;margin:16px 0;box-shadow:0 5px 20px #17477007}.row{display:flex;flex-wrap:wrap;gap:10px;align-items:center}button,input,select,textarea{font:inherit;border:1px solid #cdd9e5;border-radius:10px;padding:11px;max-width:100%}button{cursor:pointer;background:#eff6fa;color:#174e63;min-height:44px}button.primary{background:#15677a;color:white;border-color:#15677a}button:disabled{opacity:.5;cursor:wait}input[type=number]{width:85px}textarea{width:100%;resize:vertical}label{display:block;line-height:2.1;font-size:14px}select{background:white}.big{font:700 42px ui-monospace,monospace;direction:ltr;text-align:center;margin:10px}.badge{padding:8px 12px;background:#ddf5ed;border-radius:20px;font-size:12px}.error{color:#a82d32}.routine{padding:12px 0;border-bottom:1px solid #e6edf3}.routine:last-child{border:0}.routine input[type=text]{width:190px;direction:ltr}.routine input[type=time]{direction:ltr;width:130px}#notice{position:sticky;top:8px;background:#183b50;color:white;border-radius:12px;padding:12px;z-index:2;display:none}summary{cursor:pointer;color:#426880}code{direction:ltr;display:inline-block}footer{line-height:1.8;color:#53687c;font-size:13px}canvas{display:none}
</style>
<main><header><div><h1>VIMO<span style="color:#ec985e">.</span></h1><div class="sub">رفيق صغير للحظاتك اليومية</div></div><span id="connection" class="badge">جاري الاتصال…</span></header><div id="notice" role="status"></div>
<section class="card"><h2>كيف حاسس اليوم؟</h2><div class="row" id="moods"><button data-mood="happy">😊 مبسوط</button><button data-mood="love">💙 محبة</button><button data-mood="neutral">🙂 هادي</button><button data-mood="sleepy">😴 نعسان</button><button data-mood="sad">🥺 زعلان</button><button data-mood="angry">😠 معصّب</button></div><label>شخصية فيمو <select id="personality" disabled><option value="calm">هادي</option><option value="playful">مرح</option><option value="curious" selected>فضولي</option></select></label><p id="personalityStatus" class="sub" aria-live="polite">جاري قراءة الشخصية المحفوظة…</p></section>
<section class="card"><h2>وقت التركيز</h2><div id="phase" class="sub" style="text-align:center">جاهز لجلسة جديدة</div><div id="countdown" class="big">25:00</div><div class="row"><label>تركيز بالدقائق <input id="focusMinutes" type="number" min="1" max="120" value="25"></label><label>استراحة بالدقائق <input id="breakMinutes" type="number" min="1" max="60" value="5"></label></div><div class="row"><button class="primary" id="startFocus">ابدأ الجلسة</button><button id="pauseFocus">إيقاف مؤقت / متابعة</button><button id="cancelFocus">إنهاء الجلسة</button></div><p class="sub" id="completed"></p></section>
<section class="card"><h2>رسالة على شاشة فيمو</h2><label for="message">رسالة قصيرة بالعربي أو بالإنكليزي</label><textarea id="message" maxlength="100" rows="3" placeholder="أنا فخور فيك 💙"></textarea><p class="sub">تظهر الرسالة 15 ثانية بأكبر خط يتّسع لها. Enter لسطر جديد، والتفاف الكلمات تلقائي. لمس الرأس يعرض وجهاً عشوائياً ولا يمسح الرسالة. افتح صفحة الرسائل بزر الروبوت لقراءتها مجدداً. الاتصال المحلي عبر شبكة البيت.</p><div class="row"><button class="primary" id="sendMessage">أرسل لفيمو</button><button id="dismissMessage">إخفاء الرسالة</button></div><p id="lastMessage" class="sub"></p></section>
<section class="card"><h2>روتينك اليومي</h2><p class="sub">التنبيهات يومية ومرئية ومسموعة عند تفعيل الصوت. يحتاج فيمو ضبط الساعة بعد كل إعادة تشغيل؛ تتزامن تلقائياً عند فتح هذه الصفحة. لا تعمل التنبيهات أثناء النوم العميق أو فصل الطاقة.</p><div id="routines"></div><button class="primary" id="saveRoutines">احفظ الروتين</button><p class="sub" id="clock"></p><button id="syncClock">اضبط الساعة من الموبايل</button></section>
<section class="card"><h2>لمسات بسيطة</h2><p class="sub">كل لمسة قصيرة: وجه عشوائي متحرك ونغمة، بدون تغيير المؤقت.<br>لمسة مستمرة 3 ثوانٍ: إطفاء الشاشة فقط أو إيقاظها؛ الشبكة والمؤقت والصوت يستمرون.<br>كبسة قصيرة: وجوه ← فوكس ← رسائل. كبسة طويلة ثانيتين ثم ترك الزر: استعداد عميق؛ التشغيل بكبسة طويلة مماثلة.<br>بعد 30 دقيقة بلا لمس: تنبيه لطيف ثانيتان. بعد 90 دقيقة: تنبيه أوضح خمس ثوانٍ.</p><button id="sleep">إطفاء الشاشة فقط</button><button id="wake">إيقاظ الشاشة</button><details style="margin-top:15px"><summary>فحص الشاشة واللمس</summary><p id="diagnostics" class="sub"></p><button id="calibrate">تهيئة قراءة اللمس من جديد</button><p class="sub">بعد الضغط ارفع إيدك عن الرأس لثلاث ثوانٍ. معايرة حساس اللمس الخارجي تتم داخلياً؛ هذا الزر يعيد تهيئة قراءة اللمسات.</p></details></section>
<footer>تعمل هذه الصفحة دون إنترنت. اتصال الهاتف والروبوت بنفس شبكة البيت مطلوب. لا توجد قراءة لنسبة البطارية لأن حساس جهد البطارية غير موصول.</footer><canvas id="messageCanvas" width="128" height="42"></canvas></main>
<script>
let deviceKey='';try{deviceKey=sessionStorage.getItem('nunoKey')||''}catch{}
const nativeFetch=window.fetch.bind(window);
window.fetch=async function(path,options={}){
  options={...options,headers:{...(options.headers||{}),'X-Device-Key':deviceKey}};
  let response=await nativeFetch(path,options);
  if(response.status===401){
    const value=prompt('أدخل API KEY من Serial Monitor للاتصال الآمن على شبكة المنزل');
    if(value){deviceKey=value.trim();try{sessionStorage.setItem('nunoKey',deviceKey)}catch{};options.headers['X-Device-Key']=deviceKey;response=await nativeFetch(path,options);}
  }
  return response;
};

let initialized=false, busy=false, toastTimer, lastState=null;
const $=id=>document.getElementById(id);
function notice(text,error=false){$('notice').textContent=text;$('notice').style.background=error?'#9a2938':'#183b50';$('notice').style.display='block';clearTimeout(toastTimer);toastTimer=setTimeout(()=>$('notice').style.display='none',5000)}
async function post(path,data){const controller=new AbortController(),t=setTimeout(()=>controller.abort(),6000);try{const r=await fetch(path,{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify(data),signal:controller.signal});const j=await r.json();if(!r.ok||!j.ok)throw Error(j.error||'تعذّر تنفيذ الطلب');return j}finally{clearTimeout(t)}}
async function action(data){try{await post('/api/command',data);await refresh();return true}catch(e){notice(e.message,true);return false}}
function timeText(seconds){return String(Math.floor(seconds/60)).padStart(2,'0')+':'+String(seconds%60).padStart(2,'0')}
function populateRoutines(items){$('routines').replaceChildren();items.forEach((r,i)=>{const div=document.createElement('div');div.className='routine row';const enabled=document.createElement('input');enabled.type='checkbox';enabled.checked=r.enabled;enabled.id='routineEnabled'+i;enabled.setAttribute('aria-label','تفعيل التنبيه '+(i+1));const label=document.createElement('input');label.type='text';label.value=r.label;label.maxLength=18;label.placeholder='DRINK WATER';label.id='routineLabel'+i;label.setAttribute('aria-label','اسم التنبيه بالإنكليزي '+(i+1));const time=document.createElement('input');time.type='time';time.value=String(Math.floor(r.minute/60)).padStart(2,'0')+':'+String(r.minute%60).padStart(2,'0');time.id='routineTime'+i;time.setAttribute('aria-label','وقت التنبيه '+(i+1));div.append(enabled,label,time);$('routines').append(div)});const p=document.createElement('p');p.className='sub';p.textContent='اسم التنبيه على شاشة الروبوت بالإنكليزي، حتى 18 حرفاً. الرسائل في القسم السابق تدعم العربي.';$('routines').append(p)}
async function refresh(){if(busy)return;busy=true;const personalityEpoch=personalityRevision;const c=new AbortController(),t=setTimeout(()=>c.abort(),4000);try{const r=await fetch('/api/state',{cache:'no-store',signal:c.signal});if(!r.ok)throw Error('state');const s=await r.json();lastState=s;$('connection').textContent='متصل · '+s.device;$('connection').classList.remove('error');$('phase').textContent=s.focus.phase==='focus'?'وقت التركيز'+(s.focus.paused?' — متوقف مؤقتاً':''):s.focus.phase==='break'?'وقت الاستراحة'+(s.focus.paused?' — متوقف مؤقتاً':''):'جاهز لجلسة جديدة';$('countdown').textContent=s.focus.phase==='idle'?timeText(Number($('focusMinutes').value||25)*60):timeText(s.focus.remainingSeconds);$('completed').textContent='الجلسات المكتملة منذ آخر تشغيل: '+s.focus.completed;$('pauseFocus').disabled=s.focus.phase==='idle';$('cancelFocus').disabled=s.focus.phase==='idle';$('startFocus').disabled=s.focus.phase!=='idle';$('clock').textContent=s.clock.valid?'ساعة فيمو: '+s.clock.local:'الساعة غير مضبوطة — اضغط زر المزامنة';$('diagnostics').textContent='OLED: '+(s.displayOk?'متصلة':'لم يتم العثور عليها')+' | إشارة اللمس: '+s.touch.raw+' | الحالة: '+(s.touch.ready?(s.touch.pressed?'ملموس':'جاهز'):'ارفع إصبعك')+' | الإصدار: '+s.version;$('lastMessage').textContent=s.message.text?('آخر رسالة: '+s.message.text+(s.message.unread?' — لم تُقرأ':' — قُرئت')):'';applyPersonalityState(s,personalityEpoch);if(!initialized){populateRoutines(s.routines);initialized=true;try{await syncClock(false)}catch(e){notice('اضبط الساعة يدوياً بزر المزامنة',true)}}}catch(e){$('connection').textContent='غير متصل — تحقق من شبكة VIMO';$('connection').classList.add('error')}finally{clearTimeout(t);busy=false}}
async function syncClock(show=true){await post('/api/time',{epoch:Math.floor(Date.now()/1000),offsetMinutes:-new Date().getTimezoneOffset()});if(show)notice('تم ضبط الساعة')}
// Each refresh remembers the selection revision from before its network wait.
// A stale response cannot undo a newer user choice or a completed save.
let personalityRevision=0,personalityPending=false,confirmedPersonality=null;
function applyPersonalityState(state,revision){
  if(revision!==personalityRevision || personalityPending)return;
  if(!['calm','playful','curious'].includes(state.personality))return;
  confirmedPersonality=state.personality;
  if(document.activeElement!==$('personality'))$('personality').value=confirmedPersonality;
  $('personality').disabled=false;
  $('personalityStatus').textContent=state.storageOk?'اختيارك محفوظ بالروبوت، حتى بعد إعادة التشغيل':'ذاكرة الإعدادات غير متاحة';
}
async function savePersonalitySelection(){
  if(personalityPending)return;
  const selected=$('personality').value;
  ++personalityRevision;personalityPending=true;$('personality').disabled=true;
  $('personalityStatus').textContent='عم ينحفظ اختيارك…';
  try{
    await post('/api/command',{action:'personality',value:selected});
    confirmedPersonality=selected;$('personality').value=selected;
    $('personalityStatus').textContent='انحفظ اختيارك بالروبوت';
  }catch(e){
    if(confirmedPersonality)$('personality').value=confirmedPersonality;
    $('personalityStatus').textContent='ما انحفظ التغيير؛ جرّب من جديد';notice(e.message,true);
  }finally{
    ++personalityRevision;personalityPending=false;$('personality').disabled=false;
  }
}

// Rasterize only the lower 128x42 region. Font size is the largest that fits
// all rasterized ink bounds, explicit newlines and whole-word wrapping.
// Raster bounds also include Arabic vowel marks and font-specific overhangs.
let messageMeasureCanvas=null;
function messageLayout(ctx,text,size){
  ctx.font=`bold ${size}px Tahoma, Arial, sans-serif`;
  ctx.textAlign='left';ctx.textBaseline='alphabetic';
  if(!messageMeasureCanvas){messageMeasureCanvas=document.createElement('canvas');messageMeasureCanvas.width=256;messageMeasureCanvas.height=256;}
  const ink=messageMeasureCanvas.getContext('2d',{willReadFrequently:true});
  const lines=[],cache=new Map();
  function metrics(value){
    if(cache.has(value))return cache.get(value);
    const rtl=/[\u0590-\u08ff]/.test(value);
    ctx.direction=rtl?'rtl':'ltr';
    const width=ctx.measureText(value).width;
    const result={text:value,rtl,left:0,right:0,ascent:0,descent:0,width};
    if(value && width<=120){
      ink.font=ctx.font;ink.direction=ctx.direction;ink.textAlign='left';ink.textBaseline='alphabetic';
      ink.fillStyle='#000';ink.fillRect(0,0,256,256);ink.fillStyle='#fff';ink.fillText(value,64,128);
      const pixels=ink.getImageData(0,0,256,256).data;
      let x0=256,y0=256,x1=-1,y1=-1;
      for(let y=0;y<256;++y)for(let x=0;x<256;++x)if(Math.max(pixels[(y*256+x)*4],pixels[(y*256+x)*4+1],pixels[(y*256+x)*4+2])>95){
        x0=Math.min(x0,x);x1=Math.max(x1,x);y0=Math.min(y0,y);y1=Math.max(y1,y);
      }
      if(x1>=0){
        result.left=64-x0;result.right=x1+1-64;
        result.ascent=128-y0;result.descent=y1+1-128;
        result.width=Math.max(width,x1+1-x0);
        if(x0===0 || y0===0 || x1===255 || y1===255)result.width=Infinity;
      }
    }
    cache.set(value,result);return result;
  }
  for(const paragraph of text.replace(/\r\n?/g,'\n').split('\n')){
    const words=paragraph.trim().split(/\s+/).filter(Boolean);
    if(!words.length){lines.push(metrics(''));continue;}
    let line='';
    for(const word of words){
      if(metrics(word).width>120)return null;
      const next=line?line+' '+word:word;
      if(line && metrics(next).width>120){lines.push(metrics(line));line=word;}
      else line=next;
    }
    lines.push(metrics(line));
  }
  const ascent=Math.max(1,...lines.map(l=>l.ascent));
  const descent=Math.max(0,...lines.map(l=>l.descent));
  const advance=Math.max(size*1.10,ascent+descent+2);
  const first=lines[0].text?lines[0].ascent:ascent;
  const last=lines[lines.length-1].text?lines[lines.length-1].descent:descent;
  const height=first+last+(lines.length-1)*advance;
  if(height>38)return null;
  return {size,lines,ascent,descent,advance,height,baseline:2+(38-height)/2+first};
}
function messageBitmap(text){
  if(!text.trim())throw Error('اكتب رسالة أولاً');
  if(new TextEncoder().encode(text).length>400)throw Error('الرسالة طويلة؛ اختصرها شوي');
  const canvas=$('messageCanvas'),ctx=canvas.getContext('2d');
  let layout=null;
  for(let size=64;size>=8;--size){layout=messageLayout(ctx,text,size);if(layout)break;}
  if(!layout)throw Error('الرسالة أو عدد الأسطر أكبر من الشاشة؛ اختصرها شوي');
  ctx.fillStyle='#000';ctx.fillRect(0,0,128,42);ctx.fillStyle='#fff';
  ctx.font=`bold ${layout.size}px Tahoma, Arial, sans-serif`;
  ctx.textAlign='left';ctx.textBaseline='alphabetic';
  layout.lines.forEach((line,i)=>{
    ctx.direction=line.rtl?'rtl':'ltr';
    const x=64+(line.left-line.right)/2;
    ctx.fillText(line.text,x,layout.baseline+i*layout.advance);
  });
  const rgba=ctx.getImageData(0,0,128,42).data,bytes=new Uint8Array(672);
  for(let p=0;p<128*42;p++)if(Math.max(rgba[p*4],rgba[p*4+1],rgba[p*4+2])>95)bytes[p>>3]|=128>>(p&7);
  return btoa(String.fromCharCode(...bytes));
}

$('moods').onclick=e=>{const b=e.target.closest('[data-mood]');if(b)action({action:'mood',value:b.dataset.mood})};
$('personality').onchange=savePersonalitySelection;
$('startFocus').onclick=()=>action({action:'focus_start',minutes:Number($('focusMinutes').value),breakMinutes:Number($('breakMinutes').value)});
$('pauseFocus').onclick=()=>action({action:'focus_pause'});$('cancelFocus').onclick=()=>action({action:'focus_cancel'});
$('sendMessage').onclick=async()=>{try{const text=$('message').value.replace(/\r\n?/g,'\n');if(!text.trim())throw Error('اكتب رسالة أولاً');if(await action({action:'message',text,bitmap:messageBitmap(text),bitmapHeight:42}))notice('وصلت الرسالة لفيمو')}catch(e){notice(e.message,true)}};
$('dismissMessage').onclick=()=>action({action:'message_dismiss'});
$('saveRoutines').onclick=async()=>{try{const routines=Array.from({length:6},(_,i)=>{const time=$('routineTime'+i).value;if(!/^\d{2}:\d{2}$/.test(time))throw Error('اختَر وقتاً لكل تنبيه');const label=$('routineLabel'+i).value.trim();if(!/^[\x20-\x7e]{1,18}$/.test(label))throw Error('اسم التنبيه على الشاشة يجب أن يكون بالإنكليزي من 1 إلى 18 حرفاً');const [h,m]=time.split(':').map(Number);return{enabled:$('routineEnabled'+i).checked,label,minute:h*60+m,days:127}});await post('/api/routines',{routines});notice('انحفظ الروتين')}catch(e){notice(e.message,true)}};
$('syncClock').onclick=()=>syncClock().catch(e=>notice(e.message,true));
$('sleep').onclick=async()=>{await action({action:'sleep'})};
$('wake').onclick=async()=>{await action({action:'wake'})};
$('calibrate').onclick=async()=>{notice('ارفع إيدك عن الرأس الآن');await action({action:'calibrate'})};
refresh();setInterval(refresh,2000);
</script></html>)VIMOPAGE";
