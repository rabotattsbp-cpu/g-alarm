import assert from 'node:assert/strict';
import { createServer } from 'node:http';
import { readFile } from 'node:fs/promises';
import { chromium, webkit } from 'playwright';
const html=await readFile(new URL('./index.html',import.meta.url),'utf8');
let servedBuild='a'.repeat(40),checks=0,failManifest=false;
const server=createServer((req,res)=>{
 if(req.url.startsWith('/version.json')){checks++;res.setHeader('content-type','application/json');if(failManifest){res.statusCode=503;res.end('{}');return}res.end(JSON.stringify({build:servedBuild}));return}
 res.setHeader('content-type','text/html; charset=utf-8');res.end(html.replaceAll('__G_ALARM_BUILD__',servedBuild));
});
await new Promise(r=>server.listen(0,'127.0.0.1',r));
const url='http://127.0.0.1:'+server.address().port;
let count=0;
try {
for(const [name,engine] of [['Chromium',chromium],['WebKit',webkit]]){
const browser=await engine.launch({headless:true});
try {
for(const width of [320,375,393,430,768]){
const ctx=await browser.newContext({viewport:{width,height:width===320?568:844},isMobile:true,hasTouch:true,deviceScaleFactor:2});
const page=await ctx.newPage();const errors=[];page.on('pageerror',e=>errors.push(e.message));
await page.goto(url);
assert.equal(await page.locator('.alarm').count(),2);
const home=await page.evaluate(()=>{const box=s=>document.querySelector(s).getBoundingClientRect();const a=box('.section-head'),b=box('.plus'),c=box('.alarm'),d=box('.plus svg'),e=box('.section-head h2');return {overflow:document.documentElement.scrollWidth>innerWidth,right:Math.abs(b.right-c.right),center:Math.abs((b.top+b.height/2)-(e.top+e.height/2)),glyph:Math.abs((b.left+b.width/2)-(d.left+d.width/2))+Math.abs((b.top+b.height/2)-(d.top+d.height/2))}});
assert(!home.overflow && home.right<2 && home.center<2 && home.glyph<2,JSON.stringify(home));
await page.locator('#add').click();
const dialog=await page.locator('#editor').evaluate(d=>{const r=d.getBoundingClientRect(),fields=[...d.querySelectorAll('input[type=time],input[type=text],select')].map(e=>e.getBoundingClientRect());return {contained:fields.every(f=>f.left>=r.left&&f.right<=r.right-8),center:Math.abs(r.left+r.width/2-innerWidth/2),overflow:d.scrollWidth>d.clientWidth+1}});
assert(dialog.contained && dialog.center<2 && !dialog.overflow,JSON.stringify(dialog));
assert.equal(await page.locator('#remove').isVisible(),false);
await page.locator('#time').fill('06:45');await page.locator('#name').fill('Проверка');
await page.locator('#days input').first().check();await page.locator('#snooze').selectOption('15');
await page.locator('#form .save').click();
assert.equal(await page.locator('.alarm').count(),3);
const added=page.locator('.alarm').filter({hasText:'Проверка'});
assert.match(await added.innerText(),/06:45/);assert.match(await added.innerText(),/15 мин/);
await added.getByRole('switch').click();assert.equal(await added.getByRole('switch').getAttribute('aria-checked'),'false');
await page.reload();assert.equal(await added.getByRole('switch').getAttribute('aria-checked'),'false');
await added.locator('.edit').click();await page.locator('#name').fill('Изменено');await page.locator('#form .save').click();
const edited=page.locator('.alarm').filter({hasText:'Изменено'});assert.equal(await edited.count(),1);
await edited.locator('.edit').click();await page.locator('#remove').click();assert.equal(await page.locator('.alarm').count(),2);
await page.locator('#command').click();await page.locator('#commandText').fill('на 07:30 или 08:00');await page.locator('#commandForm .save').click();assert(await page.locator('#commandError').innerText());
await page.locator('#commandText').fill('на 07:30');await page.locator('#commandForm .save').click();assert.equal(await page.locator('#time').inputValue(),'07:30');await page.locator('#close').click();
assert.equal(await page.locator('.alarm').count(),2);assert.deepEqual(errors,[]);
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
await page.locator('#time').fill('06:20');
failManifest=true;
await page.evaluate(()=>checkUpdate());
assert.equal(await page.locator('#editor').isVisible(),true);
assert.equal(await page.locator('#name').inputValue(),'Сохранить при обновлении');
failManifest=false;servedBuild='b'.repeat(40);
await page.evaluate(()=>checkUpdate());
await page.waitForFunction(()=>document.querySelector('#updateStatus').textContent==='Доступно обновление');
assert.equal(await page.locator('#editor').isVisible(),true);
assert(!new URL(page.url()).searchParams.has('_v'));
await Promise.all([page.waitForURL(u=>u.searchParams.get('_v')==='b'.repeat(40)),page.locator('#form .save').click()]);
await page.waitForFunction(()=>document.querySelector('meta[name="g-alarm-build"]').content==='b'.repeat(40));
assert.equal(await page.locator('.alarm').filter({hasText:'Сохранить при обновлении'}).count(),1);
await ctx.close();
console.log('PASS '+name+' auto-update, offline and editing preservation');
}finally{await browser.close()}
}
console.log(count+' responsive and interaction scenarios passed');
}finally{server.close()}
