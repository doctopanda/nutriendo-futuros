-- Prueba sintética con rollback de todas las altas/bajas/seguimientos. Ejecutar solo con autorización administrativa; sin datos reales.
DO $test$
DECLARE r record; doc jsonb; pre jsonb; outj jsonb; f text; n integer; corte date:=(now() at time zone 'America/Hermosillo')::date; before_count bigint; after_count bigint;
BEGIN
 SELECT count(*) INTO before_count FROM nf_private.pacientes;
 FOR r IN SELECT DISTINCT ON (rol) user_id,rol,distrito_id FROM nf_private.perfiles WHERE activo AND rol IN ('admin_maestro','admin_estatal','supervisor_distrital','promotor_salud') ORDER BY rol,user_id LOOP
  BEGIN
   PERFORM set_config('request.jwt.claim.sub',r.user_id::text,true);
   PERFORM set_config('request.jwt.claims',jsonb_build_object('sub',r.user_id,'role','authenticated')::text,true);
   doc:=jsonb_build_object('identidad',jsonb_build_object('nombre','PRUEBA SINTETICA INTEGRITY '||r.rol,'sexo','F','fecha_nacimiento',corte-500,'primera_evaluacion',corte,'autorizacion','si','distrito_id',coalesce(r.distrito_id,1)),'consultas',jsonb_build_array(jsonb_build_object('fecha_valoracion',corte,'pz_plt',-3.25,'pz_lte',-2.01,'pz_pe',0)));
   pre:=public.nf_prevalidar_cedula(doc);
   IF pre->>'guardable' IS DISTINCT FROM 'true' THEN RAISE EXCEPTION 'Prevalidación rol %: %',r.rol,pre->'bloqueantes'; END IF;
   outj:=public.nf_registrar_cedula(doc);
   IF outj->>'estado' IS DISTINCT FROM 'nuevo' THEN RAISE EXCEPTION 'Alta falló %',r.rol; END IF;
   f:=outj->>'folio';
   IF NOT EXISTS(SELECT 1 FROM nf_private.pacientes WHERE folio=f AND datos_incompletos) THEN RAISE EXCEPTION 'Faltantes no se conservaron'; END IF;
   IF NOT EXISTS(SELECT 1 FROM nf_private.seguimientos s JOIN nf_private.pacientes p ON p.id=s.paciente_id WHERE p.folio=f AND s.cedula->>'pz_plt'='-3.25') THEN RAISE EXCEPTION 'Z negativo no conservado'; END IF;
   outj:=public.nf_agregar_seguimiento(f,jsonb_build_object('fecha_valoracion',corte,'pz_plt',-2.75));
   IF outj->>'estado' IS DISTINCT FROM 'ok' THEN RAISE EXCEPTION 'Seguimiento falló %',r.rol; END IF;
   IF NOT EXISTS(SELECT 1 FROM nf_private.auditoria WHERE folio=f AND accion='integridad_insert') THEN RAISE EXCEPTION 'Sin bitácora de integridad'; END IF;
   BEGIN DELETE FROM nf_private.pacientes WHERE folio=f; RAISE EXCEPTION 'Borrado físico permitido'; EXCEPTION WHEN insufficient_privilege THEN NULL; END;
   IF r.rol IN ('admin_maestro','admin_estatal') THEN
    outj:=public.nf_baja_expediente(f,'Registro de prueba',f);
    IF NOT EXISTS(SELECT 1 FROM nf_private.pacientes WHERE folio=f AND baja_en IS NOT NULL) THEN RAISE EXCEPTION 'Baja no reversible'; END IF;
    IF r.rol='admin_maestro' THEN outj:=public.nf_restaurar_expediente(f,f,'Prueba sintética de restauración'); IF NOT EXISTS(SELECT 1 FROM nf_private.pacientes WHERE folio=f AND baja_en IS NULL) THEN RAISE EXCEPTION 'Restauración falló'; END IF;
    ELSE BEGIN PERFORM public.nf_restaurar_expediente(f,f,'Prueba sintética denegada'); RAISE EXCEPTION 'Estatal restauró indebidamente'; EXCEPTION WHEN insufficient_privilege THEN NULL; END;
    END IF;
   END IF;
   RAISE SQLSTATE 'ZX001' USING MESSAGE='Revertir prueba sintética';
  EXCEPTION WHEN SQLSTATE 'ZX001' THEN NULL; END;
 END LOOP;
 SELECT count(*) INTO after_count FROM nf_private.pacientes;
 IF before_count<>after_count THEN RAISE EXCEPTION 'Prueba dejó registros'; END IF;
 IF cardinality(nf_private.nf_integrity_valoracion(jsonb_build_object('peso_kg',-1),corte,corte,corte-500))<>1 THEN RAISE EXCEPTION 'Peso negativo admitido'; END IF;
 IF cardinality(nf_private.nf_integrity_valoracion('{}',corte,corte,corte-500))<>0 THEN RAISE EXCEPTION 'Faltantes bloqueados'; END IF;
END $test$;