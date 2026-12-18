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
let overlay,editSeq=0;
function clearCorrection(){editSeq++;current=null;if(overlay){overlay.style.display='none';$('nf-edit-fields')?.replaceChildren();for(const id of ['nf-edit-title','nf-edit-desc','nf-edit-error'])if($(id))$(id).textContent='';if($('nf-edit-reason'))$('nf-edit-reason').value='Completar información faltante';if($('nf-edit-save'))$('nf-edit-save').disabled=true}}
function correctionValid(ticket,uid){return ticket===editSeq&&!!uid&&window.NFS_V1_BRIDGE?.getUser?.()?.id===uid}
function modal(){if(overlay)return;overlay=document.createElement('div');overlay.id='nf-correction-overlay';overlay.style.cssText='position:fixed;inset:0;background:#0b201dbb;z-index:200000;display:none;align-items:center;justify-content:center;padding:16px';const card=document.createElement('section');card.style.cssText='background:white;max-height:90vh;overflow:auto;width:min(700px,100%);padding:24px;border-radius:16px;box-shadow:0 16px 50px #132b2755';card.innerHTML='<h2 id="nf-edit-title">Corregir faltantes</h2><p id="nf-edit-desc" style="font-size:14px"></p><div id="nf-edit-fields"></div><label>Motivo<input id="nf-edit-reason" value="Completar información faltante" minlength="8" maxlength="250" style="width:100%"></label><p id="nf-edit-error" role="status"></p>';const row=document.createElement('div');row.style.cssText='display:flex;gap:10px;justify-content:flex-end;margin-top:16px';row.append(button('Cancelar',clearCorrection),button('Guardar cambios',save));row.lastChild.id='nf-edit-save';card.append(row);overlay.append(card);document.body.append(overlay)}
async function edit(folio){clearCorrection();const ticket=editSeq,uid=window.NFS_V1_BRIDGE?.getUser?.()?.id;if(!uid)return;modal();overlay.style.display='flex';$('nf-edit-title').textContent='Expediente '+folio;$('nf-edit-desc').textContent='Consultando campos pendientes…';$('nf-edit-fields').replaceChildren();$('nf-edit-error').textContent='';current=folio;
try{const rows=await rpc('nf_auditar_integridad',{p_folio:folio});if(!correctionValid(ticket,uid))return;const row=rows?.find(x=>x.folio===folio);if(!row)throw Error('El folio no se encuentra dentro de tu jurisdicción');const pf=await rpc('nf_mi_perfil');if(!correctionValid(ticket,uid))return;const admin=['admin_maestro','admin_estatal'].includes(pf.rol);const allowed=admin?permitted:['localidad','primera_evaluacion'];const misses=row.campos_faltantes||[];$('nf-edit-desc').textContent=misses.length+' campos pendientes. Los campos clínicos y de catálogo requieren su procedimiento de validación.';
let usable=0;for(const field of misses){const wrap=document.createElement('div');wrap.style.margin='12px 0';const label=document.createElement('label');label.textContent=names[field]||field;label.style.cssText='display:block;font-weight:650;margin-bottom:5px';const inp=document.createElement('input');inp.dataset.field=field;inp.style.cssText='width:100%;padding:10px;border:1px solid #b5cdbd;border-radius:8px';inp.placeholder=allowed.includes(field)?'Completar '+label.textContent:'Pendiente de otro procedimiento';if(field==='primera_evaluacion')inp.type='date';if(!allowed.includes(field)){inp.disabled=true;label.textContent+=' · Edición especializada';}else usable++;wrap.append(label,inp);$('nf-edit-fields').append(wrap)}if(!misses.length)$('nf-edit-fields').textContent='El expediente ya no presenta faltantes.';$('nf-edit-save').disabled=!usable;}catch(e){if(correctionValid(ticket,uid)){$('nf-edit-error').textContent=e.message;$('nf-edit-save').disabled=true}}}
async function save(){const ticket=editSeq,uid=window.NFS_V1_BRIDGE?.getUser?.()?.id,folio=current;if(!folio||!correctionValid(ticket,uid))return;const changes={};for(const inp of $('nf-edit-fields').querySelectorAll('input:not(:disabled)'))if(inp.value.trim())changes[inp.dataset.field]=inp.value.trim();if(!Object.keys(changes).length){$('nf-edit-error').textContent='Completa al menos un campo habilitado';return}const btn=$('nf-edit-save');btn.disabled=true;try{await rpc('nf_completar_faltantes',{p_folio:folio,p_cambios:changes,p_motivo:$('nf-edit-reason').value});if(!correctionValid(ticket,uid))return;clearCorrection();notify('Corrección registrada para '+folio+'. Actualizando pendientes.');document.getElementById('refreshList')?.click()}catch(e){if(correctionValid(ticket,uid))$('nf-edit-error').textContent='No guardado: '+e.message}finally{if(correctionValid(ticket,uid))btn.disabled=false}}
function wirePending(){const body=$('recordsBody');if(body){for(const tr of body.rows){const f=tr.cells?.[0]?.textContent?.trim(),td=tr.cells?.[3];if(!f||!td||td.querySelector('.nf-pending-link'))continue;const m=td.textContent.match(/(\d+) pendientes/);if(!m)continue;td.textContent=td.textContent.replace(/\s*·?\s*⚠\s*\d+ pendientes/,'');const b=button('⚠ '+m[1]+' pendientes',()=>edit(f));b.classList.add('nf-pending-link');b.title='Completar expediente '+f;b.style.marginLeft='8px';td.append(b)}}
const detail=$('detailContent'),head=$('folioHeading');if(detail&&head?.textContent)for(const c of detail.querySelectorAll('.securityItem')){if(c.querySelector('strong')?.textContent!=='Auditoría de datos'||c.querySelector('.nf-pending-link'))continue;if(!c.querySelector('p')?.textContent?.startsWith('Pendiente:'))continue;const b=button('✎ Completar pendientes',()=>edit(head.textContent.trim()));b.classList.add('nf-pending-link');c.append(b)}}
let generation=0, mapButton=null;
function send(){const frame=document.querySelector('.nfs-map-frame iframe');frame?.contentWindow?.postMessage({type:'NF_PRIVATE_FOLIOS_V1',items:active?records:[]},origin)}
function renderPrivateList(){
 const panel=$('nf-private-list');if(!panel)return;
 panel.replaceChildren();panel.hidden=!active;if(!active)return;
 const h=document.createElement('strong');h.textContent=records.length+' folios cargados en esta consulta (máximo 200; no es el total del padrón)';panel.append(h);
 if(!records.length){const p=document.createElement('p');p.textContent='No hay folios disponibles para este perfil.';panel.append(p);return}
 const search=document.createElement('input');search.type='search';search.placeholder='Buscar folio en los registros cargados';search.setAttribute('aria-label','Buscar folio');search.autocomplete='off';search.style.cssText='width:min(420px,100%);padding:10px;margin:12px 0;border:1px solid #b5cdbd;border-radius:8px';const count=document.createElement('p');count.setAttribute('role','status');panel.append(search,count);
 const table=document.createElement('table');table.style.cssText='width:100%;margin-top:10px;border-collapse:collapse;font-size:13px';
 const head=table.createTHead().insertRow();for(const v of ['Folio','Distrito','Estatus','Ubicación institucional']){const th=document.createElement('th');th.scope='col';th.textContent=v;th.style.textAlign='left';head.append(th)}
 const body=table.createTBody();for(const x of records){const tr=body.insertRow();const verified=x.origen_coordenadas==='hospital_referencia_verificado'&&x.lat!=null&&x.lon!=null&&Number.isFinite(Number(x.lat))&&Number.isFinite(Number(x.lon));for(const v of [x.folio,'DS'+String(x.distrito_id).padStart(2,'0'),x.estatus||'—',verified?'Verificada':'Sin ubicación verificada']){const td=tr.insertCell();td.textContent=String(v??'—');td.style.cssText='padding:8px 6px;border-bottom:1px solid #cce3d4'}}
 panel.append(table);const filter=()=>{let shown=0;const q=search.value.trim().toUpperCase();for(const tr of body.rows){tr.hidden=!tr.cells[0].textContent.toUpperCase().includes(q);if(!tr.hidden)shown++}count.textContent=shown+' de '+records.length+' folios cargados'};search.addEventListener('input',filter);filter();
 panel.append(button('Ir al visor de registros',()=>{const f=$('filterFolio'),e=$('filterEstado');if(f){f.value='';f.dispatchEvent(new Event('input'))}if(e){e.value='';e.dispatchEvent(new Event('change'))}$('refreshList')?.click();$('recordsBody')?.scrollIntoView({behavior:'smooth',block:'center'})}));
}
function clearPrivate(){generation++;active=false;records=[];current=null;send();renderPrivateList();if(mapButton){mapButton.disabled=false;mapButton.textContent='🔒 Mostrar folios privados'}clearCorrection()}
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
  notify('Capa privada: '+records.length+' folios cargados (hasta 200), '+located+' con ubicación institucional verificada. Los folios sin coordenadas permanecen en el listado.');
 }catch(e){if(ticket===generation){clearPrivate();notify(e.message,true)}}finally{if(ticket===generation)btn.disabled=false}
}

