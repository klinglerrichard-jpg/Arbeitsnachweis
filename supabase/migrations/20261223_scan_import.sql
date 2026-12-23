-- Handgeschriebene Nachweise per Scan (kundenservice@klinglerteam.at) einlesen
-- Status 'scan' = von Claude gelesen, wartet auf Prüfung durch Mitarbeiter oder Büro.
-- Solange 'scan': zählt in keiner Auswertung, keine Doppelbuchungs-Prüfung.

-- 1) Neuer Status
alter table public.nachweise drop constraint nachweise_status_check;
alter table public.nachweise add constraint nachweise_status_check check (status = any (array['eingereicht','korrektur','freigegeben','scan']));

-- 2) Scan-Entwürfe sind wie Korrekturen für den Ersteller änderbar/löschbar
create or replace function privat.nachweis_offen(p_status text, p_eingereicht timestamptz, p_bearbeitet timestamptz)
returns boolean language sql stable set search_path to '' as $$
  select p_status in ('korrektur', 'scan')
      or (p_status = 'eingereicht' and p_bearbeitet is null and now() < privat.bearbeitbar_bis(p_eingereicht))
$$;

-- 3) Doppelbuchung: Scan-Entwürfe weder prüfen noch als Konflikt werten
create or replace function privat.zeit_doppelbuchung()
returns trigger language plpgsql security definer set search_path to '' as $$
declare
  v_datum date; v_status text; v_von timestamp; v_bis timestamp; k record;
begin
  if new.beginn is null or new.ende is null or coalesce(trim(new.mitarbeiter_name), '') = '' then return null; end if;
  select n.datum, n.status into v_datum, v_status from public.nachweise n where n.id = new.nachweis_id;
  if v_datum is null or v_status = 'scan' then return null; end if;
  v_von := v_datum + new.beginn;
  v_bis := v_datum + new.ende;
  if v_bis <= v_von then v_bis := v_bis + interval '1 day'; end if;
  select z.beginn, z.ende, n.datum, coalesce(nullif(n.auftraggeber, ''), 'ohne Auftraggeber') as auftraggeber
    into k
    from public.zeiten z join public.nachweise n on n.id = z.nachweis_id
   where z.id <> new.id
     and n.status <> 'scan'
     and lower(trim(z.mitarbeiter_name)) = lower(trim(new.mitarbeiter_name))
     and n.datum between v_datum - 1 and v_datum + 1
     and z.beginn is not null and z.ende is not null
     and tsrange(n.datum + z.beginn,
                 case when z.ende <= z.beginn then n.datum + z.ende + interval '1 day' else n.datum + z.ende end)
         && tsrange(v_von, v_bis)
   limit 1;
  if found then
    raise exception 'Doppelbuchung: % ist am % von % bis % Uhr bereits eingetragen (Nachweis „%“). Bitte die Zeiten korrigieren.',
      trim(new.mitarbeiter_name), to_char(k.datum, 'DD.MM.YYYY'), to_char(k.beginn, 'HH24:MI'), to_char(k.ende, 'HH24:MI'), k.auftraggeber
      using errcode = 'P0001';
  end if;
  return null;
end $$;

-- Wird ein Scan-Entwurf vom Büro übernommen, Zeiten jetzt auf Doppelbuchung prüfen
create or replace function privat.scan_uebernommen()
returns trigger language plpgsql security definer set search_path to '' as $$
begin
  if old.status = 'scan' and new.status <> 'scan' then
    update public.zeiten set mitarbeiter_name = mitarbeiter_name where nachweis_id = new.id;
  end if;
  return null;
end $$;
drop trigger if exists nachweis_scan_uebernommen on public.nachweise;
create trigger nachweis_scan_uebernommen after update of status on public.nachweise
  for each row execute function privat.scan_uebernommen();

