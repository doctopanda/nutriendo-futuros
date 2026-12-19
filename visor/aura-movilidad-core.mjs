// Shared local-only catalogue logic. Never fetches, stores, or transmits coordinates.
const finite = Number.isFinite;
function point(p) {
  if(!p || !finite(p.lat) || !finite(p.lon) || Math.abs(p.lat)>90 || Math.abs(p.lon)>180) throw new Error('Coordenadas inválidas');
  return p;
}
export function distanceM(a,b) {
  point(a); point(b); const rad=Math.PI/180;
  const x=Math.sin((b.lat-a.lat)*rad/2)**2+Math.cos(a.lat*rad)*Math.cos(b.lat*rad)*Math.sin((b.lon-a.lon)*rad/2)**2;
  return 6371008.8*2*Math.asin(Math.sqrt(Math.min(1,x)));
}
export function decodePolyline5(s) {
  if(typeof s!=='string') throw new Error('Geometría inválida');
  let i=0,lat=0,lon=0; const out=[];
  function value(){let shift=0,n=0,b;do{
    if(i>=s.length||shift>30)throw new Error('Polyline truncada');
    b=s.charCodeAt(i++)-63;if(b<0||b>63)throw new Error('Polyline inválida'); n|=(b&31)<<shift;shift+=5;
  }while(b>=32);return (n&1)?~(n>>1):(n>>1)}
  while(i<s.length){lat+=value();lon+=value();const p=point({lat:lat/1e5,lon:lon/1e5});out.push([p.lon,p.lat]);}
  return out;
}
export function createMobility(catalog) {
  if(catalog?.schema!=='aura.movilidad.city.v1'||catalog.publication!=='private'||!Array.isArray(catalog.routes)||!Array.isArray(catalog.stops)||!Array.isArray(catalog.links))throw new Error('Contrato inválido');
  const routes=new Map(catalog.routes.map(r=>[String(r.id),Object.freeze({...r})]));
  const stops=new Map(catalog.stops.map(s=>[String(s.id),Object.freeze({...s,...point(s)})]));
  if(routes.size!==catalog.routes.length||stops.size!==catalog.stops.length)throw new Error('IDs duplicados');
  const byStop=new Map(),byRoute=new Map();
  for(const link of catalog.links){const r=String(link.route_id),s=String(link.stop_id);if(!routes.has(r)||!stops.has(s))throw new Error('Relación huérfana');
    if(!byStop.has(s))byStop.set(s,new Set());byStop.get(s).add(r);
    if(!byRoute.has(r))byRoute.set(r,new Set());byRoute.get(r).add(s);
  }
  const nearby=(p,radius=500)=>{point(p);if(!finite(radius)||radius<=0||radius>5000)throw new Error('Radio inválido');return [...stops.values()].map(s=>({...s,distance_m:distanceM(p,s),route_ids:[...(byStop.get(String(s.id))||[])]})).filter(s=>s.distance_m<=radius).sort((a,b)=>a.distance_m-b.distance_m)};
  const candidates=(origin,dest,{radius=500,emergency=false}={})=>{
    if(emergency)return {status:'not_applicable_emergency',direct:[],transfers:[]};
    const a=nearby(origin,radius),b=nearby(dest,radius),direct=new Map(),transfers=new Map();
    for(const x of a) for(const y of b) {if(x.id===y.id)continue;for(const r of x.route_ids) for(const k of y.route_ids){
      const cost=x.distance_m+y.distance_m;
      if(r===k){const prev=direct.get(r);if(!prev||cost<prev.access_m)direct.set(r,{route_id:r,route_name:routes.get(r).name,origin_stop:x.id,destination_stop:y.id,access_m:cost});continue}
      const common=[...(byRoute.get(r)||[])].filter(s=>byRoute.get(k)?.has(s)&&s!==x.id&&s!==y.id);if(!common.length)continue;
      const key=r+'|'+k,prev=transfers.get(key);if(!prev||cost<prev.access_m)transfers.set(key,{route_ids:[r,k],origin_stop:x.id,destination_stop:y.id,shared_stop_ids:common,access_m:cost});
    }}
    const order=(a,b)=>a.access_m-b.access_m;
    return {status:stops.size?'candidate_only':'no_stop_coverage',origin_stops:a.length,destination_stops:b.length,direct:[...direct.values()].sort(order),transfers:[...transfers.values()].sort(order),warning:'Candidatos geométricos; sentido, abordaje, horarios, caminata y tarifa no verificados. No es un itinerario.'};
  };
  return Object.freeze({city_id:catalog.city_id,snapshot:catalog.snapshot,nearby,candidates,
    routeGeometry(id){const r=routes.get(String(id));if(!r)return null;const coordinates=decodePolyline5(r.polyline5);if(coordinates.length!==r.vertices)throw new Error('Número de vértices discrepante');return {type:'LineString',coordinates}},
    coverage:catalog.coverage,stats:{routes:routes.size,stops:stops.size,links:catalog.links.length}});
}