let nominalSeq=0,nominalPanel=null,nominalFolio=null;
const adminNominal=()=>['admin_estatal','admin_maestro'].includes(window.NFS_V1_BRIDGE?.getRole?.()?.rol);
function clearNominal(){nominalSeq++;nominalFolio=null;if(nominalPanel){nominalPanel.replaceChildren();nominalPanel.hidden=true}}
function syncNominalVisibility(){if(!nominalPanel)return;if(!adminNominal()||$('folioDetail')?.hidden===true){clearNominal();return}nominalPanel.hidden=!nominalFolio||$('folioHeading')?.textContent?.trim()!==nominalFolio;}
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
  const editBox=document.createElement('section');editBox.style.cssText='margin:16px 0;padding:12px;border:1px solid #b5cdbd;border-radius:10px;background:white';
  const editTitle=document.createElement('h3');editTitle.textContent='Rectificar expediente';editBox.append(editTitle);
  const editToggle=button('✎ Editar identidad y contacto',()=>{editForm.hidden=!editForm.hidden;editToggle.textContent=editForm.hidden?'✎ Editar identidad y contacto':'Cancelar edición';if(editForm.hidden){for(const [k,input] of fields)input.value=d[k]??'';reason.value='';editStatus.textContent='';}});
  const editForm=document.createElement('form');editForm.hidden=true;editForm.style.cssText='margin-top:12px';
  const editNote=document.createElement('p');editNote.textContent='Solo administradores autorizados. Se conserva el folio y se registra el motivo en auditoría. No modifica valoraciones clínicas.';editForm.append(editNote);
  const fields=new Map(), editGrid=document.createElement('div');editGrid.className='securityList';
  for(const [label,k,type,max] of [['Nombre','nombre','text',160],['Fecha de nacimiento','fecha_nacimiento','date',0],['Sexo','sexo','select',0],['CURP','curp','text',18],['Cuidador','cuidador','text',250],['Domicilio','direccion','text',250],['Teléfono','telefono','tel',40]]){
   const l=document.createElement('label');l.textContent=label;
   const input=document.createElement(type==='select'?'select':'input');
   if(type==='select'){for(const [value,txt] of [['','Selecciona'],['F','Femenino'],['M','Masculino']]){const o=document.createElement('option');o.value=value;o.textContent=txt;input.append(o)}}else{input.type=type;if(max)input.maxLength=max;if(type==='date')input.max=new Date().toISOString().slice(0,10)}
   input.value=d[k]??'';input.autocomplete='off';if(['nombre','fecha_nacimiento','sexo'].includes(k))input.required=true;input.style.cssText='display:block;width:100%;box-sizing:border-box;padding:8px;margin-top:4px';l.append(input);editGrid.append(l);fields.set(k,input);
  }
  editForm.append(editGrid);
  const reasonLabel=document.createElement('label');reasonLabel.textContent='Motivo obligatorio';const reason=document.createElement('select');reason.required=true;
  for(const v of ['','Error de transcripción','Rectificación de identidad','Actualización de contacto']){const o=document.createElement('option');o.value=v;o.textContent=v||'Selecciona un motivo';reason.append(o)}reasonLabel.append(reason);editForm.append(reasonLabel);
  const editStatus=document.createElement('p');editStatus.setAttribute('role','status');const editSave=document.createElement('button');editSave.type='submit';editSave.textContent='Guardar rectificación';editForm.append(editSave,editStatus);editBox.append(editToggle,editForm);nominalPanel.append(editBox);
  editForm.addEventListener('submit',async ev=>{ev.preventDefault();if(!valid()||$('folioHeading')?.textContent?.trim()!==folio||$('folioDetail')?.hidden)return;
   const changes={};for(const [k,input] of fields){let v=input.value.trim();if(k==='curp')v=v.toUpperCase();if(v!==String(d[k]??''))changes[k]=v}
   if(!Object.keys(changes).length){editStatus.textContent='No hay cambios para guardar.';return}
   if(!reason.value){editStatus.textContent='Selecciona un motivo.';return}
   if(changes.curp&&!/^[A-Z0-9]{18}$/.test(changes.curp)){editStatus.textContent='La CURP debe tener 18 caracteres.';return}
   if(!window.confirm('¿Guardar la rectificación del folio '+folio+'?'))return;
   editSave.disabled=true;editToggle.disabled=true;editStatus.textContent='Guardando…';
   try{await rpc('nf_editar_paciente',{p_folio:folio,p_cambios:changes,p_motivo:reason.value});if(!valid())return;await openNominal(folio);notify('Rectificación guardada y auditada.');}
   catch(e){if(valid())editStatus.textContent='No guardado: '+e.message}
   finally{if(valid()){editSave.disabled=false;editToggle.disabled=false}}
  });
  const danger=document.createElement('section');danger.style.cssText='margin:16px 0;padding:12px;border:1px solid #c77d7d;border-radius:10px';
  const dh=document.createElement('h3');dh.textContent='Baja administrativa';danger.append(dh);
  const dn=document.createElement('p');dn.textContent='Retira el expediente del padrón operativo sin borrar su historial ni liberar el folio. Solo administradores autorizados pueden restaurarlo.';danger.append(dn);
  const db=button('Dar de baja expediente',()=>{df.hidden=!df.hidden;if(df.hidden){why.value='';confirmF.value='';ds.textContent=''}});db.style.cssText='background:#922f35;color:white;padding:10px;border-radius:8px';danger.append(db);
  const df=document.createElement('form');df.hidden=true;df.style.cssText='margin-top:12px;display:block';df.style.removeProperty('display');
  const wl=document.createElement('label');wl.textContent='Motivo de baja';const why=document.createElement('select');why.required=true;
  for(const v of ['','Duplicidad','Captura errónea','Registro de prueba','Registro improcedente']){const o=document.createElement('option');o.value=v;o.textContent=v||'Selecciona motivo';why.append(o)}wl.append(why);df.append(wl);
  const fl=document.createElement('label');fl.textContent='Escribe el folio exacto para confirmar: '+folio;const confirmF=document.createElement('input');confirmF.required=true;confirmF.autocomplete='off';confirmF.spellcheck=false;fl.append(confirmF);df.append(fl);
  const bs=document.createElement('button');bs.type='submit';bs.textContent='Confirmar baja';bs.style.cssText='background:#922f35;color:white;padding:10px;border-radius:8px';const ds=document.createElement('p');ds.setAttribute('role','status');df.append(bs,ds);danger.append(df);nominalPanel.append(danger);
  df.addEventListener('submit',async ev=>{ev.preventDefault();if(!valid()||$('folioHeading')?.textContent?.trim()!==folio||$('folioDetail')?.hidden)return;if(confirmF.value.trim()!==folio||!why.value){ds.textContent='Completa el motivo y escribe el folio exacto.';return}if(!window.confirm('Confirmar baja administrativa de '+folio+'?'))return;bs.disabled=true;db.disabled=true;try{await rpc('nf_baja_expediente',{p_folio:folio,p_motivo:why.value,p_confirmacion:confirmF.value.trim()});if(!valid())return;$('closeDetail')?.click();clearPrivate();clearNominal();$('refreshList')?.click();if(geoPanel)loadGeo();notify('Baja registrada. Recarga el visor para actualizar todos los indicadores.');}catch(e){if(valid())ds.textContent='No se realizó la baja: '+e.message}finally{if(valid()){bs.disabled=false;db.disabled=false}}});
  const ah=document.createElement('h3');ah.textContent='AGEB de residencia';nominalPanel.append(ah);
  const ap=document.createElement('p');ap.textContent=d.ageb?d.ageb+' · '+d.ageb_periodo+' · revisión manual declarada':'Pendiente de identificación cartográfica';nominalPanel.append(ap);
  const hint=document.createElement('p');hint.textContent='Consulta la cartografía oficial desde el enlace y registra la clave completa (urbana 13 caracteres, rural 9). No se transmite el domicilio ni el folio al sitio externo.';nominalPanel.append(hint);
  const a=document.createElement('a');a.href='https://www.inegi.org.mx/app/mapa/malla/default.aspx';a.target='_blank';a.rel='noopener noreferrer';a.referrerPolicy='no-referrer';a.textContent='Consultar malla geoestadística INEGI';nominalPanel.append(a);
  const form=document.createElement('div');form.style.cssText='display:flex;flex-direction:column;gap:8px;margin-top:12px';
  const label1=document.createElement('label');label1.textContent='CVEGEO completa de Sonora';const key=document.createElement('input');key.maxLength=14;key.value=d.ageb||'';key.placeholder='9 o 13 caracteres';label1.append(key);
  const label2=document.createElement('label');label2.textContent='Periodo de cartografía (AAAA o AAAA-MM)';const period=document.createElement('input');period.maxLength=10;period.value=d.ageb_periodo||'';label2.append(period);
  const label3=document.createElement('label'),check=document.createElement('input');check.type='checkbox';label3.append(check,document.createTextNode(' Confirmo que revisé el domicilio en la cartografía oficial y corresponde a esta AGEB.'));
  const result=document.createElement('p');result.setAttribute('role','status');
  const save=button('Registrar AGEB',async()=>{if(!valid())return;save.disabled=true;try{const q=await rpc('nf_asignar_ageb_residencial',{p_folio:folio,p_cvegeo:key.value,p_periodo:period.value,p_confirmacion:check.checked});if(!valid())return;ap.textContent=q.ageb+' · '+q.periodo+' · revisión manual declarada';result.textContent='Asignación registrada y auditada.';check.checked=false;if(geoPanel)loadGeo()}catch(e){if(valid())result.textContent=e.message}finally{if(valid())save.disabled=false}});
  if(!d.direccion?.trim()||!d.municipio?.trim()||!d.localidad?.trim()){save.disabled=true;result.textContent='Completa domicilio, municipio y localidad antes de identificar la AGEB.'}
  localAgebWidget(form,key,period,check,valid);form.append(label1,label2,label3,save,result);nominalPanel.append(form);syncNominalVisibility();
 }catch(e){if(valid())nominalPanel.textContent='No fue posible consultar el expediente nominal.'}
}
let rowBajaDialog=null;
function closeRowBaja(){if(rowBajaDialog){rowBajaDialog.remove();rowBajaDialog=null}}
function openRowBaja(folio){
 if(!adminNominal()||!/^NF-DS[1-6]-[0-9]{8}$/.test(folio))return;
 closeRowBaja();const uid=window.NFS_V1_BRIDGE?.getUser?.()?.id;if(!uid)return;
 const dlg=document.createElement('dialog');rowBajaDialog=dlg;dlg.style.cssText='width:min(500px,92vw);padding:24px;border:1px solid #a33238;border-radius:14px;box-shadow:0 12px 60px #0004';dlg.setAttribute('aria-label','Confirmar baja administrativa');
 const title=document.createElement('h2');title.textContent='Dar de baja expediente';const note=document.createElement('p');note.textContent=folio+' · El expediente se retira del padrón operativo. La baja es reversible y auditada.';
 const form=document.createElement('form');const label=document.createElement('label');label.textContent='Motivo obligatorio';const reason=document.createElement('select');reason.required=true;reason.style.cssText='display:block;width:100%;padding:10px;margin:8px 0 16px';
 for(const v of ['','Duplicidad','Captura errónea','Registro de prueba','Registro improcedente']){const o=document.createElement('option');o.value=v;o.textContent=v||'Selecciona el motivo';reason.append(o)}label.append(reason);
 const confirmLabel=document.createElement('label');confirmLabel.textContent='Escribe el folio exacto para confirmar';const input=document.createElement('input');input.required=true;input.autocomplete='off';input.spellcheck=false;input.placeholder=folio;input.style.cssText='display:block;width:100%;padding:10px;margin:8px 0 16px';confirmLabel.append(input);
 const status=document.createElement('p');status.setAttribute('role','status');const cancel=button('Cancelar',closeRowBaja);const save=document.createElement('button');save.type='submit';save.textContent='Confirmar baja';save.className='btn';save.style.cssText='background:#a33238;color:white;margin-left:8px';
 form.append(label,confirmLabel,status,cancel,save);dlg.append(title,note,form);document.body.append(dlg);
 dlg.addEventListener('cancel',e=>{e.preventDefault();if(!save.disabled)closeRowBaja()});
 const valid=()=>rowBajaDialog===dlg&&adminNominal()&&window.NFS_V1_BRIDGE?.getUser?.()?.id===uid&&!$('viewerSection')?.hidden;
 form.addEventListener('submit',async e=>{e.preventDefault();if(!valid())return;if(input.value.trim()!==folio||!reason.value){status.textContent='Selecciona el motivo y confirma el folio exacto.';return}save.disabled=true;cancel.disabled=true;status.textContent='Registrando baja…';try{const result=await rpc('nf_baja_expediente',{p_folio:folio,p_motivo:reason.value,p_confirmacion:input.value.trim()});if(!valid())return;if(result?.estado!=='baja')throw Error('Respuesta no confirmada');closeRowBaja();$('closeDetail')?.click();clearNominal();clearPrivate();$('refreshList')?.click();if(geoPanel)loadGeo();const listStatus=$('nfListStatus');if(listStatus)listStatus.textContent='Baja administrativa registrada: '+folio;notify('Baja registrada: '+folio);if(window.NFS_V1_BRIDGE?.refreshKPIs)window.NFS_V1_BRIDGE.refreshKPIs()}catch(err){if(valid())status.textContent='No se realizó la baja: '+err.message}finally{if(valid()){save.disabled=false;cancel.disabled=false}}});
 if(typeof dlg.showModal==='function')dlg.showModal();else dlg.setAttribute('open','');reason.focus();
}
function wireFolioClicks(){
 const body=$('recordsBody');if(!body)return;
 for(const tr of body.rows){const td=tr.cells?.[0],action=tr.cells?.[6];const folio=td?.textContent?.trim();if(!td||!action||!/^NF-DS[1-6]-[0-9]{8}$/.test(folio))continue;
  if(!td.querySelector('button')){const b=button(folio,()=>action.querySelector('button:not(.nf-row-baja)')?.click());b.style.cssText='color:inherit;text-decoration:underline;background:transparent;padding:4px;border:none;font-weight:700';td.replaceChildren(b)}
  const prior=action.querySelector('.nf-row-baja');if(!adminNominal()){prior?.remove();continue}if(prior)continue;
  const baja=button('Dar de baja',()=>openRowBaja(folio));baja.classList.add('nf-row-baja');baja.style.cssText='border:1px solid #a33238;color:#a33238;background:white;margin:4px;padding:6px 10px;font-weight:700;white-space:nowrap';action.append(baja);
 }
}
function initBajas(){
 const body=$('recordsBody'),view=$('viewerSection');if(!body||!view)return;
 const table=body.closest('table');if(!table)return;
 const shell=document.createElement('section');shell.hidden=true;shell.style.cssText='margin:12px 0;padding:12px;border:1px solid #cce3d4;border-radius:10px';
 const panel=document.createElement('div');panel.hidden=true;let ticket=0;
 const clear=()=>{ticket++;panel.replaceChildren();panel.hidden=true;shell.hidden=true};
 const sync=()=>{if(!adminNominal()||view.hidden){clear();return}shell.hidden=false};
 const load=async()=>{if(!adminNominal()||view.hidden)return;const seq=++ticket,uid=window.NFS_V1_BRIDGE?.getUser?.()?.id;const ok=()=>seq===ticket&&adminNominal()&&!view.hidden&&window.NFS_V1_BRIDGE?.getUser?.()?.id===uid;
  panel.hidden=false;panel.textContent='Consultando bajas…';
  try{const rows=await rpc('nf_listar_bajas');if(!ok())return;panel.replaceChildren();if(!rows.length){panel.textContent='No hay expedientes dados de baja.';return}for(const x of rows){const item=document.createElement('div');item.style.cssText='margin:8px 0;padding:8px;border-bottom:1px solid #cce3d4';const p=document.createElement('p');p.textContent=x.folio+' · '+x.baja_motivo+' · '+new Date(x.baja_en).toLocaleString('es-MX');item.append(p);
  const restore=button('Restaurar expediente',async()=>{if(!ok())return;const c=window.prompt('Escribe el folio exacto para restaurar '+x.folio);if(c!==x.folio)return;restore.disabled=true;try{await rpc('nf_restaurar_expediente',{p_folio:x.folio,p_confirmacion:c});if(!ok())return;$('refreshList')?.click();clearPrivate();if(geoPanel)loadGeo();notify('Expediente restaurado. Recarga el visor para actualizar los indicadores.');await load()}catch(e){if(ok())p.textContent='No restaurado: '+e.message}finally{if(ok())restore.disabled=false}});item.append(restore);panel.append(item)}}catch(e){if(ok())panel.textContent='No fue posible consultar bajas: '+e.message}
 };
 const open=button('Expedientes dados de baja',()=>{if(panel.hidden)load();else{ticket++;panel.replaceChildren();panel.hidden=true}});shell.append(open,panel);table.parentNode.insertBefore(shell,table);
 new MutationObserver(sync).observe(view,{attributes:true,attributeFilter:['hidden']});new MutationObserver(sync).observe(body,{childList:true});window.addEventListener('nf:logout',clear);sync();
}
function initNominal(){
 const body=$('recordsBody');if(body){new MutationObserver(wireFolioClicks).observe(body,{childList:true,subtree:true});wireFolioClicks()}
 const heading=$('folioHeading'),host=$('folioDetail');
 const sync=()=>{const f=heading?.textContent?.trim();if(!adminNominal()||host?.hidden||!/^NF-DS[1-6]-[0-9]{8}$/.test(f||'')){if(nominalFolio)clearNominal();return}if(nominalFolio!==f)openNominal(f);else syncNominalVisibility()};
 if(heading)new MutationObserver(sync).observe(heading,{childList:true,characterData:true,subtree:true});if(host)new MutationObserver(sync).observe(host,{attributes:true,attributeFilter:['hidden']});
 $('closeDetail')?.addEventListener('click',clearNominal);
 const view=$('viewerSection');if(view)new MutationObserver(()=>{if(view.hidden){clearNominal();clearCorrection()}}).observe(view,{attributes:true,attributeFilter:['hidden']});
 window.addEventListener('nf:logout',()=>{clearNominal();closeRowBaja();wireFolioClicks()});
 if(view)new MutationObserver(()=>{if(view.hidden)closeRowBaja();else wireFolioClicks()}).observe(view,{attributes:true,attributeFilter:['hidden']});
 sync();
}


