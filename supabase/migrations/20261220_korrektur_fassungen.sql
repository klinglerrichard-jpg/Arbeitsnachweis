-- Arbeitsnachweis: korrigierte Nachweise erkennen und Änderungen nachvollziehen
-- Einfügen in Supabase > SQL Editor > "New query" > Run

alter table public.nachweise add column if not exists korrigiert_am timestamptz;

create table if not exists public.nachweis_fassungen (
  id uuid primary key default gen_random_uuid(),
  nachweis_id uuid not null references public.nachweise(id) on delete cascade,
  anlass text not null default 'korrektur' check (anlass in ('korrektur','buero')),
  inhalt jsonb not null,
  erstellt_von uuid default auth.uid() references public.profiles(id),
  erstellt_am timestamptz not null default now()
);
create index if not exists nachweis_fassungen_nachweis_idx on public.nachweis_fassungen (nachweis_id);
create index if not exists nachweis_fassungen_von_idx on public.nachweis_fassungen (erstellt_von);
alter table public.nachweis_fassungen enable row level security;
drop policy if exists "Fassungen lesen" on public.nachweis_fassungen;
create policy "Fassungen lesen" on public.nachweis_fassungen for select to authenticated
  using ((select privat.ist_verwaltung()) or exists (select 1 from public.nachweise n where n.id = nachweis_id and n.erstellt_von = (select auth.uid())));
drop policy if exists "Fassungen sichern" on public.nachweis_fassungen;
create policy "Fassungen sichern" on public.nachweis_fassungen for insert to authenticated
  with check ((select privat.ist_verwaltung()) or exists (select 1 from public.nachweise n where n.id = nachweis_id and n.erstellt_von = (select auth.uid()) and n.status = 'korrektur'));
revoke all on public.nachweis_fassungen from anon;

-- Stand eines Nachweises als JSON (für Fassungen)
create or replace function public.nachweis_stand(v_id uuid) returns jsonb
language sql stable security invoker set search_path = '' as $$
  select jsonb_build_object(
    'kopf', (select jsonb_build_object('datum', datum, 'auftraggeber', auftraggeber, 'baustelle', baustelle, 'auftragsnummer', auftragsnummer,
             'leistung', leistung, 'unterschrift_name', unterschrift_name, 'erstellt_von', erstellt_von, 'serviceauftrag_id', serviceauftrag_id)
             from public.nachweise where id = v_id),
    'zeiten', (select coalesce(jsonb_agg(jsonb_build_object('position', position, 'name', mitarbeiter_name, 'beginn', to_char(beginn,'HH24:MI'), 'ende', to_char(ende,'HH24:MI'), 'pause', pause_min, 'stunden', stunden) order by position, beginn), '[]'::jsonb) from public.zeiten where nachweis_id = v_id),
    'regie', (select coalesce(jsonb_agg(jsonb_build_object('position', position, 'name', mitarbeiter_name, 'stunden', stunden) order by position), '[]'::jsonb) from public.regiestunden where nachweis_id = v_id),
    'werkstatt', (select coalesce(jsonb_agg(jsonb_build_object('name', mitarbeiter_name, 'beginn', to_char(beginn,'HH24:MI'), 'ende', to_char(ende,'HH24:MI'), 'stunden', stunden, 'beschreibung', beschreibung) order by beginn), '[]'::jsonb) from public.werkstattstunden where nachweis_id = v_id),
    'abwesenheiten', (select coalesce(jsonb_agg(jsonb_build_object('art', art, 'tag', tag, 'menge', menge, 'einheit', einheit) order by art, tag), '[]'::jsonb) from public.abwesenheiten where nachweis_id = v_id),
    'fotos', (select count(*) from public.fotos where nachweis_id = v_id))
$$;
revoke execute on function public.nachweis_stand(uuid) from public, anon;
grant execute on function public.nachweis_stand(uuid) to authenticated;