-- 4) Eingangsliste: welche Mails/Seiten schon gelesen wurden (verhindert doppeltes Einlesen)
create table if not exists public.scan_eingang (
  id uuid primary key default gen_random_uuid(),
  message_id text not null,
  teil int not null default 1,
  datei text,
  scan_url text,
  erhalten timestamptz,
  ergebnis text not null default 'angelegt' check (ergebnis in ('angelegt','kein_nachweis','fehler')),
  nachweis_id uuid references public.nachweise(id) on delete set null,
  hinweis text,
  created_at timestamptz not null default now(),
  unique (message_id, teil)
);
alter table public.scan_eingang enable row level security;
drop policy if exists "Verwaltung liest Scan-Eingang" on public.scan_eingang;
create policy "Verwaltung liest Scan-Eingang" on public.scan_eingang for select to authenticated using ((select privat.ist_verwaltung()));
grant select on public.scan_eingang to authenticated;

-- 5) Einreichen aus der App: Scan-Entwurf wie Korrektur übernehmen
CREATE OR REPLACE FUNCTION public.nachweis_einreichen(p jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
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

-- 6) "Meine Stunden" in der App ohne Scan-Entwürfe
create or replace function public.meine_stunden(p_von date, p_bis date)
 returns table(tag date, art text, menge numeric, info text)
 language sql stable security definer set search_path to ''
as $function$
  with ich as (
    select p.id, lower(trim(p.name)) as name from public.profiles p
    where p.id = auth.uid() and privat.ist_aktiv()
  ), nw as (
    select n.id, n.datum, n.erstellt_von, n.auftraggeber from public.nachweise n
    where n.datum between p_von and p_bis and n.status <> 'scan'
  )
  select nw.datum, 'arbeitszeit', z.stunden, nw.auftraggeber
    from nw join public.zeiten z on z.nachweis_id = nw.id, ich
    where lower(trim(coalesce(z.mitarbeiter_name, ''))) = ich.name or (coalesce(trim(z.mitarbeiter_name), '') = '' and nw.erstellt_von = ich.id)
  union all
  select nw.datum, 'regie', r.stunden, nw.auftraggeber
    from nw join public.regiestunden r on r.nachweis_id = nw.id, ich
    where lower(trim(coalesce(r.mitarbeiter_name, ''))) = ich.name or (coalesce(trim(r.mitarbeiter_name), '') = '' and nw.erstellt_von = ich.id)
  union all
  select nw.datum, 'werkstatt', w.stunden, w.beschreibung
    from nw join public.werkstattstunden w on w.nachweis_id = nw.id, ich
    where lower(trim(coalesce(w.mitarbeiter_name, ''))) = ich.name or (coalesce(trim(w.mitarbeiter_name), '') = '' and nw.erstellt_von = ich.id)
  union all
  select coalesce(a.tag, n.datum), a.art, coalesce(a.menge, 1), null
    from public.abwesenheiten a join public.nachweise n on n.id = a.nachweis_id, ich
    where a.mitarbeiter_id = ich.id and n.status <> 'scan' and coalesce(a.tag, n.datum) between p_von and p_bis
  union all
  select e.tag, e.art, e.menge, e.bemerkung
    from public.stunden_eintraege e, ich
    where e.mitarbeiter_id = ich.id and e.tag between p_von and p_bis
$function$;


-- 7) Mitarbeiter anhand des gelesenen Namens finden
create or replace function privat.ma_finden(p_name text)
returns uuid language plpgsql stable security definer set search_path to '' as $$
declare v text := lower(regexp_replace(trim(coalesce(p_name, '')), '\s+', ' ', 'g')); v_id uuid; w text[];
begin
  if v = '' then return null; end if;
  select id into v_id from public.profiles where aktiv and lower(regexp_replace(trim(name), '\s+', ' ', 'g')) = v limit 1;
  if v_id is not null then return v_id; end if;
  w := string_to_array(v, ' ');
  if array_length(w, 1) = 2 then   -- „Nachname Vorname“
    select id into v_id from public.profiles where aktiv and lower(regexp_replace(trim(name), '\s+', ' ', 'g')) = w[2] || ' ' || w[1] limit 1;
    if v_id is not null then return v_id; end if;
  end if;
  -- nur ein Wort oder Abkürzung: eindeutiger Treffer auf Vor- oder Nachname
  if (select count(*) from public.profiles where aktiv and (lower(name) like v || ' %' or lower(name) like '% ' || v)) = 1 then
    select id into v_id from public.profiles where aktiv and (lower(name) like v || ' %' or lower(name) like '% ' || v);
  end if;
  return v_id;
