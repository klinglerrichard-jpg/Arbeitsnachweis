-- Vom Monteur in der App angelegte Serviceaufträge (Bemerkung „Vom Monteur in der App angelegt …“)
-- folgen ihrem Arbeitsnachweis – wie bei den Baustellen-Nachweisen:
--   * Nachweis gelöscht  → der automatisch angelegte Serviceauftrag wird mitgelöscht,
--                          wenn kein anderer Nachweis mehr daran hängt
--   * Nachweis geändert  → Kunde, Adresse, Text und Termin des Auftrags werden nachgezogen
-- Aufträge aus dem ERP oder vom Büro angelegte Aufträge sind nicht betroffen.

create or replace function privat.sa_auto_folgen()
returns trigger
language plpgsql
security definer
set search_path to ''
as $$
declare v_sa uuid;
begin
  if tg_op = 'DELETE' then
    v_sa := old.serviceauftrag_id;
    if v_sa is not null then
      delete from public.serviceauftraege s
       where s.id = v_sa
         and s.bemerkung_intern like 'Vom Monteur in der App angelegt%'
         and not exists (select 1 from public.nachweise n where n.serviceauftrag_id = v_sa)
         and not exists (select 1 from public.serviceauftrag_fotos f where f.auftrag_id = v_sa);
    end if;
    return old;
  end if;
  -- UPDATE: Angaben nachziehen, solange nur dieser Nachweis am Auftrag hängt
  v_sa := new.serviceauftrag_id;
  if v_sa is not null and (new.auftraggeber is distinct from old.auftraggeber or new.baustelle is distinct from old.baustelle
       or new.leistung is distinct from old.leistung or new.datum is distinct from old.datum) then
    update public.serviceauftraege s set
        kunde = coalesce(nullif(trim(new.auftraggeber), ''), s.kunde),
        adresse = coalesce(nullif(trim(new.baustelle), ''), s.adresse),
        auftragstext = coalesce(nullif(trim(new.leistung), ''), s.auftragstext),
        termin = coalesce(new.datum::timestamptz, s.termin)
     where s.id = v_sa
       and s.bemerkung_intern like 'Vom Monteur in der App angelegt%'
       and not exists (select 1 from public.nachweise n where n.serviceauftrag_id = v_sa and n.id <> new.id);
  end if;
  -- Nachweis von einem automatisch angelegten Auftrag weg verknüpft: verwaisten Auftrag entfernen
  if old.serviceauftrag_id is not null and old.serviceauftrag_id is distinct from new.serviceauftrag_id then
    delete from public.serviceauftraege s
     where s.id = old.serviceauftrag_id
       and s.bemerkung_intern like 'Vom Monteur in der App angelegt%'
       and not exists (select 1 from public.nachweise n where n.serviceauftrag_id = old.serviceauftrag_id)
       and not exists (select 1 from public.serviceauftrag_fotos f where f.auftrag_id = old.serviceauftrag_id);
  end if;
  return new;
end $$;

drop trigger if exists sa_auto_folgen on public.nachweise;
create trigger sa_auto_folgen after update or delete on public.nachweise
  for each row execute function privat.sa_auto_folgen();

-- Schon verwaiste, automatisch angelegte Aufträge (Nachweis wurde vorher gelöscht) aufräumen
delete from public.serviceauftraege s
 where s.bemerkung_intern like 'Vom Monteur in der App angelegt%'
   and not exists (select 1 from public.nachweise n where n.serviceauftrag_id = s.id)
   and not exists (select 1 from public.serviceauftrag_fotos f where f.auftrag_id = s.id);