-- Einreichen aus der App: bei einer Korrektur vorher den alten Stand sichern und als "korrigiert" markieren
create or replace function public.nachweis_einreichen(p jsonb) returns jsonb
language plpgsql security invoker set search_path = '' as $$
declare
  v_id uuid; v_status text; v_client text := p->>'client_id'; v_neu boolean := true; r jsonb; v_sa uuid;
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

  select id, status into v_id, v_status from public.nachweise where client_id = v_client;

  if v_id is not null then
    if v_status <> 'korrektur' then
      return jsonb_build_object('id', v_id, 'status', v_status, 'bereits_vorhanden', true);
    end if;
    v_neu := false;
    insert into public.nachweis_fassungen (nachweis_id, anlass, inhalt) values (v_id, 'korrektur', public.nachweis_stand(v_id));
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
      serviceauftrag_id = coalesce(v_sa, serviceauftrag_id), korrigiert_am = now(),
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

  return jsonb_build_object('id', v_id, 'status', 'eingereicht', 'bereits_vorhanden', false, 'neu', v_neu);
end $$;
revoke execute on function public.nachweis_einreichen(jsonb) from public, anon;
grant execute on function public.nachweis_einreichen(jsonb) to authenticated;

-- Bearbeiten durch das Büro: ebenfalls vorher den Stand sichern
create or replace function public.nachweis_bearbeiten(p jsonb) returns jsonb
language plpgsql security invoker set search_path = '' as $$
declare v_id uuid := (p->>'id')::uuid; v_ma uuid; r jsonb;
begin
  if not privat.ist_verwaltung() then raise exception 'Nur Verwaltung und Administratoren dürfen Nachweise bearbeiten'; end if;
  if (p->>'datum') is null then raise exception 'Datum ist Pflicht'; end if;
  select coalesce(nullif(p->>'erstellt_von','')::uuid, erstellt_von) into v_ma from public.nachweise where id = v_id;
  if v_ma is null then raise exception 'Nachweis nicht gefunden'; end if;

  insert into public.nachweis_fassungen (nachweis_id, anlass, inhalt) values (v_id, 'buero', public.nachweis_stand(v_id));

  update public.nachweise set
    datum = (p->>'datum')::date, auftraggeber = p->>'auftraggeber', baustelle = p->>'baustelle',
    auftragsnummer = p->>'auftragsnummer', leistung = p->>'leistung', unterschrift_name = p->>'unterschrift_name',
    erstellt_von = v_ma, serviceauftrag_id = nullif(p->>'serviceauftrag_id','')::uuid,
    bearbeitet_am = now(), bearbeitet_von = auth.uid()
  where id = v_id;

  delete from public.zeiten where nachweis_id = v_id;
  delete from public.regiestunden where nachweis_id = v_id;
  delete from public.werkstattstunden where nachweis_id = v_id;
  delete from public.abwesenheiten where nachweis_id = v_id;
  delete from public.fotos where nachweis_id = v_id and id in (select (x#>>'{}')::uuid from jsonb_array_elements(coalesce(p->'fotos_loeschen','[]'::jsonb)) x);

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
    values (v_id, r->>'name', nullif(r->>'beginn','')::time, nullif(r->>'ende','')::time, nullif(r->>'stunden','')::numeric, coalesce(nullif(r->>'beschreibung',''), '–'));
  end loop;
  for r in select * from jsonb_array_elements(coalesce(p->'abwesenheiten', '[]'::jsonb)) loop
    insert into public.abwesenheiten (mitarbeiter_id, nachweis_id, art, tag, menge, einheit)
    values (v_ma, v_id, r->>'art', nullif(r->>'tag','')::date, nullif(r->>'menge','')::numeric, nullif(r->>'einheit',''));
  end loop;
  for r in select * from jsonb_array_elements(coalesce(p->'fotos_neu', '[]'::jsonb)) loop
    insert into public.fotos (nachweis_id, pfad) values (v_id, r#>>'{}');
  end loop;
  return jsonb_build_object('id', v_id);
end $$;
revoke execute on function public.nachweis_bearbeiten(jsonb) from public, anon;
grant execute on function public.nachweis_bearbeiten(jsonb) to authenticated;

select 'fertig' as ergebnis;
