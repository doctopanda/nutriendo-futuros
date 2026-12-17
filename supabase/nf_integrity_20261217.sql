-- NF INTEGRITY: version de mantenimiento del 17 de diciembre de 2026.
-- Aplicado en Supabase; no ejecutar dos veces sin revisar migraciones/triggers.
CREATE OR REPLACE FUNCTION nf_private.nf_integrity_valoracion(p_cedula jsonb,p_fecha date,p_primera date,p_nacimiento date)
RETURNS text[] LANGUAGE plpgsql STABLE SET search_path TO '' AS $$
DECLARE errores text[]:=ARRAY[]::text[]; k text; n numeric; prox date; raw text;
BEGIN
 IF p_cedula IS NULL OR jsonb_typeof(p_cedula)<>'object' THEN RETURN ARRAY['estructura_valoracion']; END IF;
 IF p_fecha IS NULL OR p_fecha>(now() at time zone 'America/Hermosillo')::date OR p_fecha<p_primera OR p_fecha<p_nacimiento THEN errores:=array_append(errores,'fecha_valoracion'); END IF;
 IF nullif(p_cedula->>'fecha_proxima_revision','') IS NOT NULL THEN
  BEGIN prox:=(p_cedula->>'fecha_proxima_revision')::date; IF prox<p_fecha OR prox>p_fecha+365 THEN errores:=array_append(errores,'fecha_proxima_revision'); END IF;
  EXCEPTION WHEN invalid_datetime_format OR datetime_field_overflow THEN errores:=array_append(errores,'fecha_proxima_revision'); END;
 END IF;
 FOREACH k IN ARRAY ARRAY['peso_kg','talla_cm','pbm_cm','hgb','pz_plt','pz_lte','pz_pe','tomas_dia','sobres'] LOOP
  raw:=nullif(btrim(p_cedula->>k),''); IF raw IS NULL THEN CONTINUE; END IF;
  BEGIN
   n:=raw::numeric;
   IF n::text IN ('NaN','Infinity','-Infinity') OR (k='peso_kg' AND (n<=0 OR n>300)) OR (k='talla_cm' AND (n<=0 OR n>250)) OR (k='pbm_cm' AND (n<=0 OR n>80)) OR (k='hgb' AND (n<=0 OR n>35)) OR (k LIKE 'pz_%' AND abs(n)>15) OR (k IN ('tomas_dia','sobres') AND (n<0 OR n<>trunc(n) OR n>10000)) THEN errores:=array_append(errores,k); END IF;
  EXCEPTION WHEN invalid_text_representation OR numeric_value_out_of_range THEN errores:=array_append(errores,k); END;
 END LOOP;
 RETURN errores;
END $$;
REVOKE ALL ON FUNCTION nf_private.nf_integrity_valoracion(jsonb,date,date,date) FROM PUBLIC,anon,authenticated;
CREATE OR REPLACE FUNCTION nf_private.nf_integrity_trigger_valoracion() RETURNS trigger LANGUAGE plpgsql SET search_path TO '' AS $$
DECLARE p nf_private.pacientes%ROWTYPE; err text[]; olderr text[];
BEGIN
 SELECT * INTO p FROM nf_private.pacientes WHERE id=NEW.paciente_id;
 IF NOT FOUND OR p.baja_en IS NOT NULL THEN RAISE EXCEPTION 'Expediente no activo'; END IF;
 err:=nf_private.nf_integrity_valoracion(NEW.cedula,NEW.fecha_valoracion,p.primera_evaluacion,p.fecha_nacimiento);
 IF TG_OP='UPDATE' THEN
   olderr:=nf_private.nf_integrity_valoracion(OLD.cedula,OLD.fecha_valoracion,p.primera_evaluacion,p.fecha_nacimiento);
   SELECT coalesce(array_agg(k),ARRAY[]::text[]) INTO err FROM unnest(err) k WHERE NOT (k=ANY(olderr) AND (NEW.cedula->k) IS NOT DISTINCT FROM (OLD.cedula->k) AND (k<>'fecha_valoracion' OR NEW.fecha_valoracion IS NOT DISTINCT FROM OLD.fecha_valoracion));
 END IF;
 IF cardinality(err)>0 THEN RAISE EXCEPTION 'Corrige valoraciones: %',array_to_string(err,', '); END IF;
 RETURN NEW;
