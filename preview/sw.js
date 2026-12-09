"use strict";
const BUILD="__G_ALARM_BUILD__";
const PREFIX="g-alarm-offline-v1-";
const CACHE=PREFIX+BUILD;
const INDEX=new URL("index.html",self.registration.scope).href;
self.addEventListener("install",event=>{
 event.waitUntil((async()=>{
  if(!/^[a-f0-9]{40}$/.test(BUILD))throw Error("Invalid build");
  const response=await fetch(INDEX,{cache:"no-store",redirect:"error",credentials:"same-origin"});
  if(!response.ok||!response.headers.get("content-type")?.includes("text/html"))throw Error("Offline shell unavailable");
  const html=await response.clone().text();
  if(!html.includes('name="g-alarm-build" content="'+BUILD+'"'))throw Error("Offline shell build mismatch");
  const cache=await caches.open(CACHE);
  await cache.put(INDEX,response);
  await self.skipWaiting();
 })());
});
self.addEventListener("activate",event=>{
 event.waitUntil((async()=>{
  const keys=await caches.keys();
  await Promise.all(keys.filter(k=>k.startsWith(PREFIX)&&k!==CACHE).map(k=>caches.delete(k)));
  await self.clients.claim();
 })());
});
self.addEventListener("fetch",event=>{
 const request=event.request,url=new URL(request.url),scope=new URL(self.registration.scope);
 // Only navigations to the app shell. No alarm data, API requests, updates or authentication responses cached.
 if(request.method!=="GET"||request.mode!=="navigate"||url.origin!==scope.origin||
    (url.pathname!==scope.pathname&&url.pathname!==new URL(INDEX).pathname))return;
 event.respondWith((async()=>{
  try{return await fetch(request)}
  catch(error){
   const cached=await caches.match(INDEX,{cacheName:CACHE});
   if(cached)return cached;
   throw error;
  }
 })());
});
