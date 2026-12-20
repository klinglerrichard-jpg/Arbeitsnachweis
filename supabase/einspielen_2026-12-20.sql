-- Einmal im Supabase SQL Editor ausführen (Stand 20.12.2026): Namensliste + Ändern bis 9:00 Uhr am Folgetag

-- Namensliste der aktiven Mitarbeiter für die App (Auswahl „Weitere Mitarbeiter“ bei den Arbeitszeiten).
-- Gibt nur die Namen zurück, keine E-Mail oder Rolle; nur für angemeldete, aktive Benutzer.
create or replace function public.mitarbeiter_namen()
returns table(name text)
language sql
stable
security definer
set search_path = ''
as $$
  select p.name from public.profiles p
  where p.aktiv and coalesce(p.name, '') <> '' and privat.ist_aktiv()
  order by p.name
$$;
revoke all on function public.mitarbeiter_namen() from public, anon;
grant execute on function public.mitarbeiter_namen() to authenticated;

-- Monteure dürfen eigene eingereichte Nachweise bis 9:00 Uhr am Tag nach dem Einreichen selbst ändern
-- (solange das Büro sie nicht freigegeben oder selbst bearbeitet hat). Korrekturen wie bisher.

-- 1) Hilfsfunktionen
create or replace function privat.bearbeitbar_bis(p_eingereicht timestamptz)
returns timestamptz language sql immutable set search_path = '' as $$
  select (((p_eingereicht at time zone 'Europe/Vienna')::date + 1) + time '09:00') at time zone 'Europe/Vienna'
$$;

create or replace function privat.nachweis_offen(p_status text, p_eingereicht timestamptz, p_bearbeitet timestamptz)
returns boolean language sql stable set search_path = '' as $$
  select p_status = 'korrektur'
      or (p_status = 'eingereicht' and p_bearbeitet is null and now() < privat.bearbeitbar_bis(p_eingereicht))
$$;
grant execute on function privat.bearbeitbar_bis(timestamptz) to authenticated;
grant execute on function privat.nachweis_offen(text, timestamptz, timestamptz) to authenticated;

-- 2) Neue Spalte: wann der Monteur zuletzt selbst nachgetragen hat
alter table public.nachweise add column if not exists nachgetragen_am timestamptz;

-- 3) Fassungen: neuer Anlass „nachtrag“
alter table public.nachweis_fassungen drop constraint if exists nachweis_fassungen_anlass_check;
alter table public.nachweis_fassungen add constraint nachweis_fassungen_anlass_check check (anlass = any (array['korrektur','buero','nachtrag']));

-- 4) Schutz-Trigger: Änderung durch Ersteller bei Korrektur oder im Zeitfenster
create or replace function privat.nachweis_schutz()
returns trigger language plpgsql security definer set search_path = '' as $function$
begin
  new.updated_at := now();
  if not privat.ist_verwaltung() then
    if tg_op = 'INSERT' then
      new.status := 'eingereicht';
      new.freigegeben_von := null; new.freigegeben_am := null; new.bemerkung_verwaltung := null;
      new.erstellt_von := auth.uid();
      new.nachgetragen_am := null;
    else
      if not privat.nachweis_offen(old.status, old.created_at, old.bearbeitet_am) then
        raise exception 'Nachweis ist bereits eingereicht und kann nur von der Verwaltung geändert werden (Änderung durch Monteur nur bis 9:00 Uhr am Folgetag)';
      end if;
      new.status := 'eingereicht';
      new.erstellt_von := old.erstellt_von;
      new.created_at := old.created_at;
      new.freigegeben_von := null; new.freigegeben_am := null;
      new.bemerkung_verwaltung := old.bemerkung_verwaltung;
      new.bearbeitet_am := old.bearbeitet_am; new.bearbeitet_von := old.bearbeitet_von;
    end if;
  elsif new.status = 'freigegeben' and (tg_op = 'INSERT' or old.status is distinct from 'freigegeben') then
    new.freigegeben_von := auth.uid(); new.freigegeben_am := now();
  end if;
  return new;
end $function$;

