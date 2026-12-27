-- Baustellen-Aufträge: im Portal angelegt (Reiter „Baustellen-Aufträge“), in der App unter „Auftrag / Baustelle“ auswählbar.
-- Serviceaufträge: alle offenen und laufenden sind für jeden aktiven Monteur sichtbar, nicht nur die zugeteilten.

create table if not exists public.baustellen_auftraege (
  id uuid primary key default gen_random_uuid(),
  nummer text,
  auftraggeber text not null,
  adresse text,
  beschreibung text,
  status text not null default 'offen' check (status in ('offen', 'abgeschlossen')),
  erstellt_von uuid default auth.uid() references public.profiles(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.baustellen_auftraege enable row level security;

create or replace function privat.baustelle_schutz() returns trigger language plpgsql security definer set search_path to '' as $$
begin
  new.updated_at := now();
  if tg_op = 'UPDATE' then new.created_at := old.created_at; new.erstellt_von := old.erstellt_von; end if;
  return new;
end $$;
drop trigger if exists baustelle_schutz on public.baustellen_auftraege;
create trigger baustelle_schutz before insert or update on public.baustellen_auftraege for each row execute function privat.baustelle_schutz();
drop trigger if exists protokoll_baustellen_auftraege on public.baustellen_auftraege;
create trigger protokoll_baustellen_auftraege after insert or delete or update on public.baustellen_auftraege for each row execute function privat.protokolliere();

drop policy if exists "Büro alle, Monteure offene lesen" on public.baustellen_auftraege;
create policy "Büro alle, Monteure offene lesen" on public.baustellen_auftraege for select to authenticated
  using ((select privat.ist_verwaltung()) or (status = 'offen' and (select privat.ist_aktiv())));
drop policy if exists "Büro legt an" on public.baustellen_auftraege;
create policy "Büro legt an" on public.baustellen_auftraege for insert to authenticated with check ((select privat.ist_verwaltung()));
drop policy if exists "Büro ändert" on public.baustellen_auftraege;
create policy "Büro ändert" on public.baustellen_auftraege for update to authenticated
  using ((select privat.ist_verwaltung())) with check ((select privat.ist_verwaltung()));
drop policy if exists "Admin löscht" on public.baustellen_auftraege;
create policy "Admin löscht" on public.baustellen_auftraege for delete to authenticated using ((select privat.ist_admin()));

alter table public.nachweise add column if not exists baustellen_auftrag_id uuid references public.baustellen_auftraege(id) on delete set null;
create index if not exists nachweise_baustellen_auftrag_idx on public.nachweise (baustellen_auftrag_id);

-- Serviceaufträge: offene und laufende für alle aktiven Monteure lesbar
drop policy if exists "Büro alle, Monteur eigene lesen" on public.serviceauftraege;
create policy "Büro alle, Monteur eigene lesen" on public.serviceauftraege for select to authenticated
  using ((select privat.ist_verwaltung()) or ((select privat.ist_aktiv()) and (monteur_id = (select auth.uid()) or status in ('offen', 'in_bearbeitung'))));
-- „Begonnen“: auch bei Aufträgen ohne zugeteilten Monteur (der Schutz-Trigger lässt Monteure weiterhin nur den Status ändern)
drop policy if exists "Büro ändert, Monteur eigenen Status" on public.serviceauftraege;
create policy "Büro ändert, Monteur eigenen Status" on public.serviceauftraege for update to authenticated
  using ((select privat.ist_verwaltung()) or ((monteur_id = (select auth.uid()) or monteur_id is null) and (select privat.ist_aktiv()) and status in ('offen', 'in_bearbeitung')))
  with check ((select privat.ist_verwaltung()) or monteur_id = (select auth.uid()) or monteur_id is null);

-- Nachweis einreichen: Baustellen-Auftrag mitspeichern
create or replace function public.nachweis_einreichen(p jsonb)
 returns jsonb
 language plpgsql
 set search_path to ''
as $function$
declare
  v_id uuid; v_status text; v_created timestamptz; v_bearb timestamptz;
  v_client text := p->>'client_id'; v_neu boolean := true; r jsonb; v_sa uuid; v_ba uuid; v_nachtrag boolean := false;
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
  if nullif(p->>'baustellen_auftrag_id', '') is not null then
    select id into v_ba from public.baustellen_auftraege where id = (p->>'baustellen_auftrag_id')::uuid;
  end if;
  select id, status, created_at, bearbeitet_am into v_id, v_status, v_created, v_bearb from public.nachweise where client_id = v_client;
  if v_id is not null then
    if v_status in ('korrektur', 'scan') then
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
      pdf_pfad = coalesce(p->>'pdf_pfad', pdf_pfad),
      daten = coalesce(p->'daten', '{}'::jsonb) || case when daten ? 'scan' and not (coalesce(p->'daten', '{}'::jsonb) ? 'scan') then jsonb_build_object('scan', daten->'scan') else '{}'::jsonb end,
      serviceauftrag_id = coalesce(v_sa, serviceauftrag_id),
      baustellen_auftrag_id = coalesce(v_ba, baustellen_auftrag_id),
      korrigiert_am = case when v_nachtrag then korrigiert_am else now() end,
      nachgetragen_am = case when v_nachtrag then now() else nachgetragen_am end,
      status = 'eingereicht', freigegeben_von = null, freigegeben_am = null
    where id = v_id;
  else
    insert into public.nachweise (client_id, datum, auftraggeber, baustelle, auftragsnummer, leistung, unterschrift_name, pdf_pfad, daten, serviceauftrag_id, baustellen_auftrag_id)
    values (v_client, (p->>'datum')::date, p->>'auftraggeber', p->>'baustelle', p->>'auftragsnummer', p->>'leistung',
            p->>'unterschrift_name', p->>'pdf_pfad', coalesce(p->'daten', '{}'::jsonb), v_sa, v_ba)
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
