-- MR-010. Las fotos dejan de ser públicas y un fichero con etiqueta restringida tampoco se puede descargar.
update storage.buckets set public = false where id in ('project-images', 'project-files', 'project-documents', 'construction-plans');

create index if not exists idx_file_attachments_storage on public.file_attachments (storage_path);

-- La miniatura sigue la visibilidad de su original. Un objeto sin ficha (foto de un equipo) depende solo del módulo.
create or replace function public.objeto_visible(p_bucket text, p_ruta text) returns boolean
language sql stable security definer set search_path = public, pg_temp as $$
  select not exists (
    select 1 from public.file_attachments f
    where f.storage_path in (p_ruta, regexp_replace(p_ruta, '/thumbs/([^/]+)$', '/\1'))
      and f.bucket = p_bucket and not public.file_is_visible(f.id))
$$;
revoke all on function public.objeto_visible(text, text) from public, anon;
grant execute on function public.objeto_visible(text, text) to authenticated, service_role;

create policy mr_etiqueta_restringida on storage.objects as restrictive for select to authenticated
using (public.objeto_visible(bucket_id, name));
