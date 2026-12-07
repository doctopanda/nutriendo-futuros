create or replace function public.nf_editar_paciente(p_folio text,p_cambios jsonb,p_motivo text)
returns jsonb language plpgsql security definer set search_path='' as $$
declare v nf_private.pacientes%rowtype;
begin
 if not exists(select 1 from nf_private.perfiles where user_id=auth.uid() and activo and rol in ('admin_maestro','admin_estatal')) then raise exception 'Acceso denegado' using errcode='42501'; end if;
 v:=nf_private.nf_editor_paciente(p_folio,true);
 return public.nf_guardar_editor(p_folio,null,p_cambios,p_motivo,md5(nf_private.nf_editor_identidad(v)::text));
end $$;
revoke all on function public.nf_editar_paciente(text,jsonb,text) from public,anon;
grant execute on function public.nf_editar_paciente(text,jsonb,text) to authenticated;
notify pgrst,'reload schema';