-- Gleiche Statusauswahl bei Baustellen- und Serviceaufträgen, Löschen auch durch die Verwaltung,
-- Statusänderungen und Löschungen für „Aktivitäten“
-- Werte: offen/eingereicht = Offen, in_bearbeitung = In Bearbeitung, fertig_rechnung/freigegeben = Fertig für Rechnung, hinfaellig = Nicht verrechenbar
begin;

-- 1. Status
alter table public.nachweise drop constraint nachweise_status_check;
alter table public.nachweise add constraint nachweise_status_check
  check (status in ('eingereicht', 'in_bearbeitung', 'korrektur', 'freigegeben', 'hinfaellig', 'scan'));

alter table public.baustellen_auftraege drop constraint baustellen_auftraege_status_check;
update public.baustellen_auftraege set status = 'fertig_rechnung' where status = 'abgeschlossen';
alter table public.baustellen_auftraege add constraint baustellen_auftraege_status_check
  check (status in ('offen', 'in_bearbeitung', 'fertig_rechnung', 'hinfaellig'));

create or replace function privat.baustelle_schutz() returns trigger
language plpgsql security definer set search_path to '' as $f$
begin
  new.updated_at := now();
  if new.status = 'abgeschlossen' then new.status := 'fertig_rechnung'; end if;   -- noch offene, ältere Portalseiten
  if tg_op = 'UPDATE' then new.created_at := old.created_at; new.erstellt_von := old.erstellt_von; end if;
  return new;
end $f$;

drop policy "Büro alle, Monteure offene lesen" on public.baustellen_auftraege;
create policy "Büro alle, Monteure offene lesen" on public.baustellen_auftraege for select to authenticated
  using ((select privat.ist_verwaltung()) or (status in ('offen', 'in_bearbeitung') and (select privat.ist_aktiv())));

-- 2. Löschen: Verwaltung und Administrator
drop policy "Admin löscht Nachweise" on public.nachweise;
create policy "Büro löscht Nachweise" on public.nachweise for delete to authenticated using ((select privat.ist_verwaltung()));
drop policy "Admin löscht" on public.serviceauftraege;
create policy "Büro löscht" on public.serviceauftraege for delete to authenticated using ((select privat.ist_verwaltung()));
drop policy "Admin löscht" on public.baustellen_auftraege;
create policy "Büro löscht" on public.baustellen_auftraege for delete to authenticated using ((select privat.ist_verwaltung()));
drop policy "Admin löscht Dateien" on storage.objects;
create policy "Büro löscht Dateien" on storage.objects for delete to authenticated
  using (bucket_id = 'nachweise' and (select privat.ist_verwaltung()));

-- 3. Aktivitäten: Auszug aus dem Protokoll (das Protokoll selbst bleibt dem Administrator vorbehalten)
create index if not exists protokoll_wann_idx on public.protokoll (wann desc);

create or replace function public.beleg_aktivitaeten(p_seit timestamptz)
returns table (id bigint, zeit timestamptz, wer uuid, wer_name text, tabelle text, datensatz uuid, aktion text,
               status_alt text, status_neu text, nummer text, kunde text, datum date, service boolean, vorhanden boolean)
language sql stable security definer set search_path to '' as $f$
  select p.id, p.wann, p.wer, coalesce(nullif(pr.name, ''), pr.email), p.tabelle, p.datensatz, p.aktion,
         p.vorher->>'status', p.nachher->>'status',
         coalesce(d->>'nummer', d->>'auftragsnummer'), coalesce(d->>'kunde', d->>'auftraggeber'), (d->>'datum')::date,
         p.tabelle = 'serviceauftraege' or d->>'serviceauftrag_id' is not null,
         p.aktion <> 'DELETE' and case p.tabelle
           when 'nachweise' then exists (select 1 from public.nachweise x where x.id = p.datensatz)
           when 'serviceauftraege' then exists (select 1 from public.serviceauftraege x where x.id = p.datensatz)
           else exists (select 1 from public.baustellen_auftraege x where x.id = p.datensatz) end
    from public.protokoll p
    left join public.profiles pr on pr.id = p.wer
    cross join lateral (select coalesce(p.nachher, p.vorher) as d) q
   where privat.ist_verwaltung()
     and p.wann >= greatest(p_seit, now() - interval '31 days')
     and p.tabelle in ('nachweise', 'serviceauftraege', 'baustellen_auftraege')
     and p.wer is not null
     and (p.aktion = 'DELETE'
          or (p.aktion = 'UPDATE' and p.vorher->>'status' is distinct from p.nachher->>'status'
              and coalesce(pr.rolle, '') <> 'anwender'
              -- korrigiert zurückgeschickt steht schon als eigene Aktivität in der Liste
              and not (p.vorher->>'status' = 'korrektur' and p.vorher->>'korrigiert_am' is distinct from p.nachher->>'korrigiert_am')))
   order by p.wann desc
   limit 500
$f$;
revoke all on function public.beleg_aktivitaeten(timestamptz) from public, anon;
grant execute on function public.beleg_aktivitaeten(timestamptz) to authenticated;

commit;
