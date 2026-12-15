-- AURA GEO 006 · CANDIDATE ONLY. NOT APPLIED.
-- Must verify prevalidation, authorization, municipality mapping, audit triggers, and synthetic test in staging.
BEGIN;
CREATE OR REPLACE FUNCTION public.nf_registrar_cedula(p_documento jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE u uuid:=auth.uid(); p nf_private.perfiles%ROWTYPE; ident jsonb; consultas jsonb;
 d smallint; nombre text; sexo text; curp text; dob date; clave text;
 existe nf_private.pacientes%ROWTYPE; numero bigint; folio_nuevo text; paciente_nuevo uuid;
 c jsonb; n integer:=0; fecha_primera date;
BEGIN
 IF u IS NULL THEN RAISE EXCEPTION 'Sesión requerida'; END IF;
 SELECT * INTO p FROM nf_private.perfiles WHERE user_id=u AND activo;
 IF NOT FOUND OR p.rol NOT IN ('admin_maestro','admin_estatal','supervisor_distrital','promotor_salud') THEN RAISE EXCEPTION 'No autorizado para capturar'; END IF;
 IF p_documento IS NULL OR jsonb_typeof(p_documento)<>'object' OR length(p_documento::text)>65000 THEN RAISE EXCEPTION 'Documento inválido'; END IF;
 ident:=p_documento->'identidad'; consultas:=p_documento->'consultas';
 IF jsonb_typeof(ident)<>'object' OR jsonb_typeof(consultas)<>'array' OR jsonb_array_length(consultas) NOT BETWEEN 1 AND 12 THEN RAISE EXCEPTION 'Cédula incompleta'; END IF;
 IF ident->>'autorizacion' IS DISTINCT FROM 'si' THEN RAISE EXCEPTION 'Registro sin autorización documentada'; END IF;
 IF p.rol IN ('admin_estatal','admin_maestro') THEN d:=nullif(ident->>'distrito_id','')::smallint;
 ELSE d:=p.distrito_id;
 END IF;
 IF d IS NULL OR d NOT BETWEEN 1 AND 6 THEN RAISE EXCEPTION 'Distrito inválido'; END IF;
 nombre:=nf_private.normalizar(coalesce(ident->>'nombre',''));
 sexo:=upper(coalesce(ident->>'sexo',''));
 curp:=nullif(upper(trim(coalesce(ident->>'curp',''))),'');
 IF length(nombre) NOT BETWEEN 3 AND 160 OR sexo NOT IN ('F','M') THEN RAISE EXCEPTION 'Identidad esencial insuficiente'; END IF;
 IF curp IS NOT NULL AND curp !~ '^[A-Z0-9]{18}$' THEN RAISE EXCEPTION 'CURP con formato inválido'; END IF;
 dob:=nullif(ident->>'fecha_nacimiento','')::date;
 fecha_primera:=nullif(ident->>'primera_evaluacion','')::date;
 IF dob IS NULL OR dob>current_date OR fecha_primera IS NULL OR fecha_primera<dob OR fecha_primera>current_date THEN RAISE EXCEPTION 'Fechas inválidas'; END IF;
   IF curp IS NOT NULL THEN
    IF NOT nf_private.nfs_curp_estructura_correcta(curp) THEN RAISE EXCEPTION 'CURP con estructura o digito verificador invalidos'; END IF;
    IF substring(curp from 5 for 6)<>pg_catalog.to_char(dob,'YYMMDD')
       OR substring(curp from 11 for 1)<>(CASE WHEN sexo='M' THEN 'H' ELSE 'M' END)
       OR (extract(year from dob)>=2000 AND substring(curp from 17 for 1) !~ '^[A-J]$')
       OR (extract(year from dob)<2000 AND substring(curp from 17 for 1) !~ '^[0-9]$')
    THEN RAISE EXCEPTION 'CURP no coincide con fecha o sexo; verificar documento'; END IF;
   END IF;
 clave:=nombre||'|'||dob::text||'|'||sexo;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(clave,0));
 SELECT * INTO existe FROM nf_private.pacientes
 WHERE (NULLIF(upper(trim(coalesce(ident->>'curp',''))),'') IS NOT NULL AND pacientes.curp=NULLIF(upper(trim(coalesce(ident->>'curp',''))),'')) OR claves_identidad=clave
 ORDER BY CASE WHEN distrito_id=d THEN 0 ELSE 1 END,creado_en LIMIT 1;
 IF FOUND THEN
    INSERT INTO nf_private.auditoria(usuario_id,accion,folio,detalle) VALUES(u,'intento_registro_repetido',existe.folio,jsonb_build_object('distrito',d));
    RETURN jsonb_build_object('estado','requiere_revision','folio',CASE WHEN p.rol IN ('admin_estatal','admin_maestro') THEN existe.folio ELSE NULL END);
 END IF;
 UPDATE nf_private.folios_distritales SET ultimo_numero=ultimo_numero+1
  WHERE distrito_id=d AND ultimo_numero<99999999 RETURNING ultimo_numero INTO numero;
 IF numero IS NULL THEN RAISE EXCEPTION 'Folios agotados'; END IF;
 folio_nuevo:='NF-DS'||d||'-'||pg_catalog.lpad(numero::text,8,'0');
 INSERT INTO nf_private.pacientes(folio,distrito_id,nombre,fecha_nacimiento,sexo,curp,cuidador,direccion,telefono,claves_identidad,clues,municipio,localidad,primera_evaluacion,datos_contexto,creado_por,determinantes_salud)
 VALUES(folio_nuevo,d,nombre,dob,sexo,curp,trim(ident->>'cuidador'),ident->>'direccion',ident->>'telefono',clave,upper(trim(ident->>'clues')),trim(ident->>'municipio'),trim(ident->>'localidad'),fecha_primera,
  -- Almacenar solo el código escolar, nunca posición exacta de vivienda en JSON contextual
  jsonb_build_object('escuela_cct',nullif(upper(trim(coalesce(ident->>'escuela_cct',''))),''),
                      'entidad_nacimiento_curp_codigo',CASE WHEN curp IS NULL THEN NULL ELSE substring(curp from 12 for 2) END),u,coalesce(p_documento->'determinantes_salud','{}'::jsonb))
 RETURNING id INTO paciente_nuevo;
 -- Structured capture only; legacy clients retain existing behavior.
 IF ident ? 'estado_residencia' THEN
  IF ident->>'estado_residencia' IS DISTINCT FROM 'Sonora' OR coalesce(ident->>'codigo_postal','') !~ '^[0-9]{5}
 UPDATE nf_private.pacientes SET validacion_modalidad='SITIO', validado_en_sitio_en=now(), validado_en_sitio_por=u WHERE id=paciente_nuevo;
 FOR c IN SELECT value FROM pg_catalog.jsonb_array_elements(consultas) LOOP
   n:=n+1;
   IF jsonb_typeof(c)<>'object' OR nullif(c->>'fecha_valoracion','') IS NULL OR pg_catalog.length(c::text)>14000 THEN RAISE EXCEPTION 'Valoración inválida'; END IF;
   INSERT INTO nf_private.seguimientos(paciente_id,numero_consulta,fecha_valoracion,cedula,capturado_por)
   VALUES(paciente_nuevo,n,(c->>'fecha_valoracion')::date,c,u);
 END LOOP;
 INSERT INTO nf_private.eventos_seguimiento(paciente_id,distrito_id,tipo,ocurrido_en,registrado_por)
 VALUES(paciente_nuevo,d,'TAMIZAJE',fecha_primera::timestamptz,u);
 INSERT INTO nf_private.auditoria(usuario_id,accion,folio,detalle)
 VALUES(u,'registro_creado',folio_nuevo,jsonb_build_object('distrito',d,'valoraciones',n));
 IF p_documento ? 'capacitacion' THEN
  IF jsonb_typeof(p_documento->'capacitacion')<>'object' OR jsonb_typeof(p_documento->'capacitacion'->'temas')<>'array' THEN RAISE EXCEPTION 'Capacitación inválida'; END IF;
  PERFORM public.nf_paciente_capacitacion_guardar(folio_nuevo,nullif(p_documento->'capacitacion'->>'fecha','')::date,ARRAY(SELECT x::smallint FROM jsonb_array_elements_text(p_documento->'capacitacion'->'temas') x),null,null);
 END IF;
 RETURN jsonb_build_object('estado','nuevo','folio',folio_nuevo,'validacion_modalidad','SITIO',
  'datos_incompletos',(SELECT datos_incompletos FROM nf_private.pacientes WHERE id=paciente_nuevo),
  'campos_faltantes',(SELECT campos_faltantes FROM nf_private.pacientes WHERE id=paciente_nuevo));
