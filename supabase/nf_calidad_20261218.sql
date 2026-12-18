-- NF-CALIDAD: pendientes derivados, nunca altera expedientes ni clasificaciones.
CREATE OR REPLACE FUNCTION public.nf_calidad_panorama(p_distrito smallint DEFAULT NULL,p_municipio text DEFAULT NULL,p_colonia text DEFAULT NULL,p_estado text DEFAULT NULL,p_offset integer DEFAULT 0)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO '' AS $function$
DECLARE p jsonb; ds smallint; r jsonb;
BEGIN
p:=public.nf_mi_perfil(); ds:=p_distrito;
IF ds IS NOT NULL AND ds NOT BETWEEN 1 AND 6 THEN RAISE EXCEPTION 'Distrito inválido'; END IF;
IF p->>'rol' NOT IN ('admin_maestro','admin_estatal') THEN
 IF ds IS NOT NULL AND ds IS DISTINCT FROM (p->>'distrito_id')::smallint THEN RAISE EXCEPTION 'Distrito no autorizado' USING ERRCODE='42501'; END IF;
 ds:=(p->>'distrito_id')::smallint; IF ds IS NULL THEN RAISE EXCEPTION 'Distrito no autorizado' USING ERRCODE='42501'; END IF;
END IF;
IF (p_estado IS NOT NULL AND p_estado NOT IN ('rojo','ambar','verde')) OR p_offset IS NULL OR p_offset<0 THEN RAISE EXCEPTION 'Filtro inválido'; END IF;
WITH b AS (
 SELECT v.id,v.folio,v.distrito_id,v.datos_incompletos,
 CASE WHEN jsonb_typeof(v.campos_faltantes)='array' THEN jsonb_array_length(v.campos_faltantes) ELSE 0 END n_faltantes
 FROM nf_private.pacientes v
 WHERE v.baja_en IS NULL AND (ds IS NULL OR v.distrito_id=ds)
 AND (p_municipio IS NULL OR nf_private.campo_normaliza(coalesce(nullif(trim(v.municipio),''),'Sin municipio'))=nf_private.campo_normaliza(p_municipio))
 AND (p_colonia IS NULL OR nf_private.campo_normaliza(coalesce(nullif(trim(v.localidad),''),'Sin colonia/localidad'))=nf_private.campo_normaliza(p_colonia))
), a AS (
 SELECT b.*,s.id sid,s.fecha_valoracion,s.cedula,
 CASE WHEN s.cedula->>'clasificacion_pz'='DAG' OR s.cedula->>'clasificacion_pbm'='DAG' THEN 3 WHEN s.cedula->>'clasificacion_pz'='DAM' OR s.cedula->>'clasificacion_pbm'='DAM' THEN 2 WHEN s.cedula->>'clasificacion_pz'='DAL' OR s.cedula->>'clasificacion_pbm'='DAL' THEN 1 WHEN s.cedula->>'clasificacion_pbm'='Lactante en riesgo' THEN 0 WHEN s.cedula->>'clasificacion_pz'='Sin DAI' OR s.cedula->>'clasificacion_pbm'='Sin DAI' THEN -1 ELSE -2 END actual
 FROM b LEFT JOIN LATERAL (SELECT q.id,q.fecha_valoracion,q.cedula FROM nf_private.seguimientos q WHERE q.paciente_id=b.id ORDER BY q.fecha_valoracion DESC,q.numero_consulta DESC,q.id DESC LIMIT 1) s ON true
), f AS (
 SELECT folio,distrito_id,fecha_valoracion,actual,n_faltantes,datos_incompletos,
 CASE WHEN actual=-2 THEN 'rojo' WHEN datos_incompletos IS DISTINCT FROM false OR n_faltantes>0 THEN 'ambar' ELSE 'verde' END estado,
 CASE WHEN sid IS NULL THEN 'Sin valoración' WHEN actual=-2 AND nullif(trim(cedula->>'clasificacion_pz'),'') IS NULL AND nullif(trim(cedula->>'clasificacion_pbm'),'') IS NULL THEN 'Ambas clasificaciones vacías' WHEN actual=-2 THEN 'Clasificación no reconocida' WHEN datos_incompletos IS DISTINCT FROM false OR n_faltantes>0 THEN 'Captura incompleta o sin confirmación documental' ELSE 'Clasificación registrada; sin pendientes marcados' END motivo,
 nullif(trim(cedula->>'pbm_cm'),'') IS NOT NULL pbm_registrado,
 nullif(trim(cedula->>'peso_kg'),'') IS NOT NULL peso_registrado,
 nullif(trim(cedula->>'talla_cm'),'') IS NOT NULL talla_registrada
 FROM a
), page AS (SELECT * FROM f WHERE estado=p_estado ORDER BY folio OFFSET p_offset LIMIT 100)
SELECT jsonb_build_object('total',count(*),'rojo',count(*) FILTER(WHERE estado='rojo'),'ambar',count(*) FILTER(WHERE estado='ambar'),'verde',count(*) FILTER(WHERE estado='verde'),'revision',md5(coalesce(string_agg(to_jsonb(f)::text,'|' ORDER BY folio),'')),'offset',p_offset,'total_estado',count(*) FILTER(WHERE estado=p_estado),'filas',coalesce((SELECT jsonb_agg(to_jsonb(page) ORDER BY folio) FROM page),'[]'::jsonb))
INTO r FROM f;
IF p_estado IS NOT NULL THEN
 INSERT INTO nf_private.auditoria(usuario_id,accion,detalle) VALUES(auth.uid(),'consulta_calidad_panorama',jsonb_build_object('estado',p_estado,'distrito',ds,'offset',p_offset,'total',r->'total_estado'));
END IF;
RETURN r;
END $function$;
REVOKE ALL ON FUNCTION public.nf_calidad_panorama(smallint,text,text,text,integer) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.nf_calidad_panorama(smallint,text,text,text,integer) TO authenticated;
COMMENT ON FUNCTION public.nf_calidad_panorama(smallint,text,text,text,integer) IS 'Calidad documental derivada del registro activo. No es triaje clínico; no altera expedientes. Detalle paginado, autorizado y auditado.';
