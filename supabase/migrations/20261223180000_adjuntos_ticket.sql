-- MR-023. Adjuntos originales de un ticket. Ruta: empresa/ticket/fichero. Se añaden y se leen; ni se cambian ni se borran.
insert into storage.buckets(id, name, public, file_size_limit) values ('tickets', 'tickets', false, 26214400);
-- La consulta a tickets aplica sus propias políticas: quien no ve el ticket no ve sus adjuntos.
create policy mr_ticket_lectura on storage.objects for select to authenticated
using (bucket_id = 'tickets' and exists (select 1 from public.tickets t
  where t.workspace_id::text = (storage.foldername(name))[1] and t.id::text = (storage.foldername(name))[2]));
create policy mr_ticket_alta on storage.objects for insert to authenticated
with check (bucket_id = 'tickets' and exists (select 1 from public.tickets t
  where t.workspace_id::text = (storage.foldername(name))[1] and t.id::text = (storage.foldername(name))[2] and public.gestiona_incidencias(t.workspace_id)));
