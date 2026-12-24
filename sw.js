const CACHE="king-footprint-v5";
const SHELL=["./","index.html","manifest.json","icon-192.png","icon-512.png"];
self.addEventListener("install",e=>{e.waitUntil(caches.open(CACHE).then(c=>c.addAll(SHELL)).then(()=>self.skipWaiting()))});
self.addEventListener("activate",e=>{e.waitUntil(caches.keys().then(ks=>Promise.all(ks.filter(k=>k!==CACHE).map(k=>caches.delete(k)))).then(()=>self.clients.claim()))});
self.addEventListener("fetch",e=>{
  const u=new URL(e.request.url);
  if(e.request.method!=="GET"||u.origin!==location.origin)return;
  if(e.request.mode==="navigate"){
    // Har page apni jagah cache hoga: opentick.html kabhi index.html ki jagah nahi lega.
    // Old Footprint (/) aur King Open Trade (/opentick.html) alag alag project hain.
    const key=(u.pathname==="/"||u.pathname.endsWith("/index.html"))?"index.html":u.pathname.replace(/^\//,"");
    e.respondWith(fetch(e.request).then(r=>{const c=r.clone();caches.open(CACHE).then(x=>x.put(key,c));return r}).catch(()=>caches.match(key).then(hit=>hit||caches.match("index.html"))));
    return;
  }
  if(/\.(png|json)$/.test(u.pathname)){
    e.respondWith(caches.match(e.request).then(hit=>hit||fetch(e.request).then(r=>{const c=r.clone();caches.open(CACHE).then(x=>x.put(e.request,c));return r})));
  }
});