let geoPanel=null,geoBody=null,geoMap=null,geoLayer=null,geoRows=[],geoData=null,geoTicket=0,geoPeriod='',geoDistrict=null,geoStatus=null,geoFiles=null;
const geoAdmin=()=>['admin_estatal','admin_maestro'].includes(window.NFS_V1_BRIDGE?.getRole?.()?.rol);
function gEl(tag,text,parent){const e=document.createElement(tag);if(text!=null)e.textContent=String(text);if(parent)parent.append(e);return e}
function gClean(){geoTicket++;geoData=null;geoRows=[];geoPeriod='';if(geoMap){geoMap.remove();geoMap=null;geoLayer=null}if(geoPanel){geoPanel.remove();geoPanel=null}geoBody=null;geoStatus=null;geoFiles=null}
function geoKey(f){const p=f?.properties||{};return String(p.cvegeo??p.CVEGEO??p.cve_geo??'').trim().toUpperCase()}
function renderGeo(){
 if(!geoBody||!geoData||!geoAdmin())return;
 const d=geoData;geoBody.replaceChildren();
 const cards=gEl('div',null,geoBody);cards.style.cssText='display:grid;grid-template-columns:repeat(auto-fit,minmax(145px,1fr));gap:10px;margin:12px 0';
 const pct=(n)=>d.total?Math.round(100*n/d.total)+'%':'Sin denominador';
 for(const [name,val] of [['Expedientes',d.total],['En seguimiento',d.en_seguimiento],['Con valoración',d.con_valoracion],['Con ≥2 consultas',d.con_segunda_consulta],['AGEB asignada',d.ageb_asignada+' / '+d.total],['Cobertura AGEB',pct(d.ageb_asignada)],['Domicilio completo',d.domicilio_completo],['Sin AGEB · domicilio completo',d.sin_ageb_domicilio_completo],['Sin AGEB · domicilio incompleto',d.sin_ageb_domicilio_incompleto]]){const c=gEl('div',null,cards);c.style.cssText='padding:12px;border:1px solid #d1e4d7;border-radius:10px;background:white';gEl('small',name,c);const b=gEl('strong',val,c);b.style.cssText='display:block;font-size:22px;color:#235e45'}
 const charts=gEl('div',null,geoBody);charts.style.cssText='display:grid;grid-template-columns:repeat(auto-fit,minmax(240px,1fr));gap:16px';
 for(const [title,rows] of [['Última valoración · clasificación Z',d.pz],['Última valoración · clasificación PBM',d.pbm]]){const c=gEl('div',null,charts);gEl('h4',title,c);for(const x of rows||[]){const r=gEl('div',null,c);r.style.marginBottom='8px';gEl('span',x.categoria+' · '+x.total,r);const track=gEl('div',null,r);track.style.cssText='height:8px;border-radius:6px;background:#e5eee8;overflow:hidden';const fill=gEl('div',null,track);fill.style.cssText='height:100%;width:'+(d.total?100*x.total/d.total:0)+'%;background:'+({DAG:'#bc534f',DAM:'#d09242',DAL:'#d5b74c','Sin DAI':'#448e67'}[x.categoria]||'#85958d')}
 if(!(rows||[]).length)gEl('p','Sin expedientes en la selección.',c)}
 gEl('p','Las clasificaciones Z y PBM se muestran por separado, según la última valoración registrada; no se imputan diagnósticos faltantes. No son tasas poblacionales.',geoBody);
 gEl('h4','Concentración por AGEB y periodo cartográfico',geoBody);
 const wrap=gEl('div',null,geoBody);wrap.style.overflowX='auto';
 const table=gEl('table',null,wrap);table.style.cssText='width:100%;border-collapse:collapse;font-size:13px';const head=table.createTHead().insertRow();
 for(const x of ['CVEGEO','Periodo','Expedientes','Seguimiento','Valorados','DAG Z','DAG PBM'])gEl('th',x,head);
 const body=table.createTBody();for(const a of d.agebs||[]){const tr=body.insertRow();for(const x of [a.cvegeo,a.periodo,a.registros,a.en_seguimiento,a.valorados,a.dag_pz,a.dag_pbm]){const td=tr.insertCell();td.textContent=String(x);td.style.cssText='padding:8px;border-bottom:1px solid #d1e4d7'}}
 if(!(d.agebs||[]).length)gEl('p','No hay AGEB asignadas en esta selección. No equivale a ausencia de pacientes.',wrap);
 drawGeo();
}