-- 5) Richtlinien: „status = korrektur“ durch das Zeitfenster ergänzen
drop policy if exists "Korrektur durch Ersteller, sonst Verwaltung" on public.nachweise;
create policy "Korrektur durch Ersteller, sonst Verwaltung" on public.nachweise for update
  using ((select privat.ist_verwaltung()) or (erstellt_von = (select auth.uid()) and privat.nachweis_offen(status, created_at, bearbeitet_am) and (select privat.ist_aktiv())))
  with check ((select privat.ist_verwaltung()) or erstellt_von = (select auth.uid()));

do $$
declare t text;
begin
  foreach t in array array['zeiten','regiestunden','werkstattstunden','fotos'] loop
    execute format('drop policy if exists "löschen Verwaltung oder Korrektur" on public.%I', t);
    execute format($p$create policy "löschen Verwaltung oder Korrektur" on public.%I for delete using (exists (select 1 from public.nachweise n where n.id = %I.nachweis_id and ((n.erstellt_von = (select auth.uid()) and privat.nachweis_offen(n.status, n.created_at, n.bearbeitet_am)) or (select privat.ist_verwaltung()))))$p$, t, t);
    execute format('drop policy if exists "ändern Verwaltung oder Korrektur" on public.%I', t);
    execute format($p$create policy "ändern Verwaltung oder Korrektur" on public.%I for update using (exists (select 1 from public.nachweise n where n.id = %I.nachweis_id and ((n.erstellt_von = (select auth.uid()) and privat.nachweis_offen(n.status, n.created_at, n.bearbeitet_am)) or (select privat.ist_verwaltung()))))$p$, t, t);
  end loop;
end $$;

drop policy if exists "eigene bei Korrektur ersetzen" on public.abwesenheiten;
create policy "eigene bei Korrektur ersetzen" on public.abwesenheiten for delete
  using (mitarbeiter_id = (select auth.uid()) and (select privat.ist_aktiv()) and exists (
    select 1 from public.nachweise n where n.id = abwesenheiten.nachweis_id and n.erstellt_von = (select auth.uid())
      and privat.nachweis_offen(n.status, n.created_at, n.bearbeitet_am)));

drop policy if exists "Fassungen sichern" on public.nachweis_fassungen;
create policy "Fassungen sichern" on public.nachweis_fassungen for insert
  with check ((select privat.ist_verwaltung()) or exists (
    select 1 from public.nachweise n where n.id = nachweis_fassungen.nachweis_id and n.erstellt_von = (select auth.uid())
      and privat.nachweis_offen(n.status, n.created_at, n.bearbeitet_am)));

-- 6) Einreichen: Korrektur wie bisher, dazu Nachtrag im Zeitfenster (nur wenn die App ihn ausdrücklich meldet)
create or replace function public.nachweis_einreichen(p jsonb)
returns jsonb language plpgsql set search_path = '' as $function$
declare
  v_id uuid; v_status text; v_created timestamptz; v_bearb timestamptz;
  v_client text := p->>'client_id'; v_neu boolean := true; r jsonb; v_sa uuid; v_nachtrag boolean := false;
