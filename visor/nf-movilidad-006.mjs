import {createMobility} from './aura-movilidad-core.mjs';
const ENDPOINT='https://blkvamobfcyvlimnizaf.supabase.co/functions/v1/aura-movilidad-nf?city=1';
const el=(tag,t)=>{const a=document.createElement(tag);if(t!==undefined)a.textContent=t;return a};
const panel=el('section');panel.className='panel';panel.hidden=true;panel.id='nfMov006';
const title=el('h2','AURA MOVILIDAD · Hermosillo');const desc=el('p','Consulta privada de rutas cercanas entre referencias institucionales. Sin folios ni domicilios. Sólo atención programada.');
const load=el('button','Cargar rutas de Hermosillo');load.type='button';load.className='btn secondary';
const status=el('p','Catálogo no cargado.');status.setAttribute('role','status');status.setAttribute('aria-live','polite');
const controls=el('div');controls.hidden=true;const origin=el('select'),dest=el('select');
const label=(t,control)=>{const l=el('label',t);l.style.display='block';l.append(control);return l};
const calculate=el('button','Buscar rutas candidatas');calculate.type='button';calculate.className='btn secondary';
const results=el('div');const routeChoice=el('select');routeChoice.hidden=true;
const map=document.createElementNS('http://www.w3.org/2000/svg','svg');map.setAttribute('viewBox','0 0 600 340');map.setAttribute('role','img');map.setAttribute('aria-label','Geometría de recorrido, sin mapa base');map.style.cssText='display:none;width:100%;max-height:340px;background:#edf5ed;border:1px solid #b7cdbb;border-radius:10px';
controls.append(label('Unidad de origen',origin),label('Unidad de destino',dest),calculate,results,routeChoice,map);
panel.append(title,desc,load,status,controls);
let catalog=null,engine=null,units=[],generation=0,abort=null,authSubscription=null;
const client=()=>window.__NF_AUTH_CLIENT;
const allowed=()=>document.body.classList.contains('unlocked')&&['admin_maestro','admin_estatal','supervisor_distrital','promotor_salud'].includes(document.body.dataset.role);
function clear(){generation++;abort?.abort();abort=null;catalog=engine=null;units=[];origin.replaceChildren();dest.replaceChildren();results.replaceChildren();routeChoice.replaceChildren();routeChoice.hidden=true;map.replaceChildren();map.style.display='none';controls.hidden=true;load.disabled=false;status.textContent='Catálogo no cargado.'}
function sync(){if(!allowed()){clear();panel.hidden=true}else panel.hidden=false}
function unitsFromPublic(){return (Array.isArray(window.NFS_V2_FACILITIES)?window.NFS_V2_FACILITIES:[]).filter(x=>String(x.municipio).toUpperCase()==='HERMOSILLO'&&Number.isFinite(Number(x.lat))&&Number.isFinite(Number(x.lon))&&Math.abs(Number(x.lat))<=90&&Math.abs(Number(x.lon))<=180&&Number(x.lat)!==0&&Number(x.lon)!==0).map(x=>({id:String(x.clues),name:String(x.name),lat:Number(x.lat),lon:Number(x.lon)}))}
function populate(){units=unitsFromPublic();for(const select of [origin,dest]){select.replaceChildren(new Option('Selecciona unidad',''));for(const u of units)select.add(new Option(u.name+' · '+u.id,u.id))}controls.hidden=false;calculate.disabled=units.length<2}
load.onclick=async()=>{if(!allowed()||!client())return;clear();let ticket=generation;load.disabled=true;status.textContent='Verificando sesión y catálogo privado…';abort=new AbortController();try{
 const s=await client().auth.getSession();const token=s.data?.session?.access_token;if(!token||ticket!==generation||!allowed())throw Error('session');
 const r=await fetch(ENDPOINT,{headers:{Authorization:'Bearer '+token},cache:'no-store',signal:abort.signal,referrerPolicy:'no-referrer'});
 if(ticket!==generation||!allowed())return;if(!r.ok)throw Error(r.status===403?'denied':'unavailable');
 const data=await r.json();if(ticket!==generation||!allowed())return;engine=createMobility(data);catalog=data;populate();status.textContent=engine.stats.routes+' rutas · '+engine.stats.stops+' paradas · '+engine.stats.links+' relaciones. Cobertura documental; servicio no verificado.';
 }catch(e){if(ticket===generation&&allowed())status.textContent=e.message==='denied'?'Acceso limitado a administradores y personal activo DS01.':'No se pudo cargar movilidad. La captura y seguimiento siguen disponibles.'}finally{if(ticket===generation)load.disabled=false}};
function draw(id){map.replaceChildren();const g=engine?.routeGeometry(id);if(!g?.coordinates.length){map.style.display='none';return}
 const xs=g.coordinates.map(x=>x[0]),ys=g.coordinates.map(x=>x[1]),minX=Math.min(...xs),maxX=Math.max(...xs),minY=Math.min(...ys),maxY=Math.max(...ys);
 const dx=Math.max(1e-6,maxX-minX),dy=Math.max(1e-6,maxY-minY);const scale=Math.min(560/dx,300/dy),offX=(600-dx*scale)/2,offY=(340-dy*scale)/2;
 const poly=document.createElementNS('http://www.w3.org/2000/svg','polyline');poly.setAttribute('points',g.coordinates.map(([x,y])=>[offX+(x-minX)*scale,offY+(maxY-y)*scale].join(',')).join(' '));poly.setAttribute('stroke','#15754f');poly.setAttribute('stroke-width','3');poly.setAttribute('fill','none');map.append(poly);map.style.display='block'}
routeChoice.onchange=()=>draw(routeChoice.value);
calculate.onclick=()=>{if(!allowed()||!engine)return;results.replaceChildren();routeChoice.replaceChildren();map.replaceChildren();map.style.display='none';routeChoice.hidden=true;const a=units.find(u=>u.id===origin.value),b=units.find(u=>u.id===dest.value);if(!a||!b||a.id===b.id){results.append(el('p','Selecciona dos unidades diferentes.'));return}
 const r=engine.candidates(a,b,{radius:500});results.append(el('p',r.warning),el('p',r.direct.length+' rutas candidatas directas · '+r.transfers.length+' posibles conexiones. Radio recto de 500 m. No es un itinerario.'));
 const routes=new Map(catalog.routes.map(x=>[x.id,x.name]));const ids=new Set();for(const x of r.direct){ids.add(x.route_id);results.append(el('p',x.route_name+' · '+Math.round(x.access_m)+' m de distancia recta combinada a paradas'))}for(const x of r.transfers.slice(0,10)){x.route_ids.forEach(id=>ids.add(id));results.append(el('p','Posible conexión: '+x.route_ids.map(id=>routes.get(id)||id).join(' → ')))}for(const id of ids)routeChoice.add(new Option(routes.get(id)||id,id));if(ids.size){routeChoice.hidden=false;draw(routeChoice.value)}};
function init(){const home=document.getElementById('homeSection');if(!home||document.getElementById('nfMov006'))return;home.append(panel);new MutationObserver(sync).observe(document.body,{attributes:true,attributeFilter:['class','data-role']});window.addEventListener('nf:logout',()=>{clear();panel.hidden=true});window.addEventListener('pagehide',clear);const api=client();if(api?.auth?.onAuthStateChange){authSubscription=api.auth.onAuthStateChange(event=>{if(event==='SIGNED_OUT'){clear();panel.hidden=true}})}sync()}
if(document.readyState==='loading')document.addEventListener('DOMContentLoaded',init,{once:true});else init();