function pointRing(x,y,ring){let inside=false;for(let i=0,j=ring.length-1;i<ring.length;j=i++){const [a,b]=ring[j],[c,d]=ring[i];const dx=c-a,dy=d-b,cross=(x-a)*dy-(y-b)*dx;if(Math.abs(cross)<1e-10&&x>=Math.min(a,c)-1e-10&&x<=Math.max(a,c)+1e-10&&y>=Math.min(b,d)-1e-10&&y<=Math.max(b,d)+1e-10)return -1;if((b>y)!==(d>y)&&x<(c-a)*(y-b)/(d-b)+a)inside=!inside}return inside?1:0}
function pointFeature(x,y,f){const ps=f.geometry.type==='Polygon'?[f.geometry.coordinates]:f.geometry.coordinates;let found=false;for(const p of ps){const shell=pointRing(x,y,p[0]);if(shell===-1)return -1;if(!shell)continue;let hole=false;for(const r of p.slice(1)){const h=pointRing(x,y,r);if(h===-1)return -1;if(h)hole=true}if(!hole)found=true}return found?1:0}
function locateAgeb(x,y){const by=new Map();let boundary=false;for(const f of geoRows){const r=pointFeature(x,y,f);if(r===-1)boundary=true;if(r===1)by.set(geoKey(f),true)}const matches=[...by.keys()];const urb=matches.filter(k=>k.length===13),rur=matches.filter(k=>k.length===9);if(boundary||urb.length>1||(!urb.length&&rur.length>1))throw Error('Punto limítrofe o coincidencia ambigua; requiere revisión cartográfica manual.');if(urb.length===1)return urb[0];if(rur.length===1){if(!geoRows.some(f=>geoKey(f).length===13))throw Error('Carga también la capa urbana antes de sugerir una AGEB rural.');return rur[0]}throw Error('Sin coincidencia en las capas importadas. Comprueba cobertura y coordenadas.')}
function localAgebWidget(host,key,period,confirm,valid){
 const details=document.createElement('details');const summary=document.createElement('summary');summary.textContent='Identificar AGEB a partir de coordenadas verificadas (opcional)';details.append(summary);
 const note=document.createElement('p');note.textContent='Primero importa las capas oficiales en Panorama territorial. Introduce coordenadas verificadas del domicilio. Se procesan localmente y nunca se envían ni se guardan; la sugerencia exige confirmación humana y cobertura cartográfica suficiente.';details.append(note);
 const lat=document.createElement('input'),lon=document.createElement('input');for(const [input,ph] of [[lat,'Latitud (decimal)'],[lon,'Longitud (decimal)']]){input.type='number';input.step='any';input.placeholder=ph;input.autocomplete='off';input.setAttribute('aria-label',ph);details.append(input)}
 const msg=document.createElement('p');msg.setAttribute('role','status');
 details.append(button('Buscar AGEB localmente',()=>{if(!valid())return;try{if(!geoRows.length||!geoPeriod)throw Error('Importa primero la cartografía oficial en el panorama territorial');if(!lat.value.trim()||!lon.value.trim())throw Error('Introduce ambas coordenadas');const y=Number(lat.value),x=Number(lon.value);if(!Number.isFinite(x)||!Number.isFinite(y)||x< -116||x> -107||y<25||y>33)throw Error('Coordenadas fuera de la extensión de Sonora');key.value=locateAgeb(x,y);period.value=geoPeriod;confirm.checked=false;msg.textContent='AGEB sugerida: '+key.value+'. Verifica municipio, localidad, periodo y cobertura antes de confirmar.';lat.value='';lon.value=''}catch(e){msg.textContent=e.message}}),msg);host.append(details)
}