end $$;

-- 8) Scan anlegen (nur für die geplante Aufgabe, nicht für App-Benutzer)
create or replace function public.scan_anlegen(p jsonb)
returns jsonb language plpgsql security definer set search_path to '' as $$
declare
  v_msg text := p->>'message_id'; v_teil int := coalesce((p->>'teil')::int, 1);
  v_admin uuid := 'b4734e8f-f096-42fc-abb2-599cd12c21ef';
  v_owner uuid; v_zuordnung boolean := false; v_id uuid; v_vorh uuid; r jsonb; i int;
  v_zeit jsonb := '[]'; v_regie jsonb := '[]'; v_ws jsonb := '[]'; v_abw jsonb := '{}';
  v_name text; v_kn text; v_std numeric; v_b time; v_e time; v_p int; v_datum date;
  v_unsicher jsonb := coalesce(p->'unsicher', '[]');
  v_ohne_uhr boolean := false;
begin
  if coalesce(v_msg, '') = '' then raise exception 'message_id fehlt'; end if;
  select nachweis_id into v_vorh from public.scan_eingang where message_id = v_msg and teil = v_teil;
  if found then return jsonb_build_object('bereits_vorhanden', true, 'nachweis_id', v_vorh); end if;
  v_datum := nullif(p->>'datum', '')::date;
  if v_datum is null then raise exception 'datum fehlt (Teil %)', v_teil; end if;

  v_owner := privat.ma_finden(p->>'mitarbeiter');
  if v_owner is null then   -- sonst erster erkennbarer Name in den Zeiten/Regie
    select privat.ma_finden(x->>'name') into v_owner from jsonb_array_elements(coalesce(p->'zeiten','[]') || coalesce(p->'regie','[]') || coalesce(p->'werkstatt','[]')) x
     where privat.ma_finden(x->>'name') is not null limit 1;
  end if;
  if v_owner is null then v_owner := v_admin; v_zuordnung := true; end if;

  perform set_config('request.jwt.claims', json_build_object('sub', v_admin, 'role', 'authenticated')::text, true);

  insert into public.nachweise (client_id, erstellt_von, datum, auftraggeber, baustelle, auftragsnummer, leistung, status, bemerkung_verwaltung, daten)
  values ('scan-' || md5(v_msg || '-' || v_teil), v_owner, v_datum, nullif(p->>'auftraggeber',''),
          nullif(concat_ws(' · ', nullif(p->>'adresse',''), nullif(concat_ws(', ', 'Geschoss ' || nullif(p->>'geschoss',''), 'Raum ' || nullif(p->>'raum','')), '')), ''),
          nullif(p->>'auftragsnr',''), nullif(p->>'leistung',''), 'scan',
          case when v_zuordnung then 'Vom Scan – Mitarbeiter nicht erkannt („' || coalesce(p->>'mitarbeiter','?') || '“), bitte zuordnen'
               else 'Vom Scan – bitte prüfen' end, '{}')
  returning id into v_id;

  i := 0;
  for r in select * from jsonb_array_elements(coalesce(p->'zeiten', '[]')) loop
    v_name := coalesce(nullif(trim(r->>'name'),''), p->>'mitarbeiter');
    v_kn := coalesce((select name from public.profiles where id = privat.ma_finden(v_name)), v_name);
    v_b := nullif(r->>'beginn','')::time; v_e := nullif(r->>'ende','')::time; v_p := coalesce(nullif(r->>'pause','')::int, 0);
    v_std := nullif(r->>'stunden','')::numeric;
    if v_b is not null and v_e is not null then
      v_std := round(((extract(epoch from (v_e - v_b)) / 3600.0 + case when v_e <= v_b then 24 else 0 end) - v_p / 60.0)::numeric, 2);
    end if;
    insert into public.zeiten (nachweis_id, position, mitarbeiter_name, beginn, ende, pause_min, stunden)
      values (v_id, 'Mitarbeiter', v_kn, v_b, v_e, v_p, v_std);
    -- Nur Stunden auf dem Zettel: für das App-Formular Uhrzeiten ab 07:00 vorschlagen (Mitarbeiter korrigiert beim Prüfen)
    if v_b is null and v_e is null and v_std is not null and v_std > 0 then
      v_ohne_uhr := true;
      if i < 8 then v_zeit := v_zeit || jsonb_build_object('beginn', '07:00', 'ende', to_char(time '07:00' + make_interval(mins => round(v_std * 60)::int), 'HH24:MI'), 'pause', '', 'name', coalesce(v_kn,'')); end if;
    elsif i < 8 then v_zeit := v_zeit || jsonb_build_object('beginn', coalesce(to_char(v_b,'HH24:MI'),''), 'ende', coalesce(to_char(v_e,'HH24:MI'),''), 'pause', case when v_p > 0 then v_p::text else '' end, 'name', coalesce(v_kn,'')); end if;
    i := i + 1;
  end loop;
  i := 0;
  for r in select * from jsonb_array_elements(coalesce(p->'regie', '[]')) loop
    v_name := coalesce(nullif(trim(r->>'name'),''), p->>'mitarbeiter');
    v_kn := coalesce((select name from public.profiles where id = privat.ma_finden(v_name)), v_name);
    insert into public.regiestunden (nachweis_id, position, mitarbeiter_name, stunden) values (v_id, 'Mitarbeiter', v_kn, nullif(r->>'stunden','')::numeric);
    if i < 5 then v_regie := v_regie || jsonb_build_object('std', coalesce(r->>'stunden',''), 'name', coalesce(v_kn,'')); end if;
    i := i + 1;
  end loop;
  for r in select * from jsonb_array_elements(coalesce(p->'werkstatt', '[]')) loop
    v_name := coalesce(nullif(trim(r->>'name'),''), p->>'mitarbeiter');
    v_kn := coalesce((select name from public.profiles where id = privat.ma_finden(v_name)), v_name);
    v_b := nullif(r->>'beginn','')::time; v_e := nullif(r->>'ende','')::time; v_std := nullif(r->>'stunden','')::numeric;
    if v_b is not null and v_e is not null then v_std := round((extract(epoch from (v_e - v_b)) / 3600.0)::numeric, 2); end if;
    insert into public.werkstattstunden (nachweis_id, mitarbeiter_name, beginn, ende, stunden, beschreibung)
      values (v_id, v_kn, v_b, v_e, v_std, coalesce(nullif(r->>'beschreibung',''), 'Werkstatt'));
    v_ws := v_ws || jsonb_build_object('beginn', coalesce(to_char(v_b,'HH24:MI'),''), 'ende', coalesce(to_char(v_e,'HH24:MI'),''), 'name', coalesce(v_kn,''), 'desc', coalesce(r->>'beschreibung',''));
  end loop;
  for r in select * from jsonb_array_elements(coalesce(p->'abwesenheiten', '[]')) loop
    insert into public.abwesenheiten (mitarbeiter_id, nachweis_id, art, tag, menge, einheit)
      values (v_owner, v_id, r->>'art', coalesce(nullif(r->>'tag','')::date, v_datum),
              case when r->>'art' = 'fortzahlung' then coalesce(nullif(r->>'stunden','')::numeric, 8) else 1 end,
              case when r->>'art' = 'fortzahlung' then 'std' else 'tag' end);
  end loop;
  if v_ohne_uhr then v_unsicher := v_unsicher || to_jsonb('Auf dem Zettel stehen nur Stunden – Uhrzeiten ab 07:00 vorgeschlagen, bitte richtige Zeiten eintragen'::text); end if;
  -- Abwesenheiten für das App-Formular (von–bis je Art)
  select coalesce(jsonb_object_agg(k, v), '{}') into v_abw from (
    select 'abw' || s.k || 'An' k, to_jsonb(true) v from (values ('urlaub','Url'),('krankenstand','Kr'),('schule','Sc')) s(art,k)
      where exists (select 1 from jsonb_array_elements(coalesce(p->'abwesenheiten','[]')) x where x->>'art' = s.art)
    union all
    select 'abw' || s.k || 'Von', to_jsonb(min(coalesce(nullif(x->>'tag',''), v_datum::text))) from (values ('urlaub','Url'),('krankenstand','Kr'),('schule','Sc')) s(art,k)
      join jsonb_array_elements(coalesce(p->'abwesenheiten','[]')) x on x->>'art' = s.art group by s.k
    union all
    select 'abw' || s.k || 'Bis', to_jsonb(max(coalesce(nullif(x->>'tag',''), v_datum::text))) from (values ('urlaub','Url'),('krankenstand','Kr'),('schule','Sc')) s(art,k)
      join jsonb_array_elements(coalesce(p->'abwesenheiten','[]')) x on x->>'art' = s.art group by s.k
    union all
    select 'abwFeiertag', to_jsonb(true) where exists (select 1 from jsonb_array_elements(coalesce(p->'abwesenheiten','[]')) x where x->>'art' = 'feiertag')
    union all
    select 'abwFortz', to_jsonb(true) where exists (select 1 from jsonb_array_elements(coalesce(p->'abwesenheiten','[]')) x where x->>'art' = 'fortzahlung')
    union all
    select 'abwFortzStd', to_jsonb(replace(coalesce(max(x->>'stunden'), '8'), '.', ',')) from jsonb_array_elements(coalesce(p->'abwesenheiten','[]')) x where x->>'art' = 'fortzahlung' having count(*) > 0
  ) q;

  update public.nachweise set daten = jsonb_build_object(
      'header', jsonb_build_object('auftraggeber', coalesce(p->>'auftraggeber',''), 'datum', v_datum::text, 'adresse', coalesce(p->>'adresse',''),
         'auftragsnr', coalesce(p->>'auftragsnr',''), 'geschoss', coalesce(p->>'geschoss',''), 'raum', coalesce(p->>'raum',''),
         'leistung', coalesce(p->>'leistung',''), 'beschreibung', coalesce(p->>'beschreibung',''), 'sigName', ''),
      'zeit', v_zeit, 'regie', v_regie, 'ws', v_ws, 'cal', '{}'::jsonb, 'zulage', false, 'sig', null, 'abwNeu', v_abw,
      'scan', jsonb_build_object('url', p->>'scan_url', 'datei', p->>'datei', 'message_id', v_msg, 'teil', v_teil,
         'gelesen_am', now(), 'mitarbeiter_gelesen', p->>'mitarbeiter', 'zuordnung', v_zuordnung, 'unsicher', v_unsicher,
         'hinweis', p->>'hinweis'))
   where id = v_id;

  insert into public.scan_eingang (message_id, teil, datei, scan_url, erhalten, ergebnis, nachweis_id, hinweis)
    values (v_msg, v_teil, p->>'datei', p->>'scan_url', nullif(p->>'erhalten','')::timestamptz, 'angelegt', v_id,
            case when v_zuordnung then 'Mitarbeiter nicht erkannt' end);
  return jsonb_build_object('nachweis_id', v_id, 'mitarbeiter', (select name from public.profiles where id = v_owner), 'zuordnung_noetig', v_zuordnung);
end $$;

-- Mails/Seiten ohne Arbeitsnachweis oder mit Fehler vermerken, damit sie nicht erneut gelesen werden
create or replace function public.scan_vermerken(p_message_id text, p_teil int, p_ergebnis text, p_hinweis text, p_datei text default null, p_url text default null)
returns void language sql security definer set search_path to '' as $$
  insert into public.scan_eingang (message_id, teil, ergebnis, hinweis, datei, scan_url)
  values (p_message_id, coalesce(p_teil, 1), p_ergebnis, p_hinweis, p_datei, p_url)
  on conflict (message_id, teil) do update set ergebnis = excluded.ergebnis, hinweis = excluded.hinweis
$$;

revoke all on function public.scan_anlegen(jsonb) from public, anon, authenticated;
revoke all on function public.scan_vermerken(text, int, text, text, text, text) from public, anon, authenticated;
revoke all on function privat.ma_finden(text) from public, anon, authenticated;
