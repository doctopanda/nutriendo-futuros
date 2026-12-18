begin;
do $test$ declare u uuid; q jsonb;p jsonb; f jsonb; dst smallint; begin
select user_id into u from nf_private.perfiles where activo and rol='admin_maestro' limit 1;
perform set_config('request.jwt.claim.sub',u::text,true);
q:=public.nf_calidad_panorama(); p:=public.nf_panorama_integral(NULL::smallint,NULL::text,NULL::text);
if (q->>'total')::int<>(p->>'expedientes')::int or (q->>'rojo')::int<>(p->>'sin_clasificacion')::int or (q->>'total')::int<>(q->>'rojo')::int+(q->>'ambar')::int+(q->>'verde')::int then raise exception 'No concuerda';end if;
f:=public.nf_calidad_panorama(NULL,NULL,NULL,'rojo',0);
if (f->>'total_estado')::int<>(q->>'rojo')::int or jsonb_array_length(f->'filas')<>least(100,(q->>'rojo')::int) then raise exception 'Desglose no concuerda';end if;
perform set_config('nf.test_result',jsonb_build_object('total',q->'total','rojo',q->'rojo','ambar',q->'ambar','verde',q->'verde','concordancia',true)::text,true);
for u,dst in select user_id,distrito_id from nf_private.perfiles where activo and rol in ('promotor_salud','supervisor_distrital') loop
 perform set_config('request.jwt.claim.sub',u::text,true);
 q:=public.nf_calidad_panorama(); f:=public.nf_calidad_panorama(null,null,null,'rojo',0);
 if exists(select 1 from jsonb_array_elements(f->'filas') x where (x->>'distrito_id')::int<>dst) then raise exception 'Fuga territorial';end if;
 begin perform public.nf_calidad_panorama((case when dst=1 then 2 else 1 end)::smallint); raise exception 'No rechazó distrito'; exception when insufficient_privilege then null; end;
end loop;
if has_function_privilege('anon','public.nf_calidad_panorama(smallint,text,text,text,integer)','execute') or not has_function_privilege('authenticated','public.nf_calidad_panorama(smallint,text,text,text,integer)','execute') then raise exception 'Grants incorrectos'; end if;
end $test$;
select current_setting('nf.test_result')::jsonb resultado, true as distritos_y_grants;
rollback;