begin
  if auth.uid() is null or not privat.ist_aktiv() then
    raise exception 'Konto ist nicht angemeldet oder nicht freigeschaltet';
  end if;
  if coalesce(v_client, '') = '' or (p->>'datum') is null then
    raise exception 'client_id und datum sind Pflicht';
  end if;
  if nullif(p->>'serviceauftrag_id', '') is not null then
    select id into v_sa from public.serviceauftraege where id = (p->>'serviceauftrag_id')::uuid;
  end if;

  select id, status, created_at, bearbeitet_am into v_id, v_status, v_created, v_bearb from public.nachweise where client_id = v_client;

  if v_id is not null then
    if v_status = 'korrektur' then
      v_nachtrag := false;
    elsif coalesce((p->>'nachtrag')::boolean, false) then
      if not privat.nachweis_offen(v_status, v_created, v_bearb) then
        raise exception 'Änderungszeit abgelaufen: Ein gesendeter Nachweis kann nur bis 9:00 Uhr am Folgetag geändert werden (oder wurde vom Büro schon bearbeitet/freigegeben). Bitte das Büro kontaktieren.';
      end if;
      v_nachtrag := true;
    else
      return jsonb_build_object('id', v_id, 'status', v_status, 'bereits_vorhanden', true);
    end if;
    v_neu := false;
    insert into public.nachweis_fassungen (nachweis_id, anlass, inhalt)
      values (v_id, case when v_nachtrag then 'nachtrag' else 'korrektur' end, public.nachweis_stand(v_id));
    delete from public.zeiten where nachweis_id = v_id;
    delete from public.regiestunden where nachweis_id = v_id;
    delete from public.werkstattstunden where nachweis_id = v_id;
    delete from public.abwesenheiten where nachweis_id = v_id and mitarbeiter_id = auth.uid();
    if jsonb_array_length(coalesce(p->'fotos', '[]'::jsonb)) > 0 then
      delete from public.fotos where nachweis_id = v_id;
    end if;
    update public.nachweise set
      datum = (p->>'datum')::date, auftraggeber = p->>'auftraggeber', baustelle = p->>'baustelle',
      auftragsnummer = p->>'auftragsnummer', leistung = p->>'leistung', unterschrift_name = p->>'unterschrift_name',
      pdf_pfad = coalesce(p->>'pdf_pfad', pdf_pfad), daten = coalesce(p->'daten', '{}'::jsonb),
      serviceauftrag_id = coalesce(v_sa, serviceauftrag_id),
      korrigiert_am = case when v_nachtrag then korrigiert_am else now() end,
      nachgetragen_am = case when v_nachtrag then now() else nachgetragen_am end,
      status = 'eingereicht', freigegeben_von = null, freigegeben_am = null
    where id = v_id;
  else
    insert into public.nachweise (client_id, datum, auftraggeber, baustelle, auftragsnummer, leistung, unterschrift_name, pdf_pfad, daten, serviceauftrag_id)
    values (v_client, (p->>'datum')::date, p->>'auftraggeber', p->>'baustelle', p->>'auftragsnummer', p->>'leistung',
            p->>'unterschrift_name', p->>'pdf_pfad', coalesce(p->'daten', '{}'::jsonb), v_sa)
    returning id into v_id;
  end if;

  for r in select * from jsonb_array_elements(coalesce(p->'zeiten', '[]'::jsonb)) loop
    insert into public.zeiten (nachweis_id, position, mitarbeiter_name, beginn, ende, pause_min, stunden)
    values (v_id, coalesce(r->>'position',''), r->>'name', nullif(r->>'beginn','')::time, nullif(r->>'ende','')::time,
            coalesce(nullif(r->>'pause','')::integer, 0), nullif(r->>'stunden','')::numeric);
  end loop;
  for r in select * from jsonb_array_elements(coalesce(p->'regie', '[]'::jsonb)) loop
    insert into public.regiestunden (nachweis_id, position, mitarbeiter_name, stunden)
    values (v_id, coalesce(r->>'position',''), r->>'name', nullif(r->>'stunden','')::numeric);
  end loop;
  for r in select * from jsonb_array_elements(coalesce(p->'werkstatt', '[]'::jsonb)) loop
    insert into public.werkstattstunden (nachweis_id, mitarbeiter_name, beginn, ende, stunden, beschreibung)
    values (v_id, r->>'name', nullif(r->>'beginn','')::time, nullif(r->>'ende','')::time, nullif(r->>'stunden','')::numeric, r->>'beschreibung');
  end loop;
  for r in select * from jsonb_array_elements(coalesce(p->'abwesenheiten', '[]'::jsonb)) loop
    insert into public.abwesenheiten (nachweis_id, art, tag, menge, einheit)
    values (v_id, r->>'art', nullif(r->>'tag','')::date, nullif(r->>'menge','')::numeric, r->>'einheit');
  end loop;
  for r in select * from jsonb_array_elements(coalesce(p->'fotos', '[]'::jsonb)) loop
    insert into public.fotos (nachweis_id, pfad) values (v_id, r#>>'{}');
  end loop;

  if v_sa is not null then
    update public.serviceauftraege set status = 'in_bearbeitung' where id = v_sa and status = 'offen';
  end if;

  return jsonb_build_object('id', v_id, 'status', 'eingereicht', 'bereits_vorhanden', false, 'neu', v_neu, 'nachtrag', v_nachtrag);
end $function$;
