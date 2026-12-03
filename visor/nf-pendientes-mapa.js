(()=>{'use strict';
let active=false,records=[],syncMap=()=>{},current=null;
const $=id=>document.getElementById(id);
const origin=location.origin;
const permitted=['telefono','direccion','cuidador','localidad','primera_evaluacion'];
const names={telefono:'Teléfono',direccion:'Dirección',cuidador:'Cuidador',localidad:'Localidad',primera_evaluacion:'Primera evaluación',clues:'CLUES',municipio:'Municipio',talla_cm:'Talla (cm)',peso_kg:'Peso (kg)',pbm_cm:'Perímetro braquial'};
function button(t,fn){const x=document.createElement('button');x.type='button';x.textContent=t;x.className='btn secondary';x.onclick=fn;return x}
function client(){const c=window.__NF_AUTH_CLIENT;if(!c)throw Error('Inicia sesión en el visor institucional');return c}
async function rpc(n,args){const {data,error}=await client().rpc(n,args||{});if(error)throw Error(error.message);return data}
function notify(t,bad){const el=$('nf-extra-message');if(el){el.textContent=t;el.style.color=bad?'#a04436':'#14674c'}}
let overlay;
function modal(){if(overlay)return;overlay=document.createElement('div');overlay.id='nf-correction-overlay';overlay.style.cssText='position:fixed;inset:0;background:#0b201dbb;z-index:200000;display:none;align-items:center;justify-content:center;padding:16px';const card=document.createElement('section');card.style.cssText='background:white;max-height:90vh;overflow:auto;width:min(700px,100%);padding:24px;border-radius:16px;box-shadow:0 16px 50px #132b2755';card.innerHTML='<h2 id="nf-edit-title">Corregir faltantes</h2><p id="nf-edit-desc" style="font-size:14px"></p><div id="nf-edit-fields"></div><label>Motivo<input id="nf-edit-reason" value="Completar información faltante" minlength="8" maxlength="250" style="width:100%"></label><p id="nf-edit-error" role="status"></p>';const row=document.createElement('div');row.style.cssText='display:flex;gap:10px;justify-content:flex-end;margin-top:16px';row.append(button('Cancelar',()=>overlay.style.display='none'),button('Guardar cambios',save));row.lastChild.id='nf-edit-save';card.append(row);overlay.append(card);document.body.append(overlay)}
async function edit(folio){modal();overlay.style.display='flex';$('nf-edit-title').textContent='Expediente '+folio;$('nf-edit-desc').textContent='Consultando campos pendientes…';$('nf-edit-fields').replaceChildren();$('nf-edit-error').textContent='';current=folio;
try{const rows=await rpc('nf_auditar_integridad',{p_folio:folio});const row=rows?.find(x=>x.folio===folio);if(!row)throw Error('El folio no se encuentra dentro de tu jurisdicción');const pf=await rpc('nf_mi_perfil');const admin=['admin_maestro','admin_estatal'].includes(pf.rol);const allowed=admin?permitted:['localidad','primera_evaluacion'];const misses=row.campos_faltantes||[];$('nf-edit-desc').textContent=misses.length+' campos pendientes. Los campos clínicos y de catálogo requieren su procedimiento de validación.';
let usable=0;for(const field of misses){const wrap=document.createElement('div');wrap.style.margin='12px 0';const label=document.createElement('label');label.textContent=names[field]||field;label.style.cssText='display:block;font-weight:650;margin-bottom:5px';const inp=document.createElement('input');inp.dataset.field=field;inp.style.cssText='width:100%;padding:10px;border:1px solid #b5cdbd;border-radius:8px';inp.placeholder=allowed.includes(field)?'Completar '+label.textContent:'Pendiente de otro procedimiento';if(field==='primera_evaluacion')inp.type='date';if(!allowed.includes(field)){inp.disabled=true;label.textContent+=' · Edición especializada';}else usable++;wrap.append(label,inp);$('nf-edit-fields').append(wrap)}if(!misses.length)$('nf-edit-fields').textContent='El expediente ya no presenta faltantes.';$('nf-edit-save').disabled=!usable;}catch(e){$('nf-edit-error').textContent=e.message;$('nf-edit-save').disabled=true}}
async function save(){const changes={};for(const inp of $('nf-edit-fields').querySelectorAll('input:not(:disabled)'))if(inp.value.trim())changes[inp.dataset.field]=inp.value.trim();if(!Object.keys(changes).length){$('nf-edit-error').textContent='Completa al menos un campo habilitado';return}const btn=$('nf-edit-save');btn.disabled=true;try{await rpc('nf_completar_faltantes',{p_folio:current,p_cambios:changes,p_motivo:$('nf-edit-reason').value});overlay.style.display='none';notify('Corrección registrada para '+current+'. Actualiza el visor para ver los nuevos pendientes.');document.getElementById('refreshList')?.click()}catch(e){$('nf-edit-error').textContent='No guardado: '+e.message}finally{btn.disabled=false}}
function wirePending(){const body=$('recordsBody');if(body){for(const tr of body.rows){const f=tr.cells?.[0]?.textContent?.trim(),td=tr.cells?.[3];if(!f||!td||td.querySelector('.nf-pending-link'))continue;const m=td.textContent.match(/(\d+) pendientes/);if(!m)continue;td.textContent=td.textContent.replace(/\s*·?\s*⚠\s*\d+ pendientes/,'');const b=button('⚠ '+m[1]+' pendientes',()=>edit(f));b.classList.add('nf-pending-link');b.title='Completar expediente '+f;b.style.marginLeft='8px';td.append(b)}}
const detail=$('detailContent'),head=$('folioHeading');if(detail&&head?.textContent)for(const c of detail.querySelectorAll('.securityItem')){if(c.querySelector('strong')?.textContent!=='Auditoría de datos'||c.querySelector('.nf-pending-link'))continue;if(!c.querySelector('p')?.textContent?.startsWith('Pendiente:'))continue;const b=button('✎ Completar pendientes',()=>edit(head.textContent.trim()));b.classList.add('nf-pending-link');c.append(b)}}
let generation=0, mapButton=null;
function send(){const frame=document.querySelector('.nfs-map-frame iframe');frame?.contentWindow?.postMessage({type:'NF_PRIVATE_FOLIOS_V1',items:active?records:[]},origin)}
function renderPrivateList(){
 const panel=$('nf-private-list');if(!panel)return;
 panel.replaceChildren();panel.hidden=!active;if(!active)return;
 const h=document.createElement('strong');h.textContent=records.length+' folios autorizados en tu jurisdicción';panel.append(h);
 if(!records.length){const p=document.createElement('p');p.textContent='No hay folios disponibles para este perfil.';panel.append(p);return}
 const table=document.createElement('table');table.style.cssText='width:100%;margin-top:10px;border-collapse:collapse;font-size:13px';
 const head=table.createTHead().insertRow();for(const v of ['Folio','Distrito','Estatus','Ubicación institucional']){const th=document.createElement('th');th.scope='col';th.textContent=v;th.style.textAlign='left';head.append(th)}
 const body=table.createTBody();for(const x of records){const tr=body.insertRow();const verified=x.origen_coordenadas==='hospital_referencia_verificado'&&x.lat!=null&&x.lon!=null&&Number.isFinite(Number(x.lat))&&Number.isFinite(Number(x.lon));for(const v of [x.folio,'DS'+String(x.distrito_id).padStart(2,'0'),x.estatus||'—',verified?'Verificada':'Sin ubicación verificada']){const td=tr.insertCell();td.textContent=String(v??'—');td.style.cssText='padding:8px 6px;border-bottom:1px solid #cce3d4'}}
 panel.append(table);
 panel.append(button('Ir al visor de registros',()=>{const f=$('filterFolio'),e=$('filterEstado');if(f){f.value='';f.dispatchEvent(new Event('input'))}if(e){e.value='';e.dispatchEvent(new Event('change'))}$('refreshList')?.click();$('recordsBody')?.scrollIntoView({behavior:'smooth',block:'center'})}));
}
function clearPrivate(){generation++;active=false;records=[];current=null;send();renderPrivateList();if(mapButton){mapButton.disabled=false;mapButton.textContent='🔒 Mostrar folios privados'}if(overlay)overlay.style.display='none'}
async function toggle(btn){
 if(active){clearPrivate();notify('Capa privada oculta');return}
 const ticket=++generation;btn.disabled=true;notify('Comprobando sesión y folios permitidos…');
 try{
  const bridge=window.NFS_V1_BRIDGE;
  if(!bridge?.getRole?.()||!bridge?.getUser?.())throw Error('Inicia sesión en el visor institucional');
  const user=bridge.getUser()?.id;
  const rows=await rpc('nf_folios_para_mapa',{p_distrito:null,p_limite:200});
  if(ticket!==generation||!bridge.getRole()||bridge.getUser()?.id!==user)return;
  if(!Array.isArray(rows))throw Error('Respuesta inválida');
  records=rows;active=true;send();renderPrivateList();btn.textContent='🔒 Ocultar folios privados';
  const located=records.filter(x=>x.origen_coordenadas==='hospital_referencia_verificado'&&x.lat!=null&&x.lon!=null).length;
  notify('Capa privada: '+records.length+' folios autorizados, '+located+' con ubicación institucional verificada. Los folios sin coordenadas permanecen en el listado.');
 }catch(e){if(ticket===generation){clearPrivate();notify(e.message,true)}}finally{if(ticket===generation)btn.disabled=false}
}

let nominalSeq=0,nominalPanel=null,nominalFolio=null;
const adminNominal=()=>['admin_estatal','admin_maestro'].includes(window.NFS_V1_BRIDGE?.getRole?.()?.rol);
function clearNominal(){nominalSeq++;nominalFolio=null;if(nominalPanel){nominalPanel.replaceChildren();nominalPanel.hidden=true}}
function syncNominalVisibility(){if(nominalPanel)nominalPanel.hidden=!nominalFolio||!adminNominal()||$('folioHeading')?.textContent?.trim()!==nominalFolio||$('folioDetail')?.hidden===true;}
function nominalField(parent,label,val){const div=document.createElement('div');div.className='securityItem';const h=document.createElement('strong');h.textContent=label;const p=document.createElement('p');p.textContent=val==null||val===''?'No capturado':String(val);div.append(h,p);parent.append(div)}
async function openNominal(folio){
 clearNominal();if(!adminNominal())return;
 const host=$('folioDetail');if(!host)return;
 if(!nominalPanel){nominalPanel=document.createElement('section');nominalPanel.id='nf-nominal-private';nominalPanel.style.cssText='margin:16px 0;padding:16px;border:1px solid #cce3d4;border-radius:12px;background:#f1f7f2';host.insertBefore(nominalPanel,$('detailContent'))}
 nominalFolio=folio;const ticket=nominalSeq,user=window.NFS_V1_BRIDGE?.getUser?.()?.id;
 const valid=()=>ticket===nominalSeq&&adminNominal()&&window.NFS_V1_BRIDGE?.getUser?.()?.id===user;
 nominalPanel.textContent='Consultando expediente nominal autorizado…';syncNominalVisibility();
 try{
  const d=await rpc('nf_expediente_nominal',{p_folio:folio});if(!valid())return;
  nominalPanel.replaceChildren();
  const h=document.createElement('h3');h.textContent='Expediente nominal · '+folio;nominalPanel.append(h);
  const note=document.createElement('p');note.textContent='Acceso restringido. Consulta registrada en bitácora.';nominalPanel.append(note);
  const grid=document.createElement('div');grid.className='securityList';
  for(const [label,k] of [['Nombre','nombre'],['CURP','curp'],['Fecha de nacimiento','fecha_nacimiento'],['Sexo','sexo'],['Cuidador','cuidador'],['Domicilio','direccion'],['Teléfono','telefono'],['Municipio','municipio'],['Localidad','localidad'],['CLUES','clues']])nominalField(grid,label,d[k]);
  nominalPanel.append(grid);
  const ah=document.createElement('h3');ah.textContent='AGEB de residencia';nominalPanel.append(ah);
  const ap=document.createElement('p');ap.textContent=d.ageb?d.ageb+' · '+d.ageb_periodo+' · revisión manual declarada':'Pendiente de identificación cartográfica';nominalPanel.append(ap);
  const hint=document.createElement('p');hint.textContent='Consulta la cartografía oficial desde el enlace y registra la clave completa (urbana 13 caracteres, rural 9). No se transmite el domicilio ni el folio al sitio externo.';nominalPanel.append(hint);
  const a=document.createElement('a');a.href='https://www.inegi.org.mx/app/mapa/malla/default.aspx';a.target='_blank';a.rel='noopener noreferrer';a.referrerPolicy='no-referrer';a.textContent='Consultar malla geoestadística INEGI';nominalPanel.append(a);
  const form=document.createElement('div');form.style.cssText='display:flex;flex-direction:column;gap:8px;margin-top:12px';
  const label1=document.createElement('label');label1.textContent='CVEGEO completa de Sonora';const key=document.createElement('input');key.maxLength=14;key.value=d.ageb||'';key.placeholder='9 o 13 caracteres';label1.append(key);
  const label2=document.createElement('label');label2.textContent='Periodo de cartografía (AAAA o AAAA-MM)';const period=document.createElement('input');period.maxLength=10;period.value=d.ageb_periodo||'';label2.append(period);
  const label3=document.createElement('label'),check=document.createElement('input');check.type='checkbox';label3.append(check,document.createTextNode(' Confirmo que revisé el domicilio en la cartografía oficial y corresponde a esta AGEB.'));
  const result=document.createElement('p');result.setAttribute('role','status');
  const save=button('Registrar AGEB',async()=>{if(!valid())return;save.disabled=true;try{const q=await rpc('nf_asignar_ageb_residencial',{p_folio:folio,p_cvegeo:key.value,p_periodo:period.value,p_confirmacion:check.checked});if(!valid())return;ap.textContent=q.ageb+' · '+q.periodo+' · revisión manual declarada';result.textContent='Asignación registrada y auditada.';check.checked=false}catch(e){if(valid())result.textContent=e.message}finally{if(valid())save.disabled=false}});
  if(!d.direccion?.trim()||!d.municipio?.trim()||!d.localidad?.trim()){save.disabled=true;result.textContent='Completa domicilio, municipio y localidad antes de identificar la AGEB.'}
  form.append(label1,label2,label3,save,result);nominalPanel.append(form);syncNominalVisibility();
 }catch(e){if(valid())nominalPanel.textContent='No fue posible consultar el expediente nominal.'}
}
function wireFolioClicks(){
 const body=$('recordsBody');if(!body)return;
 for(const tr of body.rows){const td=tr.cells?.[0];const folio=td?.textContent?.trim();if(!td||!/^NF-DS[1-6]-[0-9]{8}$/.test(folio)||td.querySelector('button'))continue;
  const b=button(folio,()=>tr.cells[6]?.querySelector('button')?.click());b.style.cssText='color:inherit;text-decoration:underline;background:transparent;padding:4px;border:none;font-weight:700';td.replaceChildren(b);
 }
}
function initNominal(){
 const body=$('recordsBody');if(body){new MutationObserver(wireFolioClicks).observe(body,{childList:true});wireFolioClicks();body.addEventListener('click',ev=>{const b=ev.target.closest('button');const tr=b?.closest('tr');if(!tr||b!==tr.cells[6]?.querySelector('button'))return;const f=tr.cells[0]?.textContent?.trim();if(/^NF-DS[1-6]-[0-9]{8}$/.test(f))openNominal(f);});}
 const heading=$('folioHeading'),host=$('folioDetail');if(heading)new MutationObserver(syncNominalVisibility).observe(heading,{childList:true,characterData:true,subtree:true});if(host)new MutationObserver(syncNominalVisibility).observe(host,{attributes:true,attributeFilter:['hidden']});
 $('closeDetail')?.addEventListener('click',clearNominal);
 const view=$('viewerSection');if(view)new MutationObserver(()=>{if(view.hidden)clearNominal()}).observe(view,{attributes:true,attributeFilter:['hidden']});
 window.addEventListener('nf:logout',clearNominal);
}

function init(){initNominal();const body=$('recordsBody'),detail=$('detailContent');if(body)new MutationObserver(wirePending).observe(body,{childList:true});if(detail)new MutationObserver(wirePending).observe(detail,{childList:true});wirePending();const panel=document.querySelector('.nfs-map-panel');if(panel){const box=document.createElement('div');box.style.cssText='display:flex;align-items:center;gap:10px;flex-wrap:wrap;margin:12px 0;padding:12px;background:#edf5ee;border:1px solid #cce3d4;border-radius:12px';const btn=button('🔒 Mostrar folios privados',()=>toggle(btn));mapButton=btn;const msg=document.createElement('span');msg.id='nf-extra-message';msg.textContent='Capa exclusiva del visor autenticado; el mapa público no muestra folios.';box.append(btn,msg);panel.insertBefore(box,panel.querySelector('.nfs-map-frame'));const list=document.createElement('div');list.id='nf-private-list';list.hidden=true;list.style.cssText='margin:12px 0;padding:12px;border:1px solid #cce3d4;border-radius:12px;overflow-x:auto';panel.insertBefore(list,panel.querySelector('.nfs-map-frame'));panel.querySelector('iframe')?.addEventListener('load',()=>{if(active)send()})}}
window.addEventListener('nf:logout',()=>{clearPrivate();notify('Capa privada borrada al cerrar sesión');});
if(document.readyState==='loading')document.addEventListener('DOMContentLoaded',init,{once:true});else init();
})();