import assert from 'node:assert/strict';
import { createServer } from 'node:http';
import { readFile, mkdir } from 'node:fs/promises';
await mkdir('audit-shots',{recursive:true});
import { chromium, webkit } from 'playwright';
const html=await readFile(new URL('./index.html',import.meta.url),'utf8');
const worker=await readFile(new URL('./sw.js',import.meta.url),'utf8');
let servedBuild='a'.repeat(40),checks=0,failManifest=false,staleOnce=false,authRequired=false;
const server=createServer((req,res)=>{
 if(authRequired){res.writeHead(302,{Location:'/login'});res.end();return}
 if(req.url.startsWith('/sw.js')){res.setHeader('content-type','application/javascript');res.setHeader('cache-control','no-store');res.end(worker.replaceAll('__G_ALARM_BUILD__',servedBuild));return}
 if(req.url.startsWith('/version.json')){checks++;res.setHeader('content-type','application/json');if(failManifest){res.statusCode=503;res.end('{}');return}res.end(JSON.stringify({build:servedBuild}));return}
 res.setHeader('content-type','text/html; charset=utf-8');res.setHeader('cache-control','no-store');
 const stale=staleOnce&&new URL(req.url,'http://localhost').searchParams.has('_v');
 if(stale)staleOnce=false;
 res.end(html.replaceAll('__G_ALARM_BUILD__',stale?'a'.repeat(40):servedBuild));
});
await new Promise(r=>server.listen(0,'127.0.0.1',r));
const url='http://127.0.0.1:'+server.address().port;
let count=0;
async function auditVisual(page, screen) {
 const result=await page.evaluate(()=>{
  const visible=node=>{const r=node.getBoundingClientRect(),s=getComputedStyle(node);return r.width>0&&r.height>0&&s.visibility!=='hidden'&&s.display!=='none'&&!node.closest('dialog:not([open])')};
  const ids=[...document.querySelectorAll('[id]')].map(n=>n.id),bad=[];
  if(new Set(ids).size!==ids.length)bad.push('duplicate IDs');
  for(const s of document.querySelectorAll('svg')){
   if(!visible(s))continue;
   const box=s.viewBox.baseVal;
   let b;try{b=s.getBBox()}catch{bad.push('SVG getBBox failed');continue}
   if(!(box.width>0&&box.height>0&&b.width>0&&b.height>0))bad.push('empty SVG '+s.outerHTML.slice(0,150));
   if(b.x<box.x-0.1||b.y<box.y-0.1||b.x+b.width>box.x+box.width+0.1||b.y+b.height>box.y+box.height+0.1)bad.push('SVG outside viewBox '+s.outerHTML.slice(0,150));
  }
  for(const n of document.querySelectorAll('button')){
   if(!visible(n)||n.getAttribute('aria-hidden')==='true')continue;
   if(!n.getAttribute('aria-label')&&!n.textContent.trim()&&!n.getAttribute('aria-labelledby'))bad.push('unnamed button '+n.outerHTML.slice(0,150));
  }
  const d=document.querySelector('dialog[open]');
  if(d){const r=d.getBoundingClientRect();if(r.left<-1||r.right>innerWidth+1||r.top<-1||r.bottom>innerHeight+1||d.scrollWidth>d.clientWidth+1)bad.push('dialog overflow '+d.id)}
  else if(document.documentElement.scrollWidth>innerWidth+1)bad.push('page horizontal overflow');
  return {bad,icons:[...document.querySelectorAll('svg')].filter(visible).length};
 });
 assert.deepEqual(result.bad,[],screen+': '+JSON.stringify(result));
 assert(result.icons>0||screen.includes('dialog'),screen+' no icons');
}
try {
for(const [name,engine] of [['Chromium',chromium],['WebKit',webkit]]){
const browser=await engine.launch({headless:true});
try {
for(const width of [320,375,393,430,768]){
const ctx=await browser.newContext({viewport:{width,height:width===320?568:844},isMobile:true,hasTouch:true,deviceScaleFactor:2});
const page=await ctx.newPage();const errors=[];page.on('pageerror',e=>errors.push(e.message));
await page.goto(url);
await auditVisual(page,'home '+name+' '+width);
assert.equal(await page.locator('.alarm').count(),2);
assert.notEqual(await page.locator('#nextClock').innerText(),'—');
assert.equal(await page.locator('#command svg').count(),2);
await page.locator('#sleepOpen').click();
await auditVisual(page,'sleep dialog');
assert.equal(await page.locator('#sleepMinutes').inputValue(),'480');
assert.match(await page.locator('#sleepPlan').innerText(),/Подъём/);
await page.locator('#sleepMinutes').selectOption('450');
await page.locator('#sleepPreparation').selectOption('20');
await page.locator('#sleepForm .save').click();
await page.reload();await page.locator('#sleepOpen').click();
assert.equal(await page.locator('#sleepMinutes').inputValue(),'450');
assert.equal(await page.locator('#sleepPreparation').inputValue(),'20');
const planned=await page.evaluate(()=>{const now=new Date(2026,11,7,22,0);const plan=sleepPlan(now,{minutes:480,preparation:15});return {wake:plan.wake.getTime(),delta:(plan.wake-plan.bedtime)/60000,available:plan.available}});
assert.equal(planned.delta,495);assert.equal(planned.available,480);
await page.locator('#sleepClose').click();
await page.locator('#diagnosticOpen').click();
await auditVisual(page,'diagnostic dialog');
assert.match(await page.locator('#diagnosticReport').innerText(),/Согласован/);
assert.match(await page.locator('#diagnosticReport').innerText(),/Не проверяются в браузере/);
await page.locator('#diagnosticClose').click();
await page.locator('#command').click();await page.locator('#commandText').fill('Джи, план сна');await page.locator('#commandForm .save').click();
assert.equal(await page.locator('#sleepDialog').isVisible(),true);await page.locator('#sleepClose').click();
await page.locator('#command').click();await page.locator('#commandText').fill('на 07:30 по будням');await page.locator('#commandForm .save').click();
assert.equal(await page.locator('#time').inputValue(),'07:30');assert.equal(await page.locator('#days input:checked').count(),5);
await page.locator('#close').click();
assert.equal(await page.locator('.alarm').count(),2);
assert.equal(await page.evaluate(()=>localStorage.getItem(key)),null);
assert.equal(await page.locator('.next-card .g-inline-icon').count(),1);
const design=await page.evaluate(()=>({palette:getComputedStyle(document.documentElement).getPropertyValue('--g-depth').trim(),card:getComputedStyle(document.querySelector('.alarm')).backgroundImage,overflow:document.documentElement.scrollWidth>innerWidth}));
assert.equal(design.palette,'#294762');assert.match(design.card,/gradient/);assert.equal(design.overflow,false);
const motion=await page.evaluate(()=>{
 const style=getComputedStyle(document.documentElement);
 return {width:parseFloat(style.getPropertyValue('--g-swipe-width')),deleteMs:parseFloat(style.getPropertyValue('--g-motion-delete')),collapseMs:parseFloat(style.getPropertyValue('--g-motion-collapse')),jsWidth:G_MOTION.swipeWidth,jsDelete:G_MOTION.deleteMs,jsCollapse:G_MOTION.collapseMs,half:wheelDelta(0,16,32),negative:wheelDelta(0,-16,32),big:wheelDelta(0,3200,32)}
});
assert.equal(motion.width,motion.jsWidth);assert.equal(motion.deleteMs,motion.jsDelete);assert.equal(motion.collapseMs,motion.jsCollapse);
assert.deepEqual(motion.half,{steps:-1,offset:-16});assert.deepEqual(motion.negative,{steps:0,offset:-16});assert.deepEqual(motion.big,{steps:-100,offset:0});
assert.equal(await page.locator('#weatherTemp').innerText(),'—°');
const periods=await page.evaluate(()=>[0,6,13,20].map(hour=>{header(new Date(2026,11,7,hour));return document.querySelector('#weatherIsland').dataset.period}));
assert.deepEqual(periods,['night','morning','day','evening']);
await page.route('https://geocoding-api.open-meteo.com/**',r=>r.fulfill({json:{results:[{name:'Тестовый город',latitude:59.9,longitude:30.3,country:'Россия'}]}}));
await page.route('https://api.open-meteo.com/**',r=>r.fulfill({json:{current:{temperature_2m:-3,weather_code:71,time:Math.floor(Date.now()/1000)},current_units:{temperature_2m:'°C'}}}));
await page.locator('#weatherOpen').click();
await auditVisual(page,'weather dialog');
await page.locator('#weatherQuery').fill('Тест');
await page.locator('#weatherSearch').click();
await page.locator('#weatherResults button').first().click();
await page.waitForFunction(()=>document.querySelector('#weatherError').textContent==='Погода обновлена');
await page.locator('#weatherClose').click();
assert.equal(await page.locator('#weatherTemp').innerText(),'-3°');
assert.equal(await page.locator('#weatherCondition').innerText(),'Снег');
await page.reload();
assert.equal(await page.locator('#weatherTemp').innerText(),'-3°');
await page.evaluate(()=>renderWeather(Date.now()+3600000));
assert.equal(await page.locator('#weatherTemp').innerText(),'—°');
await page.evaluate(()=>renderWeather());
if(width===393){
 const endpoint='https://api.open-meteo.com/v1/forecast';
 await page.unroute('https://api.open-meteo.com/**');
 await page.route('https://api.open-meteo.com/**',r=>r.fulfill({contentType:'application/json',body:JSON.stringify({padding:'x'.repeat(131073)})}));
 assert.equal(await page.evaluate(async url=>{try{await weatherJSON(new URL(url));return false}catch{return true}},endpoint),true);
 assert.equal(await page.evaluate(async()=>{try{await weatherJSON(new URL('https://example.com/'));return false}catch{return true}}),true);
 await page.unroute('https://api.open-meteo.com/**');
 // WebKit's interception API cannot synthesize 3xx. Verify the exact
 // fetch options and redirect rejection using a fetch stub in both engines.
 assert.deepEqual(await page.evaluate(async url=>{
  const original=window.fetch;let options;
  window.fetch=async (target,init)=>{options={redirect:init.redirect,credentials:init.credentials,referrerPolicy:init.referrerPolicy};throw new TypeError('redirect rejected')};
  try{await weatherJSON(new URL(url));return {rejected:false,options}}
  catch{return {rejected:true,options}}
  finally{window.fetch=original}
 },endpoint),{rejected:true,options:{redirect:'error',credentials:'omit',referrerPolicy:'no-referrer'}});
 if(name==='Chromium'){
  await page.route('https://api.open-meteo.com/**',r=>r.fulfill({status:302,headers:{location:'https://example.com/'}}));
  assert.equal(await page.evaluate(async url=>{try{await weatherJSON(new URL(url));return false}catch{return true}},endpoint),true);
 }
 await page.unroute('https://api.open-meteo.com/**');
}
const scheduling=await page.evaluate(()=>{
 const now=new Date(2026,11,7,8,0);
 const a={id:'a',time:'07:00',days:[0],enabled:true,label:'a'};
 const b={id:'b',time:'09:00',days:[],enabled:false,label:'b'};
 const weekly=nextOccurrence(a,now),disabled=nextOccurrence(b,now);
 return {day:weekly.getDate(),hour:weekly.getHours(),disabled};
});
assert.deepEqual(scheduling,{day:14,hour:7,disabled:null});
const home=await page.evaluate(()=>{const box=s=>document.querySelector(s).getBoundingClientRect();const a=box('.section-head'),b=box('.plus'),c=box('.alarm'),d=box('.plus svg'),e=box('.section-head h2');return {overflow:document.documentElement.scrollWidth>innerWidth,right:Math.abs(b.right-c.right),center:Math.abs((b.top+b.height/2)-(e.top+e.height/2)),glyph:Math.abs((b.left+b.width/2)-(d.left+d.width/2))+Math.abs((b.top+b.height/2)-(d.top+d.height/2))}});
assert(!home.overflow && home.right<2 && home.center<2 && home.glyph<2,JSON.stringify(home));
await page.locator('#generalOpen').click();
await auditVisual(page,'settings dialog');
await page.locator('#generalSnooze').selectOption('15');
await page.locator('#generalForm .save').click();
await page.locator('#add').click();
const dialog=await page.locator('#editor').evaluate(d=>{const r=d.getBoundingClientRect(),fields=[...d.querySelectorAll('input[type=time],input[type=text],select')].map(e=>e.getBoundingClientRect());return {contained:fields.every(f=>f.left>=r.left&&f.right<=r.right-8),center:Math.abs(r.left+r.width/2-innerWidth/2),overflow:d.scrollWidth>d.clientWidth+1}});
assert(dialog.contained && dialog.center<2 && !dialog.overflow,JSON.stringify(dialog));
assert.equal(await page.locator('#remove').isVisible(),false);
const editorGeometry=()=>page.locator('#editor').evaluate(d=>[...d.querySelectorAll('.editor-top,.editor-module,.editor-actions,#close,.editor-done,.time-wheels')].map(n=>{const r=n.getBoundingClientRect();return {className:n.className,x:r.x,y:r.y,w:r.width,h:r.height}}));
const newGeometry=await editorGeometry();
const originalDigit=await page.locator('#hourWheel .wheel-digit.current').elementHandle();
await page.locator('#hourWheel').press('ArrowUp');
assert.equal(await originalDigit.evaluate(n=>n.isConnected),true,'wheel digits must be reused');
await page.locator('#hourWheel').press('ArrowDown');
await originalDigit.dispose();
await auditVisual(page,'new editor');
assert.equal(await page.locator('#editor .editor-module').count(),4);
assert.equal(await page.locator('#editor .editor-done').isVisible(),true);
assert.equal(await page.locator('#close').evaluate(n=>getComputedStyle(n).backgroundColor),'rgb(229, 45, 80)');
assert.equal(await page.locator('#close svg').evaluate(n=>getComputedStyle(n).stroke),'rgb(255, 255, 255)');
assert.equal(await page.locator('#close').evaluate(n=>getComputedStyle(n).backgroundImage),'none');
assert.equal(await page.locator('#editor button[type=submit]').count(),1);
assert(await page.evaluate(()=>{const a=getComputedStyle(document.body),b=getComputedStyle(document.querySelector('#editor'));return a.backgroundImage===b.backgroundImage&&a.backgroundColor===b.backgroundColor}),'Editor background must match home');
const full=await page.locator('#editor').evaluate(d=>{const r=d.getBoundingClientRect();return {x:r.x,y:r.y,w:r.width,h:r.height,vw:innerWidth,vh:innerHeight}});
assert(Math.abs(full.x)<2&&Math.abs(full.y)<2&&Math.abs(full.w-full.vw)<2&&Math.abs(full.h-full.vh)<2,JSON.stringify(full));
await page.evaluate(()=>setWheelTime('23:59'));
await page.locator('#hourWheel').press('ArrowUp');await page.locator('#minuteWheel').press('ArrowUp');
assert.equal(await page.locator('#time').inputValue(),'00:00');
await page.locator('#hourWheel').press('ArrowDown');await page.locator('#minuteWheel').press('ArrowDown');
assert.equal(await page.locator('#time').inputValue(),'23:59');
const wheel=await page.locator('#minuteWheel').boundingBox();
const step=await page.locator('#minuteWheel .wheel-digit.current').evaluate(n=>n.getBoundingClientRect().height);
assert(wheel.height/step>=2.3, 'Adjacent digits must be substantially visible');assert(wheel.width>=100,'Wide touch zone');
const hero=await page.locator('.time-module').boundingBox();const nameCard=await page.locator('.name-module').boundingBox();
assert(hero.height>nameCard.height&&hero.y+hero.height<=nameCard.y+1,'Time island must be larger and above settings');
await page.mouse.move(wheel.x+wheel.width/2,wheel.y+wheel.height/2);await page.mouse.down();await page.mouse.move(wheel.x+wheel.width/2,wheel.y+wheel.height/2-step,{steps:6});await page.mouse.up();
assert.equal(await page.locator('#time').inputValue(),'23:00');
assert.equal(await page.locator('#editor .setting-label svg').count(),3);assert.equal(await page.locator('#editor #snooze').count(),0);
const fit=await page.locator('#editor').evaluate(d=>({scroll:d.scrollHeight-d.clientHeight,form:d.querySelector('form').getBoundingClientRect().bottom,edge:d.getBoundingClientRect().bottom}));
assert(fit.scroll<=1&&fit.form<=fit.edge+1,JSON.stringify(fit));
assert.equal(await page.locator('#enabled').getAttribute('role'),'switch');
await page.locator('#enabled').uncheck();
assert.equal(await page.locator('#enabled').isChecked(),false);
await page.locator('#enabled').check();
await page.locator('[data-preset="weekend"]').click();
assert.deepEqual(await page.locator('#days input:checked').evaluateAll(ns=>ns.map(n=>Number(n.value))),[5,6]);
assert.equal(await page.locator('[data-preset="weekend"]').getAttribute('aria-pressed'),'true');
await page.locator('[data-preset="daily"]').click();
assert.equal(await page.locator('#days input:checked').count(),7);
await page.locator('[data-preset="once"]').click();
assert.equal(await page.locator('#days input:checked').count(),0);
assert.equal(await page.locator('[data-preset="once"]').getAttribute('aria-pressed'),'true');
await page.evaluate(()=>setWheelTime('06:45'));await page.locator('#name').fill('Проверка');
await page.locator('#days input').first().check();
await page.locator('#form .editor-done').click();
assert.equal(await page.locator('.alarm').count(),3);
const added=page.locator('.alarm').filter({hasText:'Проверка'});
assert.match(await added.innerText(),/06:45/);assert.match(await added.innerText(),/15 мин/);
await added.getByRole('switch').click();assert.equal(await added.getByRole('switch').getAttribute('aria-checked'),'false');
await page.reload();assert.equal(await added.getByRole('switch').getAttribute('aria-checked'),'false');
await added.locator('.edit').click();
const existingFit=await page.locator('#editor').evaluate(d=>({scroll:d.scrollHeight-d.clientHeight,deleteBottom:d.querySelector('#remove').getBoundingClientRect().bottom,edge:d.getBoundingClientRect().bottom}));
assert(existingFit.scroll<=1&&existingFit.deleteBottom<=existingFit.edge+1,JSON.stringify(existingFit));
const existingGeometry=await editorGeometry();
await auditVisual(page,'existing editor');
assert.equal(existingGeometry.length,newGeometry.length);
for(let i=0;i<newGeometry.length;i++)for(const key of ['x','y','w','h'])assert(Math.abs(newGeometry[i][key]-existingGeometry[i][key])<1,JSON.stringify({width,key,new:newGeometry[i],existing:existingGeometry[i]}));
await page.locator('#locked').check();
await page.locator('#editor .editor-done').click();
assert.equal(await added.locator('.lock-mark').count(),1);
assert.equal(await added.locator('.lock-mark').evaluate(n=>getComputedStyle(n).color),'rgb(229, 45, 80)');
await added.scrollIntoViewIfNeeded();
const lockedBox=await added.boundingBox();await page.mouse.move(lockedBox.x+lockedBox.width*.5,lockedBox.y+lockedBox.height*.5);await page.mouse.down();await page.mouse.move(lockedBox.x+lockedBox.width*.5-70,lockedBox.y+lockedBox.height*.5,{steps:5});await page.mouse.up();
assert.equal(await added.locator('..').evaluate(n=>n.classList.contains('revealed')),false);
if(await page.locator('#editor').isVisible())await page.locator('#close').click();
await page.reload();
assert.equal(await added.locator('.lock-mark').count(),1);
assert.equal(await page.evaluate(()=>deleteAlarm(records.find(a=>a.label==='Проверка').id)),false);
await added.locator('.edit').click();
assert.equal(await page.locator('#remove').isDisabled(),true);
assert.equal(await page.locator('#locked').isChecked(),true);
await page.locator('#locked').uncheck();
await page.locator('#name').fill('Изменено');await page.locator('#form .editor-done').click();
const edited=page.locator('.alarm').filter({hasText:'Изменено'});assert.equal(await edited.count(),1);
await edited.scrollIntoViewIfNeeded();
const touchSwipe=async(locator,dx,dy=0,cancel=false,releaseDx=dx)=>{
 return locator.evaluate((node,{dx,dy,cancel,releaseDx})=>{
  const shell=node.parentElement,box=node.getBoundingClientRect(),x=box.left+box.width*.55,y=box.top+box.height*.5;
  const event=(type,px,py,ended=false)=>{
   const point={identifier:21,target:node,clientX:px,clientY:py};
   let e;
   try { const v=new Touch(point);e=new TouchEvent(type,{bubbles:true,cancelable:true,touches:ended?[]:[v],changedTouches:[v]}); }
   catch { e=new Event(type,{bubbles:true,cancelable:true});Object.defineProperties(e,{touches:{value:ended?[]:[point]},changedTouches:{value:[point]}}); }
   node.dispatchEvent(e);return e.defaultPrevented;
  };
  event('touchstart',x,y);const prevented=event('touchmove',x+dx,y+dy);
  const mid=new DOMMatrix(getComputedStyle(node).transform).m41;
  const red=getComputedStyle(shell.querySelector('.swipe-delete')).backgroundColor;const opacity=getComputedStyle(shell.querySelector('.swipe-delete')).opacity;
  event(cancel?'touchcancel':'touchend',x+releaseDx,y+dy,true);
  return {prevented,mid,red,opacity,settledRed:getComputedStyle(shell.querySelector('.swipe-delete')).backgroundColor,open:shell.classList.contains('revealed'),removed:shell.classList.contains('removing')};
 },{dx,dy,cancel,releaseDx});
};
let gesture=await touchSwipe(edited,-55,0,true);assert.equal(gesture.open,false);assert.equal(gesture.prevented,true);
gesture=await touchSwipe(edited,-4,40);assert.equal(gesture.prevented,false);assert.equal(gesture.open,false);
gesture=await touchSwipe(edited,-50);assert.equal(gesture.red,'rgb(229, 45, 80)');assert.equal(gesture.opacity,'1');assert.equal(gesture.settledRed,gesture.red);assert.equal(gesture.prevented,true);assert(Math.abs(gesture.mid+50)<2,JSON.stringify(gesture));assert.equal(gesture.open,true);
await page.waitForFunction(()=>Math.abs(new DOMMatrix(getComputedStyle(document.querySelector('.alarm-shell.revealed .alarm')).transform).m41+86)<1);
gesture=await touchSwipe(edited,55);assert.equal(gesture.open,false);
await page.waitForFunction(()=>Math.abs(new DOMMatrix(getComputedStyle([...document.querySelectorAll('.alarm')].find(n=>n.textContent.includes('Изменено'))).transform).m41)<1);
for(let attempt=0;attempt<3;attempt++){
 gesture=await touchSwipe(edited,-55);assert.equal(gesture.open,true);assert(Math.abs(gesture.mid+55)<2);
 await page.waitForFunction(()=>Math.abs(new DOMMatrix(getComputedStyle(document.querySelector('.alarm-shell.revealed .alarm')).transform).m41+86)<1);
 gesture=await touchSwipe(edited,50);assert.equal(gesture.open,false);
 await page.waitForFunction(()=>Math.abs(new DOMMatrix(getComputedStyle([...document.querySelectorAll('.alarm')].find(n=>n.textContent.includes('Изменено'))).transform).m41)<1);
}
if(name==='Chromium'){
 const cdp=await ctx.newCDPSession(page);
 const box=await edited.boundingBox(),x=Math.round(box.x+box.width*.55),y=Math.round(box.y+box.height*.5);
 await cdp.send('Input.dispatchTouchEvent',{type:'touchStart',touchPoints:[{x,y}]});
 for(let i=1;i<=8;i++)await cdp.send('Input.dispatchTouchEvent',{type:'touchMove',touchPoints:[{x:x-i*9,y}]});
 await cdp.send('Input.dispatchTouchEvent',{type:'touchEnd',touchPoints:[]});
 assert.equal(await edited.locator('..').evaluate(n=>n.classList.contains('revealed')),true);
 await page.evaluate(()=>showSwipe(null));
 await page.waitForFunction(()=>Math.abs(new DOMMatrix(getComputedStyle([...document.querySelectorAll('.alarm')].find(n=>n.textContent.includes('Изменено'))).transform).m41)<1);
 await cdp.detach();
}
const swipeBox=await edited.boundingBox();await page.mouse.move(swipeBox.x+swipeBox.width*.6,swipeBox.y+swipeBox.height*.5);await page.mouse.down();await page.mouse.move(swipeBox.x+swipeBox.width*.6-100,swipeBox.y+swipeBox.height*.5,{steps:8});await page.mouse.up();
const swipe=edited.locator('..').locator('.swipe-delete');assert.equal(await swipe.isVisible(),true);await swipe.click();await edited.waitFor({state:'detached'});assert.equal(await page.locator('.alarm').count(),2);
await page.locator('#add').click();await page.locator('#name').fill('Длинный свайп');await page.locator('#form .editor-done').click();
const longCard=page.locator('.alarm').filter({hasText:'Длинный свайп'});await longCard.scrollIntoViewIfNeeded();
const fullWidth=await longCard.evaluate(n=>n.parentElement.clientWidth);
gesture=await touchSwipe(longCard,-fullWidth*.7,0,true);assert.equal(gesture.red,'rgb(229, 45, 80)');assert.equal(gesture.settledRed,gesture.red);assert.equal(gesture.opacity,'1');assert.equal(gesture.removed,false);assert.equal(await longCard.count(),1);
await page.waitForFunction(()=>Math.abs(new DOMMatrix(getComputedStyle([...document.querySelectorAll('.alarm')].find(n=>n.textContent.includes('Длинный свайп'))).transform).m41)<1);
gesture=await touchSwipe(longCard,-fullWidth*.5);assert.equal(gesture.removed,false,JSON.stringify({fullWidth,gesture}));assert.equal(gesture.open,true);
assert.equal(await page.evaluate(()=>[280,281,320,321,393,430,768].every(w=>!shouldFullSwipe(w/2,w)&&!shouldFullSwipe(w/2+1,w)&&shouldFullSwipe(w/2+2,w))),true);
await page.evaluate(()=>showSwipe(null));
await page.waitForFunction(()=>Math.abs(new DOMMatrix(getComputedStyle([...document.querySelectorAll('.alarm')].find(n=>n.textContent.includes('Длинный свайп'))).transform).m41)<1);
gesture=await touchSwipe(longCard,-fullWidth*.7,0,false,-fullWidth*.4);assert.equal(gesture.removed,false,'Returning below midpoint before release must not delete');assert.equal(gesture.open,true);
await page.evaluate(()=>showSwipe(null));
await page.waitForFunction(()=>Math.abs(new DOMMatrix(getComputedStyle([...document.querySelectorAll('.alarm')].find(n=>n.textContent.includes('Длинный свайп'))).transform).m41)<1);
gesture=await touchSwipe(longCard,-fullWidth*.5-3);assert.equal(gesture.red,'rgb(229, 45, 80)');assert.equal(gesture.settledRed,gesture.red);assert.equal(gesture.removed,true,JSON.stringify({fullWidth,gesture}));
assert.equal(await page.evaluate(()=>JSON.parse(localStorage.getItem(key)).some(a=>a.label==='Длинный свайп')),false);
await longCard.waitFor({state:'detached'});assert.equal(await page.locator('.alarm').count(),2);
await page.locator('#command').click();await auditVisual(page,'command dialog');await page.locator('#commandText').fill('на 07:30 или 08:00');await page.locator('#commandForm .save').click();assert(await page.locator('#commandError').innerText());
await page.locator('#commandText').fill('на 07:30');await page.locator('#commandForm .save').click();assert.equal(await page.locator('#time').inputValue(),'07:30');await page.locator('#close').click();
assert.equal(await page.locator('.alarm').count(),2);assert.deepEqual(errors,[]);
assert.equal(await page.evaluate(()=>parsePreviewCommand('на 07:30\nпо будням')),null);
assert.equal(await page.evaluate(()=>{try{decodeArchive(JSON.stringify([{id:'x',time:'07:00',label:'x',days:[9],enabled:true}]));return false}catch{return true}}),true);
if(width===393){await page.evaluate(()=>scrollTo(0,0));await page.screenshot({path:'audit-shots/'+name+'-home.png',fullPage:true});await page.locator('#add').click();await page.locator('#editorTitle').focus();const shot=await page.screenshot({path:'audit-shots/'+name+'-editor.png',animations:'disabled',caret:'hide'});const repeated=await page.screenshot({animations:'disabled',caret:'hide'});assert(shot.equals(repeated),'Editor screenshot must be stable in identical state');await page.locator('#close').click()}
await ctx.close();count++;console.log('PASS '+name+' '+width+'px');
}
// Update checks: unchanged build, unavailable server, defer while editing, preserve data.
servedBuild='a'.repeat(40);checks=0;failManifest=false;
const ctx=await browser.newContext({viewport:{width:393,height:844},isMobile:true,hasTouch:true});
const page=await ctx.newPage();
await page.goto(url);
await page.waitForFunction(()=>document.querySelector('#updateStatus').textContent.includes('10 с'));
const before=checks;
await page.waitForRequest(r=>r.url().includes('/version.json'),{timeout:15000});
assert(checks>=before);
assert(!new URL(page.url()).searchParams.has('_v'));
await page.locator('#add').click();
await page.locator('#name').fill('Сохранить при обновлении');
await page.evaluate(()=>setWheelTime('06:20'));
failManifest=true;
await page.evaluate(()=>checkUpdate());
assert.equal(await page.locator('#editor').isVisible(),true);
assert.equal(await page.locator('#name').inputValue(),'Сохранить при обновлении');
failManifest=false;servedBuild='b'.repeat(40);
await page.evaluate(()=>checkUpdate());
await page.waitForFunction(()=>document.querySelector('#updateStatus').textContent==='Доступно обновление');
assert.equal(await page.locator('#editor').isVisible(),true);
assert(!new URL(page.url()).searchParams.has('_v'));
await Promise.all([page.waitForURL(u=>u.searchParams.get('_v')==='b'.repeat(40)),page.locator('#form .editor-done').click()]);
await page.waitForFunction(()=>document.querySelector('meta[name="g-alarm-build"]').content==='b'.repeat(40));
assert.equal(await page.locator('.alarm').filter({hasText:'Сохранить при обновлении'}).count(),1);
// A newer archive written by another tab must survive automatic reload.
const other=await ctx.newPage();await other.goto(url);
await other.evaluate(()=>{const list=JSON.parse(localStorage.getItem(key));list.push({id:'other-tab',time:'12:00',label:'Другая вкладка',days:[],enabled:false,snooze:0});localStorage.setItem(key,JSON.stringify(list))});
servedBuild='c'.repeat(40);
await page.evaluate(()=>checkUpdate());
await page.waitForURL(u=>u.searchParams.get('_v')==='c'.repeat(40));
await page.waitForFunction(()=>document.querySelector('meta[name="g-alarm-build"]').content==='c'.repeat(40));
assert.equal(await page.locator('.alarm').filter({hasText:'Другая вкладка'}).count(),1);
// A stale editor must not overwrite data saved by another tab.
 const stale=await ctx.newPage();await stale.goto(url);
 await stale.locator('#add').click();await stale.locator('#name').fill('Старый черновик');
 await other.evaluate(()=>{const list=JSON.parse(localStorage.getItem(key));list.push({id:'protected-other',time:'13:00',label:'Новая запись',days:[],enabled:false,locked:true,snooze:0});localStorage.setItem(key,JSON.stringify(list))});
 await stale.locator('#form .editor-done').click();
 assert.equal(await stale.locator('#editor').isVisible(),true);
 assert.equal(await stale.evaluate(()=>JSON.parse(localStorage.getItem(key)).some(a=>a.id==='protected-other'&&a.locked)),true);
 assert.equal(await stale.evaluate(()=>JSON.parse(localStorage.getItem(key)).some(a=>a.label==='Старый черновик')),false);
 await stale.evaluate(()=>localStorage.setItem(key,'{broken'));
 await stale.reload();assert.equal(await stale.locator('.alarm').count(),0);
 await stale.locator('#add').click();await stale.locator('#form .editor-done').click();
 assert.equal(await stale.evaluate(()=>localStorage.getItem(key)),'{broken');
 await ctx.close();
console.log('PASS '+name+' auto-update, offline and editing preservation; newer archive retained');
// Lifecycle: no hidden/offline polling, cancel in-flight checks, recover without replacing data.
servedBuild='a'.repeat(40);failManifest=false;authRequired=false;
const powerCtx=await browser.newContext({viewport:{width:393,height:844},isMobile:true,hasTouch:true});
const power=await powerCtx.newPage();await power.goto(url);
const powerErrors=[];power.on('pageerror',e=>powerErrors.push(e.message));
const lifecycle=()=>power.evaluate(()=>({ui:uiTimer!==null,update:updateTimer!==null,failures:updateFailures,delay:updateDelay()}));
assert.deepEqual(await lifecycle(),{ui:true,update:true,failures:0,delay:10000});
assert.equal(await power.evaluate(()=>{const d=new Date(2026,11,8,7);header(d);const svg=$('dayicon').firstElementChild;header(d);return svg===$('dayicon').firstElementChild}),true);
await power.evaluate(()=>{Object.defineProperty(document,'visibilityState',{configurable:true,get:()=> 'hidden'});document.dispatchEvent(new Event('visibilitychange'))});
assert.deepEqual(await lifecycle(),{ui:false,update:false,failures:0,delay:10000});
const hiddenChecks=checks;await power.evaluate(()=>checkUpdate());assert.equal(checks,hiddenChecks);
await power.evaluate(()=>{delete document.visibilityState;document.dispatchEvent(new Event('visibilitychange'))});
await power.waitForFunction(()=>uiTimer!==null&&updateTimer!==null&&!checking);
await power.evaluate(()=>{Object.defineProperty(navigator,'onLine',{configurable:true,get:()=>false});window.dispatchEvent(new Event('offline'))});
assert.equal((await lifecycle()).update,false);
const offlineChecks=checks;await power.evaluate(()=>checkUpdate());assert.equal(checks,offlineChecks);
assert.equal(await power.locator('#updateStatus').innerText(),'Нет связи с сервером обновлений');
await power.evaluate(()=>{window.dispatchEvent(new Event('pagehide'));window.dispatchEvent(new PageTransitionEvent('pageshow',{persisted:true}))});
assert.equal((await lifecycle()).update,false);
assert.equal(await power.locator('#updateStatus').innerText(),'Нет связи с сервером обновлений');
await power.evaluate(()=>{delete navigator.onLine;window.dispatchEvent(new Event('online'))});
await power.waitForFunction(()=>updateTimer!==null&&!checking);
// A network failure must increase the delay, and successful checks reset it.
await power.route('**/version.json?*',r=>r.fulfill({status:503,body:'{}'}));
await power.route('**/index.html?*',r=>r.fulfill({status:503,body:'unavailable'}));
await power.evaluate(()=>checkUpdate());assert.equal((await lifecycle()).delay,20000);
await power.evaluate(()=>checkUpdate());assert.equal((await lifecycle()).delay,40000);
await power.unroute('**/version.json?*');await power.unroute('**/index.html?*');
await power.evaluate(()=>checkUpdate());assert.equal((await lifecycle()).delay,10000);
// Hide while a request is pending: no fallback HTML request or stale status update.
let intercepted=0,fallbackRequests=0,release;
const gate=new Promise(r=>{release=r});
await power.route('**/version.json?*',async r=>{intercepted++;await gate;try{await r.fulfill({status:200,contentType:'application/json',body:JSON.stringify({build:'b'.repeat(40)})})}catch{}});
await power.route('**/index.html?*',async r=>{fallbackRequests++;await r.continue()});
await power.evaluate(()=>{void checkUpdate()});
for(let i=0;i<100&&!intercepted;i++)await new Promise(r=>setTimeout(r,20));
assert.equal(intercepted,1);
await power.evaluate(()=>{Object.defineProperty(document,'visibilityState',{configurable:true,get:()=> 'hidden'});document.dispatchEvent(new Event('visibilitychange'))});
release();await power.waitForFunction(()=>!checking);
assert.equal(fallbackRequests,0);assert.equal(await power.evaluate(()=>pendingBuild),'');
assert.equal((await lifecycle()).update,false);assert.equal((await lifecycle()).ui,false);
await power.unroute('**/version.json?*');await power.unroute('**/index.html?*');
await power.evaluate(()=>{delete document.visibilityState;document.dispatchEvent(new Event('visibilitychange'))});
await power.waitForFunction(()=>updateTimer!==null&&!checking);
await power.evaluate(()=>window.dispatchEvent(new Event('pagehide')));
assert.equal((await lifecycle()).ui,false);assert.equal((await lifecycle()).update,false);
await power.evaluate(()=>window.dispatchEvent(new PageTransitionEvent('pageshow',{persisted:true})));
await power.waitForFunction(()=>uiTimer!==null&&updateTimer!==null&&!checking);
assert.equal(await power.evaluate(()=>localStorage.getItem(key)),null);
assert.deepEqual(powerErrors,[]);
await powerCtx.close();console.log('PASS '+name+' foreground scheduler, offline, cancellation and backoff');
// Cold start without network: no event is required to correct the initial status.
const coldCtx=await browser.newContext({viewport:{width:393,height:844},isMobile:true,hasTouch:true});
await coldCtx.addInitScript(()=>Object.defineProperty(navigator,'onLine',{configurable:true,get:()=>false}));
const cold=await coldCtx.newPage();const coldChecks=checks;
await cold.goto(url);
assert.equal(await cold.locator('#updateStatus').innerText(),'Нет связи с сервером обновлений');
assert.equal(await cold.evaluate(()=>updateTimer===null&&uiTimer!==null),true);
await cold.evaluate(()=>checkUpdate());assert.equal(checks,coldChecks);
await cold.locator('#generalOpen').click();
await cold.waitForFunction(()=>$('offlineStatus').textContent!=='Не проверено');
if(await cold.evaluate(()=>'serviceWorker' in navigator&&'caches' in window&&window.isSecureContext)){
 await cold.locator('#offlineEnable').click();
 assert.equal(await cold.locator('#offlineStatus').innerText(),'Не удалось сохранить интерфейс. Нужен интернет.');
}else{
 assert.equal(await cold.locator('#offlineEnable').isDisabled(),true);
 assert.equal(await cold.locator('#offlineStatus').innerText(),'Автономный режим недоступен');
}
assert.equal(await cold.evaluate(()=>offlineBusy),false);
await coldCtx.close();console.log('PASS '+name+' offline cold start and disabled network polling');
// Resource regression: exact schedule parity, unchanged DOM and bounded response streaming.
servedBuild='a'.repeat(40);failManifest=false;authRequired=false;
const resourceCtx=await browser.newContext({viewport:{width:393,height:844},isMobile:true,hasTouch:true});
const resource=await resourceCtx.newPage();await resource.goto(url);
const parity=await resource.evaluate(()=>{
 const now=new Date(2026,11,8,7,30);
 const list=Array.from({length:2000},(_,i)=>({id:'id-'+String(i).padStart(4,'0'),time:String(i%24).padStart(2,'0')+':'+String(i%60).padStart(2,'0'),label:'Alarm',days:i%3===0?[]:[i%7],enabled:i%5!==0}));
 const cases=[list,[...list].reverse(),[],list.filter(x=>!x.enabled),[{...list[1],id:'z'},{...list[1],id:'a'}]];
 const reference=(items,at)=>items.map(a=>({a,date:nextOccurrence(a,at)})).filter(x=>x.date).sort((a,b)=>a.date-b.date||a.a.id.localeCompare(b.a.id))[0]||null;
 return [now,new Date(2026,2,29,1,59),new Date(2026,9,25,2,30)].every(at=>cases.every(items=>JSON.stringify(upcoming(at,items))===JSON.stringify(reference(items,at))));
});
assert.equal(parity,true);
const mutations=await resource.evaluate(async()=>{
 const date=new Date(2026,11,8,7,30);header(date);renderWeather();updateUpcoming();
 const observer=new MutationObserver(()=>{});
 for(const id of ['greet','date','dayicon','weatherCity','weatherTemp','weatherCondition','weatherMeta','nextClock','nextDetail'])observer.observe($(id),{childList:true,subtree:true,characterData:true});
 for(let i=0;i<20;i++){header(date);renderWeather();updateUpcoming()}
 const count=observer.takeRecords().length;observer.disconnect();return count;
});
assert.equal(mutations,0,'Unchanged periodic display should not mutate DOM');
const streaming=await resource.evaluate(async()=>{
 const result={};const bytes=new TextEncoder().encode('тест');
 const response=new Response(new ReadableStream({start(c){c.enqueue(bytes.slice(0,1));c.enqueue(bytes.slice(1));c.close()}}));
 result.utf8=await readUpdateBody(response,bytes.length,new AbortController().signal);
 for(const [name,res,limit] of [
  ['header',new Response('x',{headers:{'content-length':'4097'}}),4096],
  ['stream',new Response(new ReadableStream({start(c){c.enqueue(new Uint8Array(4096));c.enqueue(new Uint8Array(1));c.close()}})),4096],
  ['encoding',new Response(new Uint8Array([255])),4096]
 ]){try{await readUpdateBody(res,limit,new AbortController().signal);result[name]=false}catch{result[name]=true}}
 const cancelled=new AbortController();cancelled.abort();
 try{await readUpdateBody(new Response('x'),4096,cancelled.signal);result.cancel=false}catch{result.cancel=true}
 return result;
});
assert.deepEqual(streaming,{utf8:'тест',header:true,stream:true,encoding:true,cancel:true});
await resource.route('**/version.json?*',r=>r.fulfill({contentType:'application/json',body:JSON.stringify({build:'b'.repeat(40),padding:'x'.repeat(4096)})}));
await resource.route('**/index.html?*',r=>r.fulfill({contentType:'text/html',body:'x'.repeat(524289)}));
await resource.evaluate(()=>checkUpdate());
assert.equal(await resource.locator('#updateStatus').innerText(),'Нет связи с сервером обновлений');
assert.equal(await resource.evaluate(()=>pendingBuild),'');
assert.equal(await resource.evaluate(()=>localStorage.getItem(key)),null);
await resource.unroute('**/version.json?*');await resource.unroute('**/index.html?*');
await resource.evaluate(()=>checkUpdate());
assert.equal(await resource.locator('#updateStatus').innerText(),'Автообновление · 10 с');
await resourceCtx.close();console.log('PASS '+name+' resource limits, schedule parity and unchanged DOM');
// A stale CDN response must not permanently block an already-requested build.
servedBuild='a'.repeat(40);staleOnce=false;
const cacheCtx=await browser.newContext({viewport:{width:393,height:844},isMobile:true,hasTouch:true});
const cachePage=await cacheCtx.newPage();
await cachePage.goto(url);
servedBuild='b'.repeat(40);staleOnce=true;
await cachePage.evaluate(()=>checkUpdate());
await cachePage.waitForURL(u=>u.searchParams.get('_v')==='b'.repeat(40));
await cachePage.waitForFunction(()=>document.querySelector('meta[name="g-alarm-build"]').content==='a'.repeat(40));
await cachePage.evaluate(()=>checkUpdate());
await cachePage.waitForURL(u=>u.searchParams.has('_r'));
await cachePage.waitForFunction(()=>document.querySelector('meta[name="g-alarm-build"]').content==='b'.repeat(40));
await cacheCtx.close();
console.log('PASS '+name+' stale CDN retry');
// Manifest failure must fall back to the HTML build marker without losing the archive.
servedBuild='a'.repeat(40);failManifest=false;
const fallbackCtx=await browser.newContext({viewport:{width:393,height:844},isMobile:true,hasTouch:true});
const fallback=await fallbackCtx.newPage();await fallback.goto(url);
await fallback.locator('#add').click();await fallback.locator('#name').fill('Резервное обновление');await fallback.locator('#form .editor-done').click();
failManifest=true;servedBuild='d'.repeat(40);
await fallback.evaluate(()=>checkUpdate());
await fallback.waitForURL(u=>u.searchParams.get('_v')==='d'.repeat(40));
await fallback.waitForFunction(()=>document.querySelector('meta[name="g-alarm-build"]').content==='d'.repeat(40));
assert.equal(await fallback.locator('.alarm').filter({hasText:'Резервное обновление'}).count(),1);
await Promise.all([fallback.waitForURL(u=>u.searchParams.has('_manual')),fallback.locator('#updateNow').click()]);
assert.equal(await fallback.locator('.alarm').filter({hasText:'Резервное обновление'}).count(),1);
authRequired=true;await fallback.evaluate(()=>checkUpdate());
assert.equal(await fallback.locator('#updateStatus').innerText(),'Требуется вход в GitLab');
assert.equal(await fallback.locator('.alarm').filter({hasText:'Резервное обновление'}).count(),1);
authRequired=false;failManifest=false;await fallback.evaluate(()=>checkUpdate());
assert.equal(await fallback.locator('#updateStatus').innerText(),'Автообновление · 10 с');
await fallbackCtx.close();
console.log('PASS '+name+' HTML fallback and manual refresh preserve records');
// Explicit offline installation: Chromium supports deterministic offline worker testing here.
if(name==='Chromium'){
 servedBuild='e'.repeat(40);failManifest=false;authRequired=false;
 const offlineCtx=await browser.newContext({viewport:{width:393,height:844},isMobile:true,hasTouch:true,serviceWorkers:'allow'});
 const offlinePage=await offlineCtx.newPage();await offlinePage.goto(url);
 await offlinePage.locator('#add').click();await offlinePage.locator('#name').fill('Локальный сигнал');await offlinePage.locator('#form .editor-done').click();
 await offlinePage.locator('#generalOpen').click();await offlinePage.locator('#offlineEnable').click();
 await offlinePage.waitForFunction(()=>document.querySelector('#offlineStatus').textContent==='Сохранён интерфейс текущей версии',{},{timeout:25000});
 await offlinePage.locator('#generalClose').click();
 await offlinePage.waitForFunction(()=>Boolean(navigator.serviceWorker.controller));
 await offlineCtx.setOffline(true);
 await offlinePage.reload();
 assert.equal(await offlinePage.locator('#updateStatus').innerText(),'Нет связи с сервером обновлений');
 assert.equal(await offlinePage.evaluate(()=>updateTimer===null),true);
 assert.equal(await offlinePage.locator('.alarm').filter({hasText:'Локальный сигнал'}).count(),1);
 await offlinePage.screenshot({path:'audit-shots/Chromium-offline-cold-start.png',animations:'disabled',caret:'hide'});
 await offlinePage.locator('#add').click();await offlinePage.locator('#name').fill('Офлайн запись');await offlinePage.locator('#form .editor-done').click();
 await offlinePage.reload();assert.equal(await offlinePage.locator('.alarm').filter({hasText:'Офлайн запись'}).count(),1);
 await offlinePage.evaluate(()=>checkUpdate());
 assert.equal(await offlinePage.locator('#updateStatus').innerText(),'Нет связи с сервером обновлений');
 const priorURL=offlinePage.url();
 await offlinePage.locator('#updateNow').click();
 assert.equal(offlinePage.url(),priorURL,'Manual update must not navigate offline');
 await offlinePage.evaluate(()=>{pendingBuild='f'.repeat(40);applyUpdate()});
 assert.equal(offlinePage.url(),priorURL,'Pending update must not navigate offline');
 assert.equal(await offlinePage.locator('#updateStatus').innerText(),'Обновление отложено · нет сети');
 await offlineCtx.setOffline(false);
 await offlinePage.waitForFunction(()=>pendingBuild==='');
 authRequired=true;
 const response=await offlinePage.goto(url).catch(()=>null);
 // A network auth redirect/error must never masquerade as the cached shell.
 assert(!response||response.status()>=300||new URL(offlinePage.url()).pathname==='/login');
 authRequired=false;
 await offlineCtx.close();
 console.log('PASS Chromium offline shell, local persistence and no cached update status');
}
}finally{await browser.close()}
}
console.log(count+' responsive and interaction scenarios passed');
}finally{server.close()}
