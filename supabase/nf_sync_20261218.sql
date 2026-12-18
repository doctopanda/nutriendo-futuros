-- NF-SYNC: shared definitions and metadata-only event stream. No clinical rows replicated.
CREATE OR REPLACE FUNCTION nf_private.nf_sync_cortes(p_corte date) RETURNS SETOF nf_private.operativo_cortes LANGUAGE sql STABLE SET search_path TO '' AS $$
select distinct on (c.municipio) c.* from nf_private.operativo_cortes c
where c.fecha_corte between date_trunc('year',p_corte)::date and p_corte order by c.municipio,c.fecha_corte desc,c.id desc
$$;
REVOKE ALL ON FUNCTION nf_private.nf_sync_cortes(date) FROM PUBLIC,anon,authenticated;
CREATE OR REPLACE FUNCTION nf_private.nf_sync_integral_data(ds smallint,p_municipio text,p_colonia text) RETURNS jsonb LANGUAGE plpgsql STABLE SET search_path TO '' AS $function$ declare r jsonb; begin
with base as (
select v.id,v.folio,v.distrito_id,coalesce(nullif(trim(v.municipio),''),'Sin municipio') municipio,coalesce(nullif(trim(v.localidad),''),'Sin colonia/localidad') colonia,v.estatus,v.determinantes_salud,v.fecha_nacimiento
from nf_private.pacientes v where v.baja_en is null and (ds is null or v.distrito_id=ds)),
b as (select * from base where (p_municipio is null or nf_private.campo_normaliza(municipio)=nf_private.campo_normaliza(p_municipio)) and (p_colonia is null or nf_private.campo_normaliza(colonia)=nf_private.campo_normaliza(p_colonia))),
hist as (select b.id,s.cedula,s.fecha_valoracion,s.numero_consulta, row_number() over(partition by b.id order by s.fecha_valoracion desc,s.numero_consulta desc,s.id desc) rn,
case when s.cedula->>'clasificacion_pz'='DAG' or s.cedula->>'clasificacion_pbm'='DAG' then 3 when s.cedula->>'clasificacion_pz'='DAM' or s.cedula->>'clasificacion_pbm'='DAM' then 2 when s.cedula->>'clasificacion_pz'='DAL' or s.cedula->>'clasificacion_pbm'='DAL' then 1 when s.cedula->>'clasificacion_pbm'='Lactante en riesgo' then 0 when s.cedula->>'clasificacion_pz'='Sin DAI' or s.cedula->>'clasificacion_pbm'='Sin DAI' then -1 else -2 end grado
from b join nf_private.seguimientos s on s.paciente_id=b.id),
h as(select id,max(grado) max_grado from hist group by id),
a as(select b.*,coalesce(h.max_grado,-2) max_grado,coalesce(l.grado,-2) actual,l.cedula,l.fecha_valoracion from b left join h using(id) left join hist l on l.id=b.id and l.rn=1),
keys as (select * from (values ('agua_potable',false),('drenaje',false),('electricidad',false),('calle_pavimentada',false),('hacinamiento',true),('falta_saneamiento',true),('combustible_contaminante',true),('inestabilidad_vivienda',true),('exposicion_humo_tabaco',true),('inseguridad_alimentaria',true),('falta_refrigeracion',true),('barrera_acceso_salud',true),('barrera_transporte',true),('consumo_sustancias_hogar',true)) k(variable,riesgo)),
det as(select k.variable,k.riesgo,a.id,a.max_grado,a.distrito_id,a.municipio,a.colonia,a.determinantes_salud->k.variable valor from keys k cross join a),
g as(select k.variable, count(d.id) total,count(d.id) filter(where d.valor=to_jsonb(k.riesgo)) afectados,count(d.id) filter(where jsonb_typeof(d.valor)='boolean') evaluados,count(d.id) filter(where d.max_grado>0 and d.valor=to_jsonb(k.riesgo)) dai_afectados,count(d.id) filter(where d.max_grado>0 and jsonb_typeof(d.valor)='boolean') dai_evaluados from keys k left join det d using(variable) group by k.variable),
terr as(select distrito_id,municipio,colonia,count(*) expedientes,count(*) filter(where max_grado>0) dai,count(*) filter(where actual>0) dai_actual from a group by 1,2,3),
f as(select d.estado,d.municipio,d.colonia,jsonb_array_length(d.menores) menores from nf_private.campo_dif d join nf_private.operativo_municipios m using(municipio) where (ds is null or m.distrito_id=ds) and (p_municipio is null or nf_private.campo_normaliza(d.municipio)=nf_private.campo_normaliza(p_municipio)) and (p_colonia is null or nf_private.campo_normaliza(d.colonia)=nf_private.campo_normaliza(p_colonia)) and d.estado not in ('descartada','pendiente_conciliar')),
soc as(select i.nombre,s.estado,count(*) referencias,count(distinct s.paciente_id) menores from nf_private.social_referencias s join a on a.id=s.paciente_id join nf_private.social_instituciones i on i.id=s.institucion_id where s.estado<>'descartada' group by 1,2)
select jsonb_build_object('expedientes',(select count(*) from a),'dai_detectados',(select count(*) from a where max_grado>0),'dai_seguimiento',(select count(*) from a where max_grado>0 and estatus='seguimiento'),'dai_actual',(select count(*) from a where actual>0),'lactante_riesgo',(select count(*) from a where actual=0),'sin_clasificacion',(select count(*) from a where actual=-2),'valoraciones',(select count(*) from hist),'familias_dif',(select count(*) from f),'menores_dif',(select coalesce(sum(menores),0) from f),'apoyo_dif',(select count(*) from f where estado='apoyo_confirmado'),'municipios',coalesce((select jsonb_agg(distinct municipio) from base),'[]'::jsonb),'colonias',coalesce((select jsonb_agg(distinct colonia) from base where p_municipio is null or nf_private.campo_normaliza(municipio)=nf_private.campo_normaliza(p_municipio)),'[]'::jsonb),
'grados',coalesce((select jsonb_agg(to_jsonb(x)) from (select max_grado grado,count(*) total from a group by 1)x),'[]'::jsonb),
'determinantes',coalesce((select jsonb_agg(to_jsonb(g) order by afectados desc,variable) from g),'[]'::jsonb),
'territorios',coalesce((select jsonb_agg(to_jsonb(terr) order by distrito_id,municipio,colonia) from terr),'[]'::jsonb),
'alimentacion',coalesce((select jsonb_agg(to_jsonb(x)) from (select coalesce(nullif(cedula->>'lactancia_clasificacion',''),'Sin clasificar') lactancia,coalesce(nullif(cedula->>'restriccion_dietetica',''),'Sin dato') restriccion,coalesce(nullif(cedula->>'restriccion_tipo',''),'Sin dato') tipo,coalesce(nullif(cedula->>'formula_indicada',''),'Sin dato') formula,coalesce(nullif(cedula->>'formula_acceso',''),'Sin dato') acceso,count(*) total,count(*) filter(where max_grado>0) dai from a where fecha_valoracion is not null and fecha_valoracion<fecha_nacimiento+interval '24 months' and fecha_valoracion>=fecha_nacimiento group by 1,2,3,4,5)x),'[]'::jsonb),
'social',coalesce((select jsonb_agg(to_jsonb(soc)) from soc),'[]'::jsonb)) into r;return r;end $function$
;
REVOKE ALL ON FUNCTION nf_private.nf_sync_integral_data(smallint,text,text) FROM PUBLIC,anon,authenticated;
CREATE OR REPLACE FUNCTION public.nf_panorama_integral(p_distrito smallint DEFAULT NULL::smallint, p_municipio text DEFAULT NULL::text, p_colonia text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare p jsonb; ds smallint; adm boolean; r jsonb;begin p:=public.nf_mi_perfil();adm:=p->>'rol' in ('admin_maestro','admin_estatal');ds:=p_distrito;
if not adm then if ds is not null and ds is distinct from (p->>'distrito_id')::smallint then raise exception 'Distrito no autorizado';end if;ds:=(p->>'distrito_id')::smallint;if ds is null then raise exception 'Distrito no autorizado';end if;end if;
return nf_private.nf_sync_integral_data(ds,p_municipio,p_colonia);end $function$
;
CREATE OR REPLACE FUNCTION public.nf_operativo_panorama(p_corte date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare p jsonb;
begin
 p:=public.nf_mi_perfil();
 if p_corte is null or p_corte>(now() at time zone 'America/Hermosillo')::date then raise exception 'Fecha requerida'; end if;
 return coalesce((select jsonb_agg(to_jsonb(c)||jsonb_build_object('distrito_id',m.distrito_id) - 'registrado_por' order by m.distrito_id,m.municipio) from nf_private.operativo_municipios m join nf_private.nf_sync_cortes(p_corte) c on c.municipio=m.municipio where p->>'rol' in ('admin_maestro','admin_estatal') or m.distrito_id=(p->>'distrito_id')::integer),'[]'::jsonb);
end $function$
;
CREATE OR REPLACE FUNCTION public.nf_portal_ejecutivo(p_corte date, p_distrito smallint DEFAULT NULL::smallint, p_municipio text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare p jsonb; r jsonb;begin p:=nf_private.portal_rol();if p->>'rol' not in ('admin_maestro','admin_estatal','admin_ejecutivo') then raise exception 'Acceso ejecutivo denegado' using errcode='42501';end if;
if p_corte is null or p_corte>(now() at time zone 'America/Hermosillo')::date then raise exception 'Fecha inválida';end if;
with m as (select * from nf_private.operativo_municipios where (p_distrito is null or distrito_id=p_distrito) and (p_municipio is null or municipio=p_municipio)), c as (select m.distrito_id,m.municipio,x.fecha_corte,x.programadas,x.intervenidas,x.visitadas,x.abiertas,x.sensibilizados,x.ninos_tamizados,x.ninas_tamizadas,x.ninos_dai,x.ninas_dai,x.dif_referidas,x.dif_apoyo from m left join nf_private.nf_sync_cortes(p_corte) x on x.municipio=m.municipio)
select jsonb_build_object('corte',p_corte,'historico',coalesce((select jsonb_agg(to_jsonb(c) order by distrito_id,municipio) from c),'[]'),'fuentes_actualizadas',coalesce((select jsonb_agg(jsonb_build_object('municipio',f.municipio,'distrito_id',m.distrito_id,'inicio',f.inicio,'fin',f.fin,'fuente',f.fuente,'datos',f.datos,'nota',f.nota)) from nf_private.ejecutivo_fuentes f join m using(municipio) where f.fin between date_trunc('year',p_corte)::date and p_corte),'[]')) into r;
insert into nf_private.bitacora_actividad(usuario_id,rol,distrito_id,accion,modulo,detalle) values(auth.uid(),p->>'rol',p_distrito,'CONSULTA_EJECUTIVA','portal_ejecutivo',jsonb_build_object('municipio',p_municipio,'corte',p_corte));return r;end $function$
;
CREATE OR REPLACE FUNCTION public.nf_ejecutivo_complementos(p_corte date, p_distrito smallint DEFAULT NULL::smallint, p_municipio text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare p jsonb;r jsonb;ini date;begin p:=nf_private.ejecutivo_autorizar();if p_corte is null or p_corte>(now() at time zone 'America/Hermosillo')::date then raise exception 'Corte inválido';end if;ini:=date_trunc('year',p_corte)::date;
with m as(select * from nf_private.operativo_municipios where (p_distrito is null or distrito_id=p_distrito) and (p_municipio is null or municipio=p_municipio)),
c as(select m.municipio,m.distrito_id,x.fecha_corte,x.ninos_referidos,x.ninas_referidas from m left join nf_private.nf_sync_cortes(p_corte) x on x.municipio=m.municipio),
b as(select a.id,a.determinantes_salud from nf_private.pacientes a where a.baja_en is null and (p_distrito is null or a.distrito_id=p_distrito) and (p_municipio is null or exists(select 1 from m where m.distrito_id=a.distrito_id and nf_private.campo_normaliza(m.municipio)=nf_private.campo_normaliza(a.municipio))) and (a.primera_evaluacion between ini and p_corte or exists(select 1 from nf_private.seguimientos s where s.paciente_id=a.id and s.fecha_valoracion between ini and p_corte))),
keys as(select unnest(array['agua_potable','drenaje','electricidad','calle_pavimentada','hacinamiento','falta_saneamiento','combustible_contaminante','inestabilidad_vivienda','exposicion_humo_tabaco','inseguridad_alimentaria','falta_refrigeracion','barrera_acceso_salud','barrera_transporte','consumo_sustancias_hogar']) variable),
g as(select k.variable,count(b.id) total,count(b.id) filter(where b.determinantes_salud->k.variable='true'::jsonb) presente,count(b.id) filter(where b.determinantes_salud->k.variable='false'::jsonb) ausente,count(b.id) filter(where coalesce(jsonb_typeof(b.determinantes_salud->k.variable),'')<>'boolean') sin_dato from keys k left join b on true group by k.variable)
select jsonb_build_object('referidos_historicos',coalesce((select jsonb_agg(to_jsonb(c) order by distrito_id,municipio) from c),'[]'),'determinantes_nominales',coalesce((select jsonb_agg(jsonb_build_object('variable',variable,'total',total,'presente',case when presente>=5 and total-presente>=5 then presente when presente=0 and total>=5 then 0 end,'ausente',case when ausente>=5 and total-ausente>=5 then ausente when ausente=0 and total>=5 then 0 end,'sin_dato',case when sin_dato>=5 and total-sin_dato>=5 then sin_dato when sin_dato=0 and total>=5 then 0 end,'protegido',true) order by variable) from g),'[]')) into r;return r;end $function$
;

CREATE TABLE IF NOT EXISTS public.nf_sync_signal (
 id integer PRIMARY KEY CHECK(id=1), revision bigint NOT NULL DEFAULT 0, changed_at timestamptz NOT NULL DEFAULT clock_timestamp()
);
ALTER TABLE public.nf_sync_signal ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.nf_sync_signal FROM PUBLIC,anon,authenticated;
GRANT SELECT ON public.nf_sync_signal TO authenticated;
INSERT INTO public.nf_sync_signal(id) VALUES(1) ON CONFLICT DO NOTHING;
CREATE OR REPLACE FUNCTION nf_private.nf_sync_statewide() RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO '' AS $$
select auth.uid() is not null and (exists(select 1 from nf_private.perfiles where user_id=auth.uid() and activo and rol in ('admin_maestro','admin_estatal')) or exists(select 1 from nf_private.portal_perfiles where user_id=auth.uid() and activo and rol in ('admin_maestro','admin_estatal','admin_ejecutivo')))
$$;
REVOKE ALL ON FUNCTION nf_private.nf_sync_statewide() FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION nf_private.nf_sync_statewide() TO authenticated;
DROP POLICY IF EXISTS nf_sync_statewide_read ON public.nf_sync_signal;
CREATE POLICY nf_sync_statewide_read ON public.nf_sync_signal FOR SELECT TO authenticated USING ((select nf_private.nf_sync_statewide()));
CREATE OR REPLACE FUNCTION nf_private.nf_sync_bump() RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path TO '' AS $$
begin update public.nf_sync_signal set revision=revision+1,changed_at=clock_timestamp() where id=1; return null;end
$$;
REVOKE ALL ON FUNCTION nf_private.nf_sync_bump() FROM PUBLIC,anon,authenticated;
DO $do$ DECLARE n text; BEGIN
FOREACH n IN ARRAY ARRAY['pacientes','seguimientos','referencias','operativo_cortes','operativo_municipios','campo_dif','campo_visitas','campo_viviendas','campo_sesiones','campo_asistencias','dif_actividades','dif_autorizaciones','paciente_capacitaciones','social_referencias','social_instituciones','ejecutivo_fuentes','ejecutivo_dif_solicitudes','campo_temas','perfiles','portal_perfiles'] LOOP
EXECUTE format('DROP TRIGGER IF EXISTS nf_sync_bump ON nf_private.%I',n);
EXECUTE format('CREATE TRIGGER nf_sync_bump AFTER INSERT OR UPDATE OR DELETE ON nf_private.%I FOR EACH STATEMENT EXECUTE FUNCTION nf_private.nf_sync_bump()',n);
END LOOP;
IF EXISTS(SELECT 1 FROM pg_publication WHERE pubname='supabase_realtime') AND NOT EXISTS(SELECT 1 FROM pg_publication_tables WHERE pubname='supabase_realtime' AND schemaname='public' AND tablename='nf_sync_signal') THEN
ALTER PUBLICATION supabase_realtime ADD TABLE public.nf_sync_signal;
END IF; END $do$;
CREATE OR REPLACE FUNCTION public.nf_sync_ejecutivo(p_corte date,p_distrito smallint DEFAULT NULL,p_municipio text DEFAULT NULL) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO '' AS $$
DECLARE a jsonb; h jsonb; c jsonb; d jsonb; x jsonb; q jsonb; n jsonb; rev bigint; rev2 bigint;
BEGIN
a:=nf_private.ejecutivo_autorizar();
IF p_corte IS NULL OR p_corte>(now() at time zone 'America/Hermosillo')::date OR (p_distrito IS NOT NULL AND p_distrito NOT BETWEEN 1 AND 6) THEN RAISE EXCEPTION 'Filtro inválido'; END IF;
SELECT revision INTO rev FROM public.nf_sync_signal WHERE id=1;
h:=public.nf_portal_ejecutivo(p_corte,p_distrito,p_municipio);
c:=public.nf_portal_ejecutivo_campo(p_corte,p_distrito,p_municipio);
d:=public.nf_ejecutivo_tablas(p_corte,p_distrito,p_municipio);
x:=public.nf_ejecutivo_complementos(p_corte,p_distrito,p_municipio);
q:=public.nf_ejecutivo_dif_solicitudes(p_corte,p_distrito,p_municipio);
IF p_corte=(now() at time zone 'America/Hermosillo')::date THEN
 n:=nf_private.nf_sync_integral_data(p_distrito,p_municipio,null);
 -- Only overall counts, no colonies, determinants or patient records.
 n:=jsonb_build_object('expedientes',n->'expedientes','dai_detectados',n->'dai_detectados','dai_seguimiento',n->'dai_seguimiento','dai_actual',n->'dai_actual','lactante_riesgo',n->'lactante_riesgo','sin_clasificacion',n->'sin_clasificacion','familias_dif',n->'familias_dif','menores_dif',n->'menores_dif');
END IF;
SELECT revision INTO rev2 FROM public.nf_sync_signal WHERE id=1;
IF rev IS DISTINCT FROM rev2 THEN RAISE EXCEPTION 'Cambios durante la consulta; vuelve a consultar' USING ERRCODE='40001'; END IF;
RETURN jsonb_build_object('revision',rev2,'consultado_en',clock_timestamp(),'historico',h,'campo',c,'detalle',d,'complementos',x,'solicitudes',q,'panorama_actual',n);
END $$;
REVOKE ALL ON FUNCTION public.nf_sync_ejecutivo(date,smallint,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.nf_sync_ejecutivo(date,smallint,text) TO authenticated;