END $function$
 OR ident->>'codigo_postal'='00000' OR NOT EXISTS(
   SELECT 1 FROM (VALUES ('26001','Aconchi'),
('26002','Agua Prieta'),
('26003','Alamos'),
('26004','Altar'),
('26005','Arivechi'),
('26006','Arizpe'),
('26007','Atil'),
('26008','Bacadéhuachi'),
('26009','Bacanora'),
('26010','Bacerac'),
('26011','Bacoachi'),
('26012','Bácum'),
('26013','Banámichi'),
('26014','Baviácora'),
('26015','Bavispe'),
('26016','Benjamín Hill'),
('26017','Caborca'),
('26018','Cajeme'),
('26019','Cananea'),
('26020','Carbó'),
('26021','La Colorada'),
('26022','Cucurpe'),
('26023','Cumpas'),
('26024','Divisaderos'),
('26025','Empalme'),
('26026','Etchojoa'),
('26027','Fronteras'),
('26028','Granados'),
('26029','Guaymas'),
('26030','Hermosillo'),
('26031','Huachinera'),
('26032','Huásabas'),
('26033','Huatabampo'),
('26034','Huépac'),
('26035','Imuris'),
('26036','Magdalena'),
('26037','Mazatán'),
('26038','Moctezuma'),
('26039','Naco'),
('26040','Nácori Chico'),
('26041','Nacozari de García'),
('26042','Navojoa'),
('26043','Nogales'),
('26044','Onavas'),
('26045','Opodepe'),
('26046','Oquitoa'),
('26047','Pitiquito'),
('26048','Puerto Peñasco'),
('26049','Quiriego'),
('26050','Rayón'),
('26051','Rosario'),
('26052','Sahuaripa'),
('26053','San Felipe de Jesús'),
('26054','San Javier'),
('26055','San Luis Río Colorado'),
('26056','San Miguel de Horcasitas'),
('26057','San Pedro de la Cueva'),
('26058','Santa Ana'),
('26059','Santa Cruz'),
('26060','Sáric'),
('26061','Soyopa'),
('26062','Suaqui Grande'),
('26063','Tepache'),
('26064','Trincheras'),
('26065','Tubutama'),
('26066','Ures'),
('26067','Villa Hidalgo'),
('26068','Villa Pesqueira'),
('26069','Yécora'),
('26070','General Plutarco Elías Calles'),
('26071','Benito Juárez'),
('26072','San Ignacio Río Muerto')) AS c(code,nombre)
   JOIN nf_private.operativo_municipios m ON nf_private.campo_normaliza(m.municipio)=nf_private.campo_normaliza(c.nombre)
   WHERE c.code=ident->>'cvegeo_mun' AND nf_private.campo_normaliza(c.nombre)=nf_private.campo_normaliza(ident->>'municipio') AND m.distrito_id=d
  ) THEN RAISE EXCEPTION 'Domicilio estructurado inválido o municipio fuera del distrito'; END IF;
  IF ident->>'asistencia_escolar' IN ('No','No aplica') AND nullif(trim(ident->>'escuela_cct'),'') IS NOT NULL THEN RAISE EXCEPTION 'Asistencia escolar incompatible con CCT'; END IF;
  UPDATE nf_private.pacientes SET datos_contexto=coalesce(datos_contexto,'{}'::jsonb)||jsonb_strip_nulls(jsonb_build_object(
    'aura_geo',jsonb_strip_nulls(jsonb_build_object('estado','Sonora','cvegeo_mun',ident->>'cvegeo_mun','codigo_postal',ident->>'codigo_postal','cvegeo_asentamiento',left(nullif(ident->>'cvegeo_asentamiento',''),40),'id_vialidad',left(nullif(ident->>'id_vialidad',''),40),'vialidad',left(nullif(ident->>'vialidad',''),200),'numero_exterior',left(nullif(ident->>'numero_exterior',''),40),'numero_interior',left(nullif(ident->>'numero_interior',''),40),'referencias_domicilio',left(nullif(ident->>'referencias_domicilio',''),250))),
    'asistencia_escolar',CASE WHEN ident->>'asistencia_escolar' IN ('Sí','No','No se conoce','No aplica') THEN ident->>'asistencia_escolar' ELSE NULL END,
    'municipio_escolar',CASE WHEN ident->>'municipio_escolar' IN (SELECT x.code FROM (VALUES ('26001'),('26002'),('26003'),('26004'),('26005'),('26006'),('26007'),('26008'),('26009'),('26010'),('26011'),('26012'),('26013'),('26014'),('26015'),('26016'),('26017'),('26018'),('26019'),('26020'),('26021'),('26022'),('26023'),('26024'),('26025'),('26026'),('26027'),('26028'),('26029'),('26030'),('26031'),('26032'),('26033'),('26034'),('26035'),('26036'),('26037'),('26038'),('26039'),('26040'),('26041'),('26042'),('26043'),('26044'),('26045'),('26046'),('26047'),('26048'),('26049'),('26050'),('26051'),('26052'),('26053'),('26054'),('26055'),('26056'),('26057'),('26058'),('26059'),('26060'),('26061'),('26062'),('26063'),('26064'),('26065'),('26066'),('26067'),('26068'),('26069'),('26070'),('26071'),('26072')) x(code)) THEN ident->>'municipio_escolar' ELSE NULL END)
  )) WHERE id=paciente_nuevo;
 END IF;
 UPDATE nf_private.pacientes SET validacion_modalidad='SITIO', validado_en_sitio_en=now(), validado_en_sitio_por=u WHERE id=paciente_nuevo;
 FOR c IN SELECT value FROM pg_catalog.jsonb_array_elements(consultas) LOOP
   n:=n+1;
   IF jsonb_typeof(c)<>'object' OR nullif(c->>'fecha_valoracion','') IS NULL OR pg_catalog.length(c::text)>14000 THEN RAISE EXCEPTION 'Valoración inválida'; END IF;
   INSERT INTO nf_private.seguimientos(paciente_id,numero_consulta,fecha_valoracion,cedula,capturado_por)
   VALUES(paciente_nuevo,n,(c->>'fecha_valoracion')::date,c,u);
 END LOOP;
 INSERT INTO nf_private.eventos_seguimiento(paciente_id,distrito_id,tipo,ocurrido_en,registrado_por)
 VALUES(paciente_nuevo,d,'TAMIZAJE',fecha_primera::timestamptz,u);
 INSERT INTO nf_private.auditoria(usuario_id,accion,folio,detalle)
 VALUES(u,'registro_creado',folio_nuevo,jsonb_build_object('distrito',d,'valoraciones',n));
 IF p_documento ? 'capacitacion' THEN
  IF jsonb_typeof(p_documento->'capacitacion')<>'object' OR jsonb_typeof(p_documento->'capacitacion'->'temas')<>'array' THEN RAISE EXCEPTION 'Capacitación inválida'; END IF;
  PERFORM public.nf_paciente_capacitacion_guardar(folio_nuevo,nullif(p_documento->'capacitacion'->>'fecha','')::date,ARRAY(SELECT x::smallint FROM jsonb_array_elements_text(p_documento->'capacitacion'->'temas') x),null,null);
 END IF;
 RETURN jsonb_build_object('estado','nuevo','folio',folio_nuevo,'validacion_modalidad','SITIO',
  'datos_incompletos',(SELECT datos_incompletos FROM nf_private.pacientes WHERE id=paciente_nuevo),
  'campos_faltantes',(SELECT campos_faltantes FROM nf_private.pacientes WHERE id=paciente_nuevo));
END $function$;
CREATE OR REPLACE FUNCTION public.nf_guardar_editor(p_folio text, p_consulta integer, p_cambios jsonb, p_motivo text, p_version text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
 -- Legacy rectifications must not leave stale structured values.
 IF EXISTS(SELECT 1 FROM unnest(array['direccion','municipio','localidad']) t(key) WHERE a->t.key IS DISTINCT FROM d->t.key) THEN ctx:=ctx-'aura_geo'; END IF;
 IF a->'escuela_cct' IS DISTINCT FROM d->'escuela_cct' THEN ctx:=ctx-array['municipio_escolar','asistencia_escolar']; END IF;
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
end $function$;
COMMIT;
