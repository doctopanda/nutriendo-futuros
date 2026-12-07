
create or replace function nf_private.nf_editor_paciente(p_folio text, p_lock boolean default false)
returns nf_private.pacientes language plpgsql security invoker set search_path='' as $$
declare p nf_private.perfiles%rowtype; v nf_private.pacientes%rowtype;
begin
 select * into p from nf_private.perfiles where user_id=auth.uid() and activo;
 if not found or p.rol not in ('admin_maestro','admin_estatal','supervisor_distrital','promotor_salud') then raise exception 'Acceso denegado' using errcode='42501'; end if;
 if p_lock then select * into v from nf_private.pacientes where folio=p_folio and baja_en is null and (p.rol in ('admin_maestro','admin_estatal') or distrito_id=p.distrito_id) for update;
 else select * into v from nf_private.pacientes where folio=p_folio and baja_en is null and (p.rol in ('admin_maestro','admin_estatal') or distrito_id=p.distrito_id); end if;
 if not found then raise exception 'Folio no disponible o fuera de jurisdicción' using errcode='42501'; end if;
 return v;
end $$;
revoke all on function nf_private.nf_editor_paciente(text,boolean) from public,anon,authenticated;

create or replace function nf_private.nf_editor_identidad(v nf_private.pacientes)
returns jsonb language sql stable security invoker set search_path='' as $$
select jsonb_build_object('nombre',v.nombre,'curp',v.curp,'sexo',v.sexo,'fecha_nacimiento',v.fecha_nacimiento,'cuidador',v.cuidador,'direccion',v.direccion,'telefono',v.telefono,'clues',v.clues,'municipio',v.municipio,'localidad',v.localidad,'primera_evaluacion',v.primera_evaluacion,'escuela_cct',v.datos_contexto->'escuela_cct','comidas_dia',v.datos_contexto->'comidas_dia','afiliacion',v.datos_contexto->'afiliacion','institucion_afiliacion',v.datos_contexto->'institucion_afiliacion','atencion_nutricional',v.datos_contexto->'atencion_nutricional','tipo_atencion',v.datos_contexto->'tipo_atencion','estatus',v.estatus)
$$;
revoke all on function nf_private.nf_editor_identidad(nf_private.pacientes) from public,anon,authenticated;

create or replace function nf_private.nf_editor_visita(c jsonb)
returns jsonb language sql immutable security invoker set search_path='' as $$
select coalesce(jsonb_object_agg(key,value),'{}'::jsonb) from jsonb_each(c) where key=any(array['fecha_valoracion','edad_anos','edad_meses','talla_cm','peso_kg','pbm_cm','hgb','lactancia','tomas_dia','biberon','otros_alimentos','agua','gripe_tos','fiebre','diarrea','vomito','anorexia','discapacidad','tipo_discapacidad','prueba_apetito','edema','grado_edema','pz_plt','pz_lte','pz_pe','clasificacion_pz','clasificacion_pbm','desparasitacion','dosis_desparasitacion','micronutrientes','dosis_micronutrientes','intervencion','sobres','aceptabilidad','resultado','abandono','fecha_proxima_revision'])
$$;
revoke all on function nf_private.nf_editor_visita(jsonb) from public,anon,authenticated;

create or replace function public.nf_obtener_editor(p_folio text)
returns jsonb language plpgsql security definer set search_path='' as $$
declare v nf_private.pacientes%rowtype; ident jsonb; visitas jsonb;
begin
 v:=nf_private.nf_editor_paciente(p_folio,false);
 ident:=nf_private.nf_editor_identidad(v);
 select coalesce(jsonb_agg(jsonb_build_object('numero_consulta',s.numero_consulta,'datos',nf_private.nf_editor_visita(s.cedula)||jsonb_build_object('fecha_valoracion',s.fecha_valoracion),'version',md5(s.cedula::text||s.fecha_valoracion::text||v.fecha_nacimiento::text||v.sexo||v.primera_evaluacion::text)) order by s.numero_consulta),'[]'::jsonb) into visitas from nf_private.seguimientos s where s.paciente_id=v.id;
 insert into nf_private.auditoria(usuario_id,accion,folio,detalle) values(auth.uid(),'consulta_editor_expediente',v.folio,jsonb_build_object('distrito_id',v.distrito_id));
 return jsonb_build_object('folio',v.folio,'distrito_id',v.distrito_id,'identidad',ident,'version',md5(ident::text),'consultas',visitas);
