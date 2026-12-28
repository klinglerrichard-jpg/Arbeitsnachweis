-- Fotos zu Serviceaufträgen: aktive Monteure sehen sie wie den Auftrag selbst
-- (eigene Aufträge immer, alle anderen solange offen / in Bearbeitung).
drop policy if exists "Fotos lesen wie Auftrag" on public.serviceauftrag_fotos;
create policy "Fotos lesen wie Auftrag" on public.serviceauftrag_fotos for select to authenticated
using (exists (select 1 from public.serviceauftraege a
  where a.id = serviceauftrag_fotos.auftrag_id
    and ((select privat.ist_verwaltung())
         or ((select privat.ist_aktiv()) and (a.monteur_id = (select auth.uid()) or a.status in ('offen','in_bearbeitung'))))));

drop policy if exists "Service-Dateien lesen" on storage.objects;
create policy "Service-Dateien lesen" on storage.objects for select to authenticated
using (bucket_id = 'service' and ((select privat.ist_verwaltung())
  or exists (select 1 from public.serviceauftraege a
     where (a.id)::text = (storage.foldername(objects.name))[1]
       and (select privat.ist_aktiv())
       and (a.monteur_id = (select auth.uid()) or a.status in ('offen','in_bearbeitung')))));
