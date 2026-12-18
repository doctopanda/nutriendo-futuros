-- Applied migration recorded in Supabase as 20261218191459.
-- Reversal (maintenance only): DROP TRIGGER nf_guardia_baja_actor ON nf_private.pacientes; DROP FUNCTION nf_private.nf_guardia_baja_actor();
SET LOCAL lock_timeout = '3s';
-- NF-RECOVERY: guard only transitions of the reversible deletion fields.
-- No clinical calculation, RLS changes, capture-field modifications or historical rewrites.
CREATE FUNCTION nf_private.nf_guardia_baja_actor()
RETURNS trigger
LANGUAGE plpgsql
SET search_path TO ''
AS $function$
DECLARE
  u uuid := auth.uid();
  r text;
BEGIN
  IF TG_OP = 'INSERT' THEN
    IF NEW.baja_en IS NOT NULL OR NEW.baja_por IS NOT NULL OR NEW.baja_motivo IS NOT NULL THEN
      RAISE EXCEPTION 'Un nuevo expediente no puede ingresar directamente a papelera' USING ERRCODE='42501';
    END IF;
    RETURN NEW;
  END IF;
  IF ROW(NEW.baja_en,NEW.baja_por,NEW.baja_motivo) IS NOT DISTINCT FROM ROW(OLD.baja_en,OLD.baja_por,OLD.baja_motivo) THEN
    RETURN NEW;
  END IF;
  IF u IS NULL THEN RAISE EXCEPTION 'La baja o restauración requiere un usuario autenticado' USING ERRCODE='42501'; END IF;
  SELECT rol INTO r FROM nf_private.perfiles WHERE user_id=u AND activo;
  IF OLD.baja_en IS NULL AND NEW.baja_en IS NOT NULL THEN
    IF r IS NULL OR r NOT IN ('admin_maestro','admin_estatal') OR NEW.baja_por IS DISTINCT FROM u
       OR NEW.baja_motivo IS NULL OR NEW.baja_motivo NOT IN ('Duplicidad','Captura errónea','Registro de prueba','Registro improcedente') THEN
      RAISE EXCEPTION 'Baja no autorizada o sin responsable y motivo válidos' USING ERRCODE='42501';
    END IF;
  ELSIF OLD.baja_en IS NOT NULL AND NEW.baja_en IS NULL THEN
    IF r IS DISTINCT FROM 'admin_maestro' OR NEW.baja_por IS NOT NULL OR NEW.baja_motivo IS NOT NULL THEN
      RAISE EXCEPTION 'Restauración exclusiva del administrador maestro' USING ERRCODE='42501';
    END IF;
  ELSE
    RAISE EXCEPTION 'No se permite alterar los metadatos de una baja existente' USING ERRCODE='42501';
  END IF;
  RETURN NEW;
END
$function$;
REVOKE ALL ON FUNCTION nf_private.nf_guardia_baja_actor() FROM PUBLIC, anon, authenticated;
CREATE TRIGGER nf_guardia_baja_actor
BEFORE INSERT OR UPDATE OF baja_en,baja_por,baja_motivo ON nf_private.pacientes
FOR EACH ROW EXECUTE FUNCTION nf_private.nf_guardia_baja_actor();