end $$;
revoke all on function public.nf_obtener_editor(text) from public,anon;
grant execute on function public.nf_obtener_editor(text) to authenticated;

create or replace function nf_private.nf_editor_log(p_folio text,p_accion text,p_motivo text,p_antes jsonb,p_despues jsonb,p_consulta integer default null)
returns void language plpgsql security invoker set search_path='' as $$
declare a jsonb; d jsonb;
begin
 select coalesce(jsonb_object_agg(k,p_antes->k),'{}'::jsonb),coalesce(jsonb_object_agg(k,p_despues->k),'{}'::jsonb) into a,d
 from (select jsonb_object_keys(p_antes) k union select jsonb_object_keys(p_despues)) x where p_antes->k is distinct from p_despues->k;
 if a='{}'::jsonb then return; end if;
 insert into nf_private.auditoria(usuario_id,accion,folio,detalle) values(auth.uid(),p_accion,p_folio,jsonb_build_object('motivo',p_motivo,'consulta_numero',p_consulta,'antes',a,'despues',d,'fuente','servidor'));
end $$;
revoke all on function nf_private.nf_editor_log(text,text,text,jsonb,jsonb,integer) from public,anon,authenticated;

create or replace function public.nf_guardar_editor(p_folio text,p_consulta integer,p_cambios jsonb,p_motivo text,p_version text)
returns jsonb language plpgsql security definer set search_path='' as $$
declare v nf_private.pacientes%rowtype; s nf_private.seguimientos%rowtype; a jsonb; d jsonb; c jsonb; k text; val jsonb; n numeric; dob date; fv date; pe date; prox date; sx text; cp text; nm text; clave text; ctx jsonb; reset_z boolean:=false; edad interval; role_now text;
begin
 v:=nf_private.nf_editor_paciente(p_folio,true);
 select rol into role_now from nf_private.perfiles where user_id=auth.uid() and activo;
 if p_cambios is null or jsonb_typeof(p_cambios)<>'object' or p_cambios='{}'::jsonb or length(p_cambios::text)>14000 or length(btrim(coalesce(p_motivo,''))) not between 8 and 250 then raise exception 'Cambios o motivo inválidos'; end if;
 if p_consulta is null then
  a:=nf_private.nf_editor_identidad(v);
  if p_version is distinct from md5(a::text) then raise exception 'Expediente actualizado por otro usuario; vuelve a abrir el editor' using errcode='40001'; end if;
  if exists(select 1 from jsonb_object_keys(p_cambios) t(key) where not (a?t.key) or (t.key='estatus' and role_now not in ('admin_maestro','admin_estatal'))) then raise exception 'Campo no autorizado' using errcode='42501'; end if;
  for k,val in select key,value from jsonb_each(p_cambios) loop
   if jsonb_typeof(val) not in ('string','null','number') or length(coalesce(p_cambios->>k,''))>350 then raise exception 'Valor inválido: %',k; end if;
  end loop;
  d:=a||p_cambios;
  nm:=nf_private.normalizar(d->>'nombre'); sx:=upper(d->>'sexo'); dob:=nullif(d->>'fecha_nacimiento','')::date; pe:=nullif(d->>'primera_evaluacion','')::date; cp:=nullif(upper(btrim(d->>'curp')),'');
  if nm is null or length(nm) not between 3 and 160 or sx is null or sx not in ('F','M') or dob is null or pe is null or dob>pe or pe>current_date then raise exception 'Identidad o fechas inválidas'; end if;
  if exists(select 1 from nf_private.seguimientos where paciente_id=v.id and fecha_valoracion<pe) then raise exception 'Primera evaluación posterior a una consulta registrada'; end if;
  if cp is not null and (cp is distinct from v.curp or dob is distinct from v.fecha_nacimiento or sx is distinct from v.sexo) then
   if not nf_private.nfs_curp_estructura_correcta(cp) or substring(cp from 5 for 6)<>to_char(dob,'YYMMDD') or substring(cp from 11 for 1)<>(case when sx='M' then 'H' else 'M' end) or (extract(year from dob)>=2000 and substring(cp from 17 for 1)!~'^[A-J]$') or (extract(year from dob)<2000 and substring(cp from 17 for 1)!~'^[0-9]$') then raise exception 'CURP no coincide con la identidad o es inválida'; end if;
  end if;
  clave:=nm||'|'||dob::text||'|'||sx;
  perform pg_advisory_xact_lock(hashtextextended(clave,0));
  if exists(select 1 from nf_private.pacientes q where q.id<>v.id and (q.claves_identidad=clave or (cp is not null and q.curp=cp))) then raise exception 'Coincidencia con otro expediente; solicitar revisión administrativa'; end if;
  if d->>'estatus' not in ('seguimiento','egreso','defuncion','traslado','pendiente_revision') then raise exception 'Estatus inválido'; end if;
  if nullif(d->>'comidas_dia','') is not null and ((d->>'comidas_dia') !~ '^[0-9]+$' or (d->>'comidas_dia')::numeric>30) then raise exception 'Número de comidas inválido'; end if;
  ctx:=v.datos_contexto;
  for k in select unnest(array['escuela_cct','comidas_dia','afiliacion','institucion_afiliacion','atencion_nutricional','tipo_atencion']) loop
   if p_cambios?k then ctx:=jsonb_set(ctx,array[k],coalesce(d->k,'null'::jsonb),true); end if;
  end loop;
  ctx:=jsonb_set(ctx,array['entidad_nacimiento_curp_codigo'],coalesce(to_jsonb(substring(cp from 12 for 2)),'null'::jsonb),true);
  update nf_private.pacientes set nombre=nm,sexo=sx,fecha_nacimiento=dob,curp=cp,claves_identidad=clave,cuidador=nullif(btrim(d->>'cuidador'),''),direccion=nullif(btrim(d->>'direccion'),''),telefono=nullif(btrim(d->>'telefono'),''),clues=nullif(upper(btrim(d->>'clues')),''),municipio=nullif(btrim(d->>'municipio'),''),localidad=nullif(btrim(d->>'localidad'),''),primera_evaluacion=pe,datos_contexto=ctx,estatus=d->>'estatus',actualizado_en=now() where id=v.id;
  if dob is distinct from v.fecha_nacimiento or sx is distinct from v.sexo then
   for s in select * from nf_private.seguimientos where paciente_id=v.id order by numero_consulta for update loop
    edad:=age(s.fecha_valoracion,dob);
    c:=(s.cedula-array['pz_plt','pz_lte','pz_pe','clasificacion_pz','clasificacion_pbm'])||jsonb_build_object('edad_anos',extract(year from edad),'edad_meses',extract(month from edad));
    if c is distinct from s.cedula then update nf_private.seguimientos set cedula=c where id=s.id; perform nf_private.nf_editor_log(v.folio,'rectificacion_seguimiento',p_motivo,s.cedula,c,s.numero_consulta); end if;
   end loop;
   reset_z:=true;
  end if;
  select * into v from nf_private.pacientes where id=v.id;
  perform nf_private.nf_refrescar_auditoria_datos(v.id,'RECTIFICACION');
  perform nf_private.nf_editor_log(v.folio,'rectificacion_identidad',p_motivo,a,nf_private.nf_editor_identidad(v),null);
 else
  select * into s from nf_private.seguimientos where paciente_id=v.id and numero_consulta=p_consulta for update;
  if not found then raise exception 'Consulta inexistente'; end if;
  if p_version is distinct from md5(s.cedula::text||s.fecha_valoracion::text||v.fecha_nacimiento::text||v.sexo||v.primera_evaluacion::text) then raise exception 'Consulta actualizada; vuelve a abrir el editor' using errcode='40001'; end if;
  if nf_private.nf_editor_visita(p_cambios)<>p_cambios or p_cambios?'edad_anos' or p_cambios?'edad_meses' then raise exception 'Campo no autorizado o calculado automáticamente' using errcode='42501'; end if;
  for k,val in select key,value from jsonb_each(p_cambios) loop
   if jsonb_typeof(val) not in ('string','number','null') or length(coalesce(p_cambios->>k,''))>350 then raise exception 'Valor inválido: %',k; end if;
   if k=any(array['talla_cm','peso_kg','pbm_cm','hgb','pz_plt','pz_lte','pz_pe','tomas_dia','sobres']) and val<>'null'::jsonb then
    n:=(p_cambios->>k)::numeric;
    if n::text in ('NaN','Infinity','-Infinity') or (k='talla_cm' and (n<=0 or n>250)) or (k='peso_kg' and (n<=0 or n>300)) or (k='pbm_cm' and (n<=0 or n>80)) or (k='hgb' and (n<=0 or n>35)) or (k like 'pz_%' and abs(n)>15) or (k in ('tomas_dia','sobres') and (n<0 or n<>trunc(n) or n>10000)) then raise exception 'Medición fuera de rango: %',k; end if;
   end if;
  end loop;
  a:=s.cedula||jsonb_build_object('fecha_valoracion',s.fecha_valoracion);
  c:=a||p_cambios;
  fv:=nullif(c->>'fecha_valoracion','')::date; prox:=nullif(c->>'fecha_proxima_revision','')::date;
  if fv is null or fv<v.primera_evaluacion or fv<v.fecha_nacimiento or fv>current_date or (prox is not null and (prox<fv or prox>fv+365)) then raise exception 'Fechas de valoración o próxima revisión inválidas'; end if;
  if exists(select 1 from unnest(array['talla_cm','peso_kg','pbm_cm','fecha_valoracion','edema','grado_edema']) t(key) where a->t.key is distinct from c->t.key) then
   c:=c-array['pz_plt','pz_lte','pz_pe','clasificacion_pz','clasificacion_pbm']; reset_z:=true;
  end if;
  if nullif(c->>'clasificacion_pz','') is not null and c->>'clasificacion_pz' not in ('DAL','DAM','DAG','Sin DAI') then raise exception 'Clasificación Z inválida'; end if;
  if nullif(c->>'clasificacion_pbm','') is not null and c->>'clasificacion_pbm' not in ('Lactante en riesgo','DAL','DAM','DAG','Sin DAI') then raise exception 'Clasificación PBM inválida'; end if;
  edad:=age(fv,v.fecha_nacimiento);
  c:=c||jsonb_build_object('edad_anos',extract(year from edad),'edad_meses',extract(month from edad),'fecha_valoracion',fv);
  update nf_private.seguimientos set cedula=c,fecha_valoracion=fv where id=s.id;
  update nf_private.pacientes set actualizado_en=now() where id=v.id;
  perform nf_private.nf_editor_log(v.folio,'rectificacion_seguimiento',p_motivo,a,c,p_consulta);
 end if;
 return jsonb_build_object('estado','actualizado','folio',p_folio,'requiere_reclasificacion',reset_z);
end $$;
revoke all on function public.nf_guardar_editor(text,integer,jsonb,text,text) from public,anon;
grant execute on function public.nf_guardar_editor(text,integer,jsonb,text,text) to authenticated;
notify pgrst,'reload schema';