function drawGeo(){
 if(!geoMap||!geoData||!geoAdmin())return;
 if(geoLayer){geoMap.removeLayer(geoLayer);geoLayer=null}
 if(!geoRows.length){if(geoStatus)geoStatus.textContent='Importa cartografía oficial GeoJSON de Sonora (WGS84/EPSG:4326) y especifica su periodo.';return}
 const data=new Map((geoData.agebs||[]).filter(x=>x.periodo===geoPeriod).map(x=>[x.cvegeo,x]));
 const color=n=>n>=10?'#8a3040':n>=5?'#bd5a39':n>=2?'#de9b3d':n===1?'#f2d276':'#cbd9d0';
 let matched=new Set();
 geoLayer=L.geoJSON({type:'FeatureCollection',features:geoRows},{style:f=>{const k=geoKey(f),x=data.get(k);if(x)matched.add(k);return{color:'#587065',weight:x?1.5:.6,fillColor:color(x?.registros||0),fillOpacity:x?.registros?.valueOf()?0.85:.2}},onEachFeature:(f,l)=>{const k=geoKey(f),x=data.get(k);const p=document.createElement('div');gEl('strong',k,p);gEl('p',x?x.registros+' expedientes · '+x.en_seguimiento+' en seguimiento':'Sin registro asociado para selección y periodo',p);l.bindPopup(p)}}).addTo(geoMap);
 const b=geoLayer.getBounds();if(b.isValid())geoMap.fitBounds(b,{padding:[12,12],maxZoom:13});
 geoStatus.textContent=geoRows.length+' polígonos locales · '+matched.size+' AGEB con registros vinculados de '+data.size+' del mismo periodo · '+(data.size-matched.size)+' sin coincidencia cartográfica. Gris: sin registro asociado, no ausencia de enfermedad.';
}
function isGeoFeature(f){if(!/^26(?:[0-9]{6}[0-9A]|[0-9]{10}[0-9A])$/.test(geoKey(f))||!['Polygon','MultiPolygon'].includes(f?.geometry?.type))return false;
 const polys=f.geometry.type==='Polygon'?[f.geometry.coordinates]:f.geometry.coordinates;
 return Array.isArray(polys)&&polys.length>0&&polys.every(p=>Array.isArray(p)&&p.length>0&&p.every(r=>Array.isArray(r)&&r.length>=4&&r.every(c=>Array.isArray(c)&&Number.isFinite(c[0])&&Number.isFinite(c[1])&&c[0]>=-116&&c[0]<=-107&&c[1]>=25&&c[1]<=33)))}
