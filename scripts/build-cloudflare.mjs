import { readFile, mkdir, writeFile, rm, readdir } from 'node:fs/promises';
import { execFileSync } from 'node:child_process';
import assert from 'node:assert/strict';
const build = process.env.WORKERS_CI_COMMIT_SHA || execFileSync('git',['rev-parse','HEAD'],{encoding:'utf8'}).trim();
assert.match(build,/^[a-f0-9]{40}$/);
const token='__G_ALARM_BUILD__';
const html=await readFile('preview/index.html','utf8');
const sw=await readFile('preview/sw.js','utf8');
assert(html.includes(token)&&sw.includes(token)&&html.includes('</head>'));
const out='dist-cloudflare';
await rm(out,{recursive:true,force:true}); await mkdir(out);
const manifest={id:'/',name:'G Alarm',short_name:'G Alarm',start_url:'/',scope:'/',display:'standalone',background_color:'#090e16',theme_color:'#090e16',icons:[{src:'/icon.svg',sizes:'any',type:'image/svg+xml',purpose:'any'}]};
const assets={
'index.html':html.replaceAll(token,build).replace('</head>','<link rel="manifest" href="/manifest.webmanifest"><meta name="apple-mobile-web-app-capable" content="yes"></head>'),
'sw.js':sw.replaceAll(token,build),
'version.json':JSON.stringify({build})+'\n',
'manifest.webmanifest':JSON.stringify(manifest)+'\n',
'icon.svg':'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 192 192"><rect width="192" height="192" rx="45" fill="#152436"/><path d="M135 63a51 51 0 1 0 0 69V96H99" fill="none" stroke="#78bcef" stroke-width="18" stroke-linecap="round" stroke-linejoin="round"/></svg>',
'_headers':'/*\n  Cache-Control: no-store\n  X-Content-Type-Options: nosniff\n  X-Robots-Tag: noindex\n'
};
for(const [name,content] of Object.entries(assets))await writeFile(out+'/'+name,content);
assert.deepEqual((await readdir(out)).sort(),Object.keys(assets).sort());
assert(assets['index.html'].includes('name="g-alarm-build" content="'+build+'"'));
assert(assets['sw.js'].includes('const BUILD="'+build+'"'));
assert.equal(JSON.parse(assets['version.json']).build,build);
assert(!assets['index.html'].includes(token)&&!assets['sw.js'].includes(token));
assert(Buffer.byteLength(assets['index.html'])<=524288);
console.log('Verified six allowlisted deployment files; build '+build);
