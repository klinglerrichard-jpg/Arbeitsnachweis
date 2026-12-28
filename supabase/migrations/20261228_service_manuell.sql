-- Serviceauftrag, den ein Monteur in der App ohne vorhandenen Auftrag (manuell) erfasst:
-- wird beim Einreichen als Serviceauftrag angelegt (oder per Auftragsnummer gefunden) und verknüpft.
create or replace function privat.sa_vom_monteur(p jsonb)
returns uuid
language plpgsql
security definer
set search_path to ''
as $$
declare v_id uuid; v_nr text := nullif(trim(coalesce(p->>'auftragsnummer', '')), '');
begin
  if auth.uid() is null or not privat.ist_aktiv() then return null; end if;
  if v_nr is not null then
    select id into v_id from public.serviceauftraege where lower(nummer) = lower(v_nr) limit 1;
    if v_id is not null then return v_id; end if;
  end if;
  insert into public.serviceauftraege (nummer, kunde, adresse, auftragstext, termin, status, monteur_id, erstellt_von, bemerkung_intern)
  values (coalesce(v_nr, 'SA-' || to_char(now(), 'YYYY') || '-' || lpad(nextval('public.serviceauftrag_nr')::text, 4, '0')),
          coalesce(nullif(trim(p->>'auftraggeber'), ''), '(ohne Name)'), nullif(trim(p->>'baustelle'), ''), nullif(trim(p->>'leistung'), ''),
          nullif(p->>'datum', '')::date, 'in_bearbeitung', auth.uid(), auth.uid(), 'Vom Monteur in der App angelegt – bitte prüfen')
  returning id into v_id;
  return v_id;
end $$;
revoke all on function privat.sa_vom_monteur(jsonb) from public;
grant execute on function privat.sa_vom_monteur(jsonb) to authenticated;

CREATE OR REPLACE FUNCTION public.nachweis_einreichen(p jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare
  v_id uuid; v_status text; v_created timestamptz; v_bearb timestamptz;
  v_client text := p->>'client_id'; v_neu boolean := true; r jsonb; v_sa uuid; v_ba uuid; v_nachtrag boolean := false; v_sa_alt uuid;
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
  select id, status, created_at, bearbeitet_am, serviceauftrag_id into v_id, v_status, v_created, v_bearb, v_sa_alt from public.nachweise where client_id = v_client;
  -- In der App als Serviceauftrag erfasst, aber kein vorhandener Auftrag gewählt: Serviceauftrag anlegen bzw. per Nummer finden
  if v_sa is null and v_ba is null and v_sa_alt is null and p->>'art' = 'service'
     and (v_id is null or v_status in ('korrektur', 'scan') or coalesce((p->>'nachtrag')::boolean, false)) then
    v_sa := privat.sa_vom_monteur(p);
  end if;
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