async function loadGeo(){
 const ticket=++geoTicket,uid=window.NFS_V1_BRIDGE?.getUser?.()?.id;
 if(!geoAdmin()||!uid||!geoBody)return;
 geoBody.textContent='Consultando panorama territorial autorizado…';geoData=null;if(geoLayer&&geoMap){geoMap.removeLayer(geoLayer);geoLayer=null}
 try{const d=await rpc('nf_panorama_ageb',{p_distrito:geoDistrict});if(ticket!==geoTicket||!geoAdmin()||window.NFS_V1_BRIDGE?.getUser?.()?.id!==uid)return;geoData=d;renderGeo()}catch(e){if(ticket===geoTicket&&geoBody)geoBody.textContent='No se pudo consultar el panorama territorial: '+e.message}
}
function openGeo(host){
 if(!geoAdmin()){notify('Disponible únicamente para administradores autorizados.',true);return}
 if(geoPanel){gClean();return}
 geoPanel=gEl('section',null,host);geoPanel.style.cssText='padding:16px;margin:12px 0;border:1px solid #b8d4c3;border-radius:12px;background:#f5faf6';gEl('h3','Panorama epidemiológico territorial · AGEB',geoPanel);gEl('p','Uso interno Estatal/Maestro. Sin datos nominales ni transmisión de ubicaciones a servicios cartográficos.',geoPanel);
 const filter=gEl('select',null,geoPanel);for(let i=0;i<=6;i++){const o=gEl('option',i?'DS0'+i:'Todo Sonora',filter);o.value=String(i)}geoDistrict=null;filter.onchange=()=>{geoDistrict=Number(filter.value)||null;loadGeo()};geoPanel.append(button('Actualizar indicadores',loadGeo));
 geoBody=gEl('div',null,geoPanel);
 const box=gEl('div',null,geoPanel);box.style.cssText='margin-top:16px;border-top:1px solid #cbd9d0;padding-top:12px';gEl('h4','Cartografía privada (sin mapa base externo)',box);
 for(const [t,url] of [['AGEB urbanas de Sonora · INEGI','https://gaia.inegi.org.mx/wscatgeo/v2/geo/agebu/26'],['AGEB rurales de Sonora · INEGI','https://gaia.inegi.org.mx/wscatgeo/v2/geo/agebr/26']]){const a=gEl('a',t,box);a.href=url;a.target='_blank';a.rel='noopener noreferrer';a.referrerPolicy='no-referrer';a.style.display='block'}
 gEl('p','Descarga las capas públicas, guárdalas como GeoJSON y selecciónalas aquí. El archivo se procesa únicamente en este navegador. Verifica fuente, periodo y proyección.',box);
 const label=gEl('label','Periodo de la cartografía (igual al registrado en el expediente)',box);const per=gEl('input',null,label);per.placeholder='AAAA o AAAA-MM';per.maxLength=10;
 geoFiles=gEl('input',null,box);geoFiles.type='file';geoFiles.accept='.json,.geojson';geoFiles.multiple=true;
 geoStatus=gEl('p','Sin cartografía importada.',box);geoStatus.setAttribute('role','status');
 const mapNode=gEl('div',null,box);mapNode.style.cssText='height:380px;background:#f0f4ef;border-radius:10px';
 if(window.L){geoMap=L.map(mapNode,{attributionControl:false}).setView([29.5,-110.5],6);setTimeout(()=>geoMap?.invalidateSize(),100)}else geoStatus.textContent='Biblioteca de mapas no disponible.';
 gEl('small','Casos por AGEB: 1 amarillo · 2–4 ocre · 5–9 naranja · ≥10 rojo. Conteos, no tasas ni niveles de riesgo.',box);
 const importButton=button('Cargar polígonos locales',async()=>{const owner=geoPanel;try{if(!/^[0-9]{4}(-[0-9]{2}(-[0-9]{2})?)?$/.test(per.value.trim()))throw Error('Especifica periodo cartográfico válido');const files=[...geoFiles.files];if(!files.length||files.reduce((n,f)=>n+f.size,0)>80e6)throw Error('Selecciona GeoJSON de hasta 80 MB en total');const all=[];for(const f of files){const j=JSON.parse(await f.text());if(j.type!=='FeatureCollection'||!Array.isArray(j.features)||!j.features.length||!j.features.every(isGeoFeature))throw Error('GeoJSON inválido: se requieren polígonos AGEB de Sonora en WGS84 y CVEGEO completa');all.push(...j.features)}if(owner!==geoPanel||!geoAdmin())return;geoRows=all;geoPeriod=per.value.trim();drawGeo()}catch(e){if(owner===geoPanel&&geoStatus)geoStatus.textContent=e.message}});box.insertBefore(importButton,mapNode);
 const officialNote=gEl('p','Descarga directa de ambas capas estatales desde INEGI. Confirma el periodo vigente en su catálogo antes de cargar; la plataforma no lo deduce de la fecha de descarga.',box);
 const officialCheck=gEl('label',null,box);const verifiedPeriod=gEl('input',null,officialCheck);verifiedPeriod.type='checkbox';officialCheck.append(document.createTextNode(' He comprobado el periodo de las capas oficiales indicado arriba.'));
 per.addEventListener('input',()=>{verifiedPeriod.checked=false});
 const officialBtn=button('Descargar y cargar AGEB oficiales de Sonora',async()=>{
  const owner=geoPanel,uid=window.NFS_V1_BRIDGE?.getUser?.()?.id,period=per.value.trim();
  if(!owner||!uid||!geoAdmin())return;
  if(!verifiedPeriod.checked||!/^\d{4}(?:-\d{2}(?:-\d{2})?)?$/.test(period)){geoStatus.textContent='Indica y confirma el periodo oficial antes de descargar.';return}
  officialBtn.disabled=true;importButton.disabled=true;geoStatus.textContent='Descargando geometrías públicas de INEGI…';
  const controller=new AbortController();const timeout=setTimeout(()=>controller.abort(),60000);
  const stillValid=()=>owner===geoPanel&&geoAdmin()&&window.NFS_V1_BRIDGE?.getUser?.()?.id===uid;
  try{
   const all=[];let bytes=0;
   for(const [type,len] of [['agebu',13],['agebr',9]]){
    const res=await fetch('https://gaia.inegi.org.mx/wscatgeo/v2/geo/'+type+'/26',{credentials:'omit',referrerPolicy:'no-referrer',signal:controller.signal});
    if(!res.ok)throw Error('INEGI respondió HTTP '+res.status);
    const declared=Number(res.headers.get('content-length')||0);if(declared+bytes>80e6)throw Error('Las capas superan 80 MB; importa archivos locales optimizados');
    const raw=await res.text();bytes+=new Blob([raw]).size;if(bytes>80e6)throw Error('Las capas superan 80 MB; importa archivos locales optimizados');
    if(!stillValid())return;
    const data=JSON.parse(raw);
    if(data.type!=='FeatureCollection'||!Array.isArray(data.features)||!data.features.length||!data.features.every(f=>isGeoFeature(f)&&geoKey(f).length===len))throw Error('La respuesta oficial no coincide con el formato AGEB esperado. Verifica el GeoJSON antes de usarlo.');
    all.push(...data.features);
   }
   if(!stillValid())return;
   if(per.value.trim()!==period||!verifiedPeriod.checked)throw Error('El periodo cambió durante la descarga; vuelve a confirmarlo.');
   geoRows=all;geoPeriod=period;drawGeo();if(!geoData)geoStatus.textContent=all.length+' polígonos cargados; actualiza indicadores.';
  }catch(e){if(stillValid())geoStatus.textContent='No se pudieron cargar las capas oficiales: '+(e.name==='AbortError'?'tiempo de espera agotado':e.message)+'. Usa los enlaces de descarga e importa los archivos localmente.'}
  finally{clearTimeout(timeout);if(stillValid()){officialBtn.disabled=false;importButton.disabled=false}}
 });
 box.append(officialBtn);
 loadGeo();
}
function initGeo(){const panel=document.querySelector('.nfs-map-panel');if(!panel)return;const b=button('Panorama territorial · AGEB',()=>openGeo(panel));panel.insertBefore(b,panel.querySelector('.nfs-map-frame'));window.addEventListener('nf:logout',gClean);const view=$('viewerSection');if(view)new MutationObserver(()=>{if(view.hidden)gClean()}).observe(view,{attributes:true,attributeFilter:['hidden']})}

