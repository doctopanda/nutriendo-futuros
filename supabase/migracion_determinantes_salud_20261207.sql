-- Optional household health determinants; no backfill of answers.
create or replace function nf_private.nf_determinantes_validos(p jsonb)
returns boolean language plpgsql immutable set search_path='' as $$
begin
 if p is null or pg_catalog.jsonb_typeof(p)<>'object' then return false; end if;
 return not exists(select 1 from pg_catalog.jsonb_each(p) e
 where e.key not in ('agua_potable','drenaje','electricidad','calle_pavimentada','consumo_sustancias_hogar','hacinamiento','inseguridad_alimentaria','falta_refrigeracion','falta_saneamiento','combustible_contaminante','barrera_acceso_salud','barrera_transporte','inestabilidad_vivienda','exposicion_humo_tabaco') or pg_catalog.jsonb_typeof(e.value)<>'boolean');
end $$;
revoke all on function nf_private.nf_determinantes_validos(jsonb) from public,anon,authenticated;
alter table nf_private.pacientes add column determinantes_salud jsonb not null default '{}'::jsonb
 constraint nf_determinantes_validos_chk check(nf_private.nf_determinantes_validos(determinantes_salud));
comment on column nf_private.pacientes.determinantes_salud is 'Opcional: true presente, false ausente, clave omitida sin registrar. No interviene en integridad de captura.';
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
 RETURN jsonb_build_object('estado','nuevo','folio',folio_nuevo,'validacion_modalidad','SITIO',
  'datos_incompletos',(SELECT datos_incompletos FROM nf_private.pacientes WHERE id=paciente_nuevo),
  'campos_faltantes',(SELECT campos_faltantes FROM nf_private.pacientes WHERE id=paciente_nuevo));
END $function$
;
create or replace function public.nf_determinantes_folio(p_folio text,p_cambios jsonb default null)
returns jsonb language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); p nf_private.perfiles%rowtype; v nf_private.pacientes%rowtype; nuevo jsonb; k text; val jsonb; cambios text[]:=array[]::text[];
begin
 if u is null then raise exception 'Sesión requerida'; end if;
 select * into p from nf_private.perfiles where user_id=u and activo;
 if not found or p.rol not in ('admin_estatal','admin_maestro','supervisor_distrital','promotor_salud') then raise exception 'Sin acceso'; end if;
 select * into v from nf_private.pacientes where folio=p_folio and baja_en is null for update;
 if not found or (p.rol not in ('admin_estatal','admin_maestro') and v.distrito_id is distinct from p.distrito_id) or (p.rol='promotor_salud' and v.creado_por is distinct from u) then raise exception 'Folio no autorizado'; end if;
 if p_cambios is null then
  insert into nf_private.auditoria(usuario_id,accion,folio,detalle) values(u,'consulta_determinantes',v.folio,'{}'::jsonb);
  return v.determinantes_salud;
 end if;
 if pg_catalog.jsonb_typeof(p_cambios)<>'object' or pg_catalog.length(p_cambios::text)>4000 then raise exception 'Determinantes inválidos'; end if;
 nuevo:=v.determinantes_salud;
 for k,val in select key,value from pg_catalog.jsonb_each(p_cambios) loop
  if k not in ('agua_potable','drenaje','electricidad','calle_pavimentada','consumo_sustancias_hogar','hacinamiento','inseguridad_alimentaria','falta_refrigeracion','falta_saneamiento','combustible_contaminante','barrera_acceso_salud','barrera_transporte','inestabilidad_vivienda','exposicion_humo_tabaco') or pg_catalog.jsonb_typeof(val) not in ('boolean','null') then raise exception 'Determinante no permitido'; end if;
  if nuevo->k is distinct from val then
   if val='null'::jsonb then nuevo:=nuevo-k; else nuevo:=pg_catalog.jsonb_set(nuevo,array[k],val,true); end if;
   cambios:=pg_catalog.array_append(cambios,k);
  end if;
 end loop;
 if nuevo is distinct from v.determinantes_salud then
  update nf_private.pacientes set determinantes_salud=nuevo,actualizado_en=now() where id=v.id;
  insert into nf_private.auditoria(usuario_id,accion,folio,detalle) values(u,'editar_determinantes',v.folio,pg_catalog.jsonb_build_object('campos',cambios));
 end if;
 return nuevo;
end $$;
revoke all on function public.nf_determinantes_folio(text,jsonb) from public,anon,authenticated;
grant execute on function public.nf_determinantes_folio(text,jsonb) to authenticated;
