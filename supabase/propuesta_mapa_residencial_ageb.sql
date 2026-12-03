-- Propuesta de migración: ejecutar únicamente en entorno de pruebas antes de producción.
BEGIN;
CREATE OR REPLACE FUNCTION public.nf_mapa_residencial_folios(p_despues text DEFAULT NULL, p_limite integer DEFAULT 500)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO '' AS $$
DECLARE u uuid := auth.uid(); salida jsonb;
BEGIN
 IF u IS NULL OR NOT EXISTS (SELECT 1 FROM nf_private.perfiles p WHERE p.user_id=u AND p.activo AND p.rol IN ('admin_estatal','admin_maestro')) THEN
  RAISE EXCEPTION 'Acceso territorial denegado' USING ERRCODE='42501';
 END IF;
 IF p_despues IS NOT NULL AND p_despues !~ '^NF-DS[1-6]-[0-9]{8}$' THEN RAISE EXCEPTION 'Cursor inválido' USING ERRCODE='22023'; END IF;
 SELECT COALESCE(jsonb_agg(to_jsonb(q) ORDER BY q.folio),'[]'::jsonb) INTO salida FROM (
  SELECT v.folio,v.distrito_id,v.municipio,a.cvegeo AS ageb,a.periodo AS ageb_periodo
  FROM nf_private.pacientes v LEFT JOIN nf_private.paciente_ageb a ON a.paciente_id=v.id
  WHERE p_despues IS NULL OR v.folio>p_despues
  ORDER BY v.folio LIMIT least(greatest(coalesce(p_limite,500),1),500)
 ) q;
 INSERT INTO nf_private.auditoria(usuario_id,accion,detalle)
 VALUES (u,'consulta_mapa_residencial',jsonb_build_object('cantidad',jsonb_array_length(salida)));
 RETURN salida;
END $$;
REVOKE ALL ON FUNCTION public.nf_mapa_residencial_folios(text,integer) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.nf_mapa_residencial_folios(text,integer) TO authenticated;
COMMIT;