END $$;
REVOKE ALL ON FUNCTION nf_private.nf_integrity_trigger_valoracion() FROM PUBLIC,anon,authenticated;
CREATE TRIGGER nf_integrity_valoracion_guard BEFORE INSERT OR UPDATE OF cedula,fecha_valoracion ON nf_private.seguimientos FOR EACH ROW EXECUTE FUNCTION nf_private.nf_integrity_trigger_valoracion();

CREATE OR REPLACE FUNCTION public.nf_prevalidar_cedula(p_documento jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare u uuid:=auth.uid(); p nf_private.perfiles%rowtype; i jsonb; a jsonb;
 d smallint; c jsonb; idx integer:=0; fv date; pe date; dob date; k text; faltantes jsonb; bloqueos jsonb:='[]'::jsonb;
begin
  select * into p from nf_private.perfiles where user_id=u and activo;
  if not found or p.rol not in ('admin_maestro','admin_estatal','supervisor_distrital','promotor_salud') then
     raise exception 'Acceso denegado';
  end if;
  if p_documento is null or pg_catalog.jsonb_typeof(p_documento)<>'object'
     or pg_catalog.length(p_documento::text)>65000 then raise exception 'Documento inválido'; end if;
  i:=p_documento->'identidad';a:=p_documento->'consultas';
  if pg_catalog.jsonb_typeof(i) IS DISTINCT FROM 'object' or pg_catalog.jsonb_typeof(a) IS DISTINCT FROM 'array' then
    raise exception 'Cédula sin estructura válida';
  end if;
  d:=case when p.rol in ('admin_maestro','admin_estatal') then nullif(i->>'distrito_id','')::smallint else p.distrito_id end;
  if d is null or d not between 1 and 6 then bloqueos:=bloqueos||'["distrito_id"]'::jsonb;end if;
  if i->>'autorizacion' is distinct from 'si' then bloqueos:=bloqueos||'["autorizacion"]'::jsonb;end if;
  if nullif(pg_catalog.btrim(coalesce(i->>'nombre','')),'') is null then bloqueos:=bloqueos||'["nombre"]'::jsonb;end if;
  if nullif(i->>'fecha_nacimiento','') is null then bloqueos:=bloqueos||'["fecha_nacimiento"]'::jsonb;end if;
  if i->>'sexo' not in ('F','M') or i->>'sexo' is null then bloqueos:=bloqueos||'["sexo"]'::jsonb;end if;
  if pg_catalog.jsonb_array_length(a)=0 or nullif(a->0->>'fecha_valoracion','') is null then bloqueos:=bloqueos||'["fecha_valoracion"]'::jsonb;end if;
  BEGIN
    dob:=nullif(i->>'fecha_nacimiento','')::date; pe:=nullif(i->>'primera_evaluacion','')::date;
    IF dob IS NULL OR pe IS NULL OR dob>pe OR pe>(now() at time zone 'America/Hermosillo')::date THEN bloqueos:=bloqueos||jsonb_build_array('fecha_nacimiento/primera_evaluacion'); END IF;
  EXCEPTION WHEN invalid_datetime_format OR datetime_field_overflow THEN bloqueos:=bloqueos||jsonb_build_array('fecha_nacimiento/primera_evaluacion'); END;
  IF jsonb_array_length(a) NOT BETWEEN 1 AND 12 THEN bloqueos:=bloqueos||jsonb_build_array('numero_consultas'); END IF;
  FOR c IN SELECT value FROM jsonb_array_elements(a) LOOP
    idx:=idx+1; fv:=NULL;
    BEGIN fv:=nullif(c->>'fecha_valoracion','')::date;
    EXCEPTION WHEN invalid_datetime_format OR datetime_field_overflow THEN fv:=NULL; END;
    FOREACH k IN ARRAY nf_private.nf_integrity_valoracion(c,fv,pe,dob) LOOP
      bloqueos:=bloqueos||jsonb_build_array('consulta_'||idx||'.'||k);
    END LOOP;
  END LOOP;
  faltantes:=nf_private.nf_evaluar_integridad(i,coalesce(a->0,'{}'::jsonb),d);
  return pg_catalog.jsonb_build_object('modalidad','SITIO','bloqueantes',bloqueos,'campos_faltantes',faltantes,
    'datos_incompletos',pg_catalog.jsonb_array_length(faltantes)>0,'guardable',pg_catalog.jsonb_array_length(bloqueos)=0);
end $function$
;
CREATE OR REPLACE FUNCTION public.nf_agregar_seguimiento(p_folio text, p_consulta jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE u uuid:=auth.uid();p nf_private.perfiles%ROWTYPE;v nf_private.pacientes%ROWTYPE;n integer;fv date;prox date;
BEGIN
 SELECT * INTO p FROM nf_private.perfiles WHERE user_id=u AND activo;
 IF NOT FOUND OR p.rol NOT IN ('admin_maestro','admin_estatal','supervisor_distrital','promotor_salud') THEN RAISE EXCEPTION 'Sin permiso de seguimiento'; END IF;
 SELECT * INTO v FROM nf_private.pacientes WHERE folio=p_folio AND baja_en IS NULL FOR UPDATE;
 IF NOT FOUND OR (p.rol NOT IN ('admin_estatal','admin_maestro') AND v.distrito_id IS DISTINCT FROM p.distrito_id) THEN RAISE EXCEPTION 'Folio no disponible'; END IF;
 IF jsonb_typeof(p_consulta)<>'object' OR length(p_consulta::text)>14000 THEN RAISE EXCEPTION 'Formato de consulta inválido'; END IF;
 fv:=nullif(p_consulta->>'fecha_valoracion','')::date;
 IF fv IS NULL OR fv>current_date OR fv<v.primera_evaluacion THEN RAISE EXCEPTION 'Fecha de valoración inválida'; END IF;
 prox:=nullif(p_consulta->>'fecha_proxima_revision','')::date;
 IF prox IS NOT NULL AND (prox<fv OR prox>fv+365) THEN RAISE EXCEPTION 'Próxima revisión fuera de intervalo permitido'; END IF;
 SELECT coalesce(max(numero_consulta),0)+1 INTO n FROM nf_private.seguimientos WHERE paciente_id=v.id;
 IF n>250 THEN RAISE EXCEPTION 'Número máximo de consultas alcanzado'; END IF;
 INSERT INTO nf_private.seguimientos(paciente_id,numero_consulta,fecha_valoracion,cedula,capturado_por)
 VALUES(v.id,n,fv,p_consulta,u);
 INSERT INTO nf_private.eventos_seguimiento(paciente_id,distrito_id,tipo,ocurrido_en,fecha_programada,registrado_por)
 VALUES(v.id,v.distrito_id,'VALORACION',fv::timestamptz,CASE WHEN prox IS NOT NULL THEN prox::timestamptz ELSE NULL END,u);
 INSERT INTO nf_private.auditoria(usuario_id,accion,folio,detalle)
 VALUES(u,'seguimiento_agregado',v.folio,jsonb_build_object('consulta_numero',n));
 RETURN jsonb_build_object('estado','ok','folio',v.folio,'consulta_numero',n);
END $function$
;
CREATE OR REPLACE FUNCTION nf_private.nf_integrity_prohibir_borrado() RETURNS trigger LANGUAGE plpgsql SET search_path TO '' AS $$
BEGIN RAISE EXCEPTION 'Borrado físico no permitido en %. Use baja reversible y bitácora.',TG_TABLE_NAME USING ERRCODE='42501'; END $$;
REVOKE ALL ON FUNCTION nf_private.nf_integrity_prohibir_borrado() FROM PUBLIC,anon,authenticated;
CREATE OR REPLACE FUNCTION nf_private.nf_integrity_auditar_mutacion() RETURNS trigger LANGUAGE plpgsql SET search_path TO '' AS $$
DECLARE viejo jsonb:='{}'; nuevo jsonb; cambios jsonb; folio_obj text; pid text; ref text;
BEGIN
 nuevo:=to_jsonb(NEW); IF TG_OP='UPDATE' THEN viejo:=to_jsonb(OLD); IF viejo=nuevo THEN RETURN NEW; END IF; END IF;
 SELECT coalesce(jsonb_agg(k ORDER BY k),'[]'::jsonb) INTO cambios FROM jsonb_object_keys(nuevo) k
 WHERE TG_OP='INSERT' OR (viejo->k IS DISTINCT FROM nuevo->k AND k NOT IN ('actualizado_en','auditoria_datos_actualizada_en'));
 IF TG_OP='UPDATE' AND cambios='[]'::jsonb THEN RETURN NEW; END IF;
 folio_obj:=nuevo->>'folio'; pid:=nuevo->>'paciente_id';
 IF folio_obj IS NULL AND pid IS NOT NULL THEN SELECT folio INTO folio_obj FROM nf_private.pacientes WHERE id::text=pid; END IF;
 ref:=coalesce(nuevo->>'id',nuevo->>'referencia_id',nuevo->>'user_id',nuevo->>'paciente_id');
 INSERT INTO nf_private.auditoria(usuario_id,accion,folio,detalle) VALUES(auth.uid(),'integridad_'||lower(TG_OP),folio_obj,jsonb_build_object('tabla',TG_TABLE_NAME,'registro_id',ref,'campos',cambios,'origen','trigger_servidor'));
 RETURN NEW;
END $$;
REVOKE ALL ON FUNCTION nf_private.nf_integrity_auditar_mutacion() FROM PUBLIC,anon,authenticated;
DO $$
DECLARE t text;
BEGIN
 FOREACH t IN ARRAY ARRAY['pacientes','seguimientos','paciente_capacitaciones','referencias','eventos_seguimiento','social_referencias','campo_viviendas','campo_visitas','campo_sesiones','campo_asistencias','campo_determinantes','campo_dif','campo_dif_historial','dif_actividades','dif_contexto','dif_autorizaciones','ejecutivo_dif_solicitudes','operativo_cortes','solicitudes_contacto','solicitudes_alta_usuario','documentos_institucionales','directorio_interinstitucional','leet_aliases'] LOOP
 EXECUTE format('CREATE TRIGGER nf_integrity_no_delete BEFORE DELETE OR TRUNCATE ON nf_private.%I FOR EACH STATEMENT EXECUTE FUNCTION nf_private.nf_integrity_prohibir_borrado()',t);
 EXECUTE format('CREATE TRIGGER nf_integrity_audit_row AFTER INSERT OR UPDATE ON nf_private.%I FOR EACH ROW EXECUTE FUNCTION nf_private.nf_integrity_auditar_mutacion()',t);
 END LOOP;
 FOREACH t IN ARRAY ARRAY['auditoria','bitacora_actividad','auditoria_datos','blackbox_eventos'] LOOP
 EXECUTE format('CREATE TRIGGER nf_integrity_append_only BEFORE UPDATE OR DELETE OR TRUNCATE ON nf_private.%I FOR EACH STATEMENT EXECUTE FUNCTION nf_private.nf_integrity_prohibir_borrado()',t);
 END LOOP;
END $$;
REVOKE EXECUTE ON FUNCTION public.nf_restaurar_expediente(text,text) FROM PUBLIC,anon,authenticated;