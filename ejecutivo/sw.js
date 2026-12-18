// NF-SYNC: network only; never cache institutional data or tokens.
self.addEventListener('install',()=>self.skipWaiting());
self.addEventListener('activate',e=>e.waitUntil(self.clients.claim()));
self.addEventListener('fetch',e=>{
 const url=new URL(e.request.url);
 if(e.request.method!=='GET'||url.origin!==self.location.origin)return;
 if(e.request.mode==='navigate')e.respondWith(fetch(e.request,{cache:'no-store'}).catch(()=>new Response('<!doctype html><meta name="viewport" content="width=device-width,initial-scale=1"><title>Sin conexión</title><h2>Nutriendo Futuros</h2><p>Conéctate a internet para consultar datos actualizados.</p>',{headers:{'Content-Type':'text/html; charset=utf-8'}})));
 else if(url.pathname.endsWith('/ejecutivo/mobile.js'))e.respondWith(fetch(e.request,{cache:'no-store'}));
});
