CREATE OR REPLACE FUNCTION public.nf_panorama_folios(p_indicador text,p_distrito smallint DEFAULT NULL,p_municipio text DEFAULT NULL,p_colonia text DEFAULT NULL,p_offset integer DEFAULT 0)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO '' AS $$
DECLARE p jsonb; ds smallint; r jsonb;
BEGIN
p:=public.nf_mi_perfil(); ds:=p_distrito;
IF ds IS NOT NULL AND ds NOT BETWEEN 1 AND 6 THEN RAISE EXCEPTION 'Distrito inválido'; END IF;
IF p->>'rol' NOT IN ('admin_maestro','admin_estatal') THEN
 IF ds IS NOT NULL AND ds IS DISTINCT FROM (p->>'distrito_id')::smallint THEN RAISE EXCEPTION 'Distrito no autorizado' USING ERRCODE='42501';END IF;
 ds:=(p->>'distrito_id')::smallint; IF ds IS NULL THEN RAISE EXCEPTION 'Distrito no autorizado' USING ERRCODE='42501'; END IF;
END IF;
IF p_indicador IS NULL OR p_indicador NOT IN ('expedientes','dai_detectados','dai_seguimiento','dai_actual','lactante_riesgo','sin_clasificacion','grado_3','grado_2','grado_1','grado_0','grado_-1','grado_-2') OR p_offset IS NULL OR p_offset<0 THEN RAISE EXCEPTION 'Filtro inválido'; END IF;
WITH b AS (
 SELECT v.id,v.folio,v.distrito_id,v.estatus FROM nf_private.pacientes v
 WHERE v.baja_en IS NULL AND (ds IS NULL OR v.distrito_id=ds)
 AND (p_municipio IS NULL OR nf_private.campo_normaliza(coalesce(nullif(trim(v.municipio),''),'Sin municipio'))=nf_private.campo_normaliza(p_municipio))
 AND (p_colonia IS NULL OR nf_private.campo_normaliza(coalesce(nullif(trim(v.localidad),''),'Sin colonia/localidad'))=nf_private.campo_normaliza(p_colonia))
),h AS (
 SELECT b.id,s.id sid,s.cedula,s.fecha_valoracion,row_number() over(partition by b.id order by s.fecha_valoracion desc,s.numero_consulta desc,s.id desc) rn,
 CASE WHEN s.cedula->>'clasificacion_pz'='DAG' OR s.cedula->>'clasificacion_pbm'='DAG' THEN 3 WHEN s.cedula->>'clasificacion_pz'='DAM' OR s.cedula->>'clasificacion_pbm'='DAM' THEN 2 WHEN s.cedula->>'clasificacion_pz'='DAL' OR s.cedula->>'clasificacion_pbm'='DAL' THEN 1 WHEN s.cedula->>'clasificacion_pbm'='Lactante en riesgo' THEN 0 WHEN s.cedula->>'clasificacion_pz'='Sin DAI' OR s.cedula->>'clasificacion_pbm'='Sin DAI' THEN -1 ELSE -2 END grado FROM b JOIN nf_private.seguimientos s ON s.paciente_id=b.id
),a AS (
 SELECT b.*,coalesce((select max(grado) from h where h.id=b.id),-2) max_grado,coalesce(l.grado,-2) actual,l.sid,l.cedula,l.fecha_valoracion FROM b LEFT JOIN h l ON l.id=b.id AND l.rn=1
),f AS (
 SELECT folio,distrito_id,estatus,max_grado,actual,fecha_valoracion,
 CASE WHEN sid IS NULL THEN 'Sin valoración' WHEN actual<>-2 THEN 'Clasificación registrada' WHEN nullif(trim(cedula->>'clasificacion_pz'),'') IS NULL AND nullif(trim(cedula->>'clasificacion_pbm'),'') IS NULL THEN 'Ambas clasificaciones vacías' ELSE 'Clasificación no reconocida' END motivo,
 nullif(trim(cedula->>'pbm_cm'),'') IS NOT NULL pbm_registrado,
 nullif(trim(cedula->>'peso_kg'),'') IS NOT NULL peso_registrado,
 nullif(trim(cedula->>'talla_cm'),'') IS NOT NULL talla_registrada
 FROM a WHERE CASE p_indicador WHEN 'expedientes' THEN true WHEN 'dai_detectados' THEN max_grado>0 WHEN 'dai_seguimiento' THEN max_grado>0 AND estatus='seguimiento' WHEN 'dai_actual' THEN actual>0 WHEN 'lactante_riesgo' THEN actual=0 WHEN 'sin_clasificacion' THEN actual=-2 ELSE p_indicador='grado_'||max_grado::text END
),page AS (SELECT * FROM f ORDER BY folio OFFSET p_offset LIMIT 100)
SELECT jsonb_build_object('total',(SELECT count(*) FROM f),'offset',p_offset,'filas',coalesce((SELECT jsonb_agg(to_jsonb(page) order by folio) FROM page),'[]'::jsonb)) INTO r;
INSERT INTO nf_private.auditoria(usuario_id,accion,detalle) VALUES(auth.uid(),'consulta_desglose_panorama',jsonb_build_object('indicador',p_indicador,'distrito',ds,'offset',p_offset,'total',r->'total'));
RETURN r;
END $$;
REVOKE ALL ON FUNCTION public.nf_panorama_folios(text,smallint,text,text,integer) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.nf_panorama_folios(text,smallint,text,text,integer) TO authenticated;