function init(){const brand=document.querySelector('.seed-brand h2');if(brand&&brand.textContent.trim()==='Nutriendo Futuros Saludables')brand.textContent='Nutriendo Futuros';initNominal();initBajas();initGeo();const body=$('recordsBody'),detail=$('detailContent');if(body)new MutationObserver(wirePending).observe(body,{childList:true});if(detail)new MutationObserver(wirePending).observe(detail,{childList:true});wirePending();const panel=document.querySelector('.nfs-map-panel');if(panel){const box=document.createElement('div');box.style.cssText='display:flex;align-items:center;gap:10px;flex-wrap:wrap;margin:12px 0;padding:12px;background:#edf5ee;border:1px solid #cce3d4;border-radius:12px';const btn=button('🔒 Mostrar folios privados',()=>toggle(btn));mapButton=btn;const msg=document.createElement('span');msg.id='nf-extra-message';msg.textContent='Capa exclusiva del visor autenticado; el mapa público no muestra folios.';box.append(btn,msg);panel.insertBefore(box,panel.querySelector('.nfs-map-frame'));const list=document.createElement('div');list.id='nf-private-list';list.hidden=true;list.style.cssText='margin:12px 0;padding:12px;border:1px solid #cce3d4;border-radius:12px;overflow-x:auto';panel.insertBefore(list,panel.querySelector('.nfs-map-frame'));panel.querySelector('iframe')?.addEventListener('load',()=>{if(active)send()})}}
window.addEventListener('nf:logout',()=>{clearPrivate();notify('Capa privada borrada al cerrar sesión');});
if(document.readyState==='loading')document.addEventListener('DOMContentLoaded',init,{once:true});else init();
})();
/* Módulo territorial: reutiliza la sesión privada del visor. */
(()=>{const s=document.createElement('script');s.src=new URL('nf-operativo-territorial.js?v=20261218-visual',document.currentScript?.src||location.href).href;s.defer=true;document.head.append(s)})();

/* Capacitación nominal en alta y edición de folio. */
(()=>{const s=document.createElement('script');s.src=new URL('nf-capacitacion-paciente.js?v=20261211-1',document.currentScript?.src||location.href).href;s.defer=true;document.head.append(s)})();

/* Asistente de domicilios en el formulario nominal. */
(()=>{const s=document.createElement('script');s.src=new URL('nf-geo-captura.js?v=20261211-1',document.currentScript?.src||location.href).href;s.defer=true;document.head.append(s)})();
