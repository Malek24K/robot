// Execute the shipped page's message rasterizer in real headless Chromium.
// npm install playwright; npx playwright install chromium
// Optional: CHROMIUM_PATH, DEJAVU_BOLD, output directory as first argument.
const fs=require('fs'),path=require('path'),assert=require('assert');
const {chromium}=require('playwright');
async function main(){
 const browser=await chromium.launch({executablePath:process.env.CHROMIUM_PATH||undefined,headless:true,args:['--no-sandbox']});
 try{
 const page=await browser.newPage({viewport:{width:390,height:844}});
 const errors=[];page.on('pageerror',error=>errors.push(String(error)));
 let html=fs.readFileSync(path.join(__dirname,'../VIMO_ESP32C3/WebUI.h'),'utf8').split('R"NUNOPAGE(')[1].split(')NUNOPAGE"')[0];
 html=html.replace('refresh();setInterval(refresh,2000);','');
 await page.setContent(html);
 const font=fs.readFileSync(process.env.DEJAVU_BOLD||'/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf').toString('base64');
 await page.evaluate(async font=>{const face=new FontFace('Tahoma','url(data:font/ttf;base64,'+font+')',{weight:'700'});await face.load();document.fonts.add(face);await document.fonts.ready},font);
 const results=await page.evaluate(()=>{
  const check=(v,m)=>{if(!v)throw Error(m)};
  const cases=['Hi','Hello Nuno','DRINK WATER','first\nsecond','one\n\ntwo','one\r\ntwo','مرحبا','أنا فخور فيك','مرحبا\nيا صديقي','خذ استراحة قصيرة','وقت التركيز 25:00','مرحبا Nuno','أُحِبُّكَ','gypq Aj','نونو جاهز معك اليوم'];
  const records=[];
  for(const text of cases){
   const encoded=messageBitmap(text),bytes=Uint8Array.from(atob(encoded),c=>c.charCodeAt(0));check(bytes.length===672,'Bitmap length');
   const c=$('messageCanvas').getContext('2d');let layout;
   for(let s=64;s>=8;--s){layout=messageLayout(c,text,s);if(layout)break;}
   check(layout,'Layout required');
   for(let s=layout.size+1;s<=64;++s)check(!messageLayout(c,text,s),'Font must be the largest fit');
   check(layout.lines.every(l=>l.width<=120),'Word wrap width');
   let minX=128,minY=42,maxX=-1,maxY=-1;
   for(let y=0;y<42;++y)for(let x=0;x<128;++x)if(bytes[(y*128+x)>>3]&(128>>(x&7))){minX=Math.min(x,minX);maxX=Math.max(x,maxX);minY=Math.min(y,minY);maxY=Math.max(y,maxY)}
   check(maxX>=0,'Visible ink required');check(minX>=3&&maxX<=124&&minY>=1&&maxY<=40,'Margins '+JSON.stringify({text,minX,maxX,minY,maxY}));
   check(Math.abs((minY+maxY)/2-20.5)<3,'Centered ink '+text);
   const lines=layout.lines.map(l=>l.text);
   if(text==='first\nsecond')check(JSON.stringify(lines)==='["first","second"]','Explicit lines');
   if(text==='one\n\ntwo')check(JSON.stringify(lines)==='["one","","two"]','Blank line');
   if(text==='one\r\ntwo')check(JSON.stringify(lines)==='["one","two"]','CRLF');
   records.push({text,font:layout.size,lines,bounds:[minX,minY,maxX,maxY],encoded});
  }
  for(const text of ['\n'.repeat(12)+'Hello','W'.repeat(100),' ']){
   let refused=false;try{messageBitmap(text)}catch(e){refused=true}check(refused,'Oversize/empty message must be refused');
  }
  check(document.documentElement.scrollWidth<=390,'Mobile page overflow');
  return records;
 });
 assert.deepEqual(errors,[]);
 const out=process.argv[2];if(out)fs.mkdirSync(out,{recursive:true});
 results.forEach((r,i)=>{if(out)fs.writeFileSync(path.join(out,'message_'+i+'.bin'),Buffer.from(r.encoded,'base64'));delete r.encoded;console.log(JSON.stringify(r))});
 console.log('PASS: Chromium '+browser.version()+'; '+results.length+' Arabic/Latin raster cases, newlines, whole words, maximum font, centering, margins, rejection and mobile width.');
 }finally{await browser.close()}
}
main().catch(e=>{console.error(e);process.exitCode=1});
