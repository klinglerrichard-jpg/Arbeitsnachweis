-- Büro ändert einen Scan-Entwurf im Portal: App-Entwurf (daten) aus den Tabellen neu aufbauen,
-- damit der Mitarbeiter beim "Prüfen" in der App die geänderten Werte sieht.
create or replace function privat.scan_entwurf_auffrischen(v_id uuid, v_zugeordnet boolean default false) returns void
language plpgsql security definer set search_path to '' as $$
declare n record; v_zeit jsonb; v_regie jsonb; v_ws jsonb; v_abw jsonb; v_unsicher jsonb;
begin
  if not privat.ist_verwaltung() then raise exception 'Nur Verwaltung und Administratoren'; end if;
  select * into n from public.nachweise where id = v_id;
  if not found or n.status <> 'scan' then return; end if;
  select coalesce(jsonb_agg(x order by o), '[]') into v_zeit from (
    select row_number() over (order by z.beginn nulls last, z.id) o,
      case when z.beginn is null and z.ende is null and coalesce(z.stunden,0) > 0
        then jsonb_build_object('beginn','07:00','ende',to_char(time '07:00' + make_interval(mins => round(z.stunden*60)::int),'HH24:MI'),'pause','','name',coalesce(z.mitarbeiter_name,''))
        else jsonb_build_object('beginn',coalesce(to_char(z.beginn,'HH24:MI'),''),'ende',coalesce(to_char(z.ende,'HH24:MI'),''),
               'pause',case when coalesce(z.pause_min,0) > 0 then z.pause_min::text else '' end,'name',coalesce(z.mitarbeiter_name,'')) end x
    from public.zeiten z where z.nachweis_id = v_id) q where o <= 8;
  select coalesce(jsonb_agg(x order by o), '[]') into v_regie from (
    select row_number() over (order by r.id) o,
      jsonb_build_object('std', coalesce(replace(trim(trailing '.' from trim(trailing '0' from r.stunden::text)),'.',','),''), 'name', coalesce(r.mitarbeiter_name,'')) x
    from public.regiestunden r where r.nachweis_id = v_id) q where o <= 5;
  select coalesce(jsonb_agg(jsonb_build_object('beginn',coalesce(to_char(w.beginn,'HH24:MI'),''),'ende',coalesce(to_char(w.ende,'HH24:MI'),''),
           'name',coalesce(w.mitarbeiter_name,''),'desc',coalesce(w.beschreibung,'')) order by w.beginn nulls last, w.id), '[]') into v_ws
    from public.werkstattstunden w where w.nachweis_id = v_id;
  select coalesce(jsonb_object_agg(k, v), '{}') into v_abw from (
    select 'abw'||s.k||'An' k, to_jsonb(true) v from (values ('urlaub','Url'),('krankenstand','Kr'),('schule','Sc')) s(art,k)
      join public.abwesenheiten a on a.nachweis_id = v_id and a.art = s.art group by s.k
    union all select 'abw'||s.k||'Von', to_jsonb(min(coalesce(a.tag, n.datum))::text) from (values ('urlaub','Url'),('krankenstand','Kr'),('schule','Sc')) s(art,k)
      join public.abwesenheiten a on a.nachweis_id = v_id and a.art = s.art group by s.k
    union all select 'abw'||s.k||'Bis', to_jsonb(max(coalesce(a.tag, n.datum))::text) from (values ('urlaub','Url'),('krankenstand','Kr'),('schule','Sc')) s(art,k)
      join public.abwesenheiten a on a.nachweis_id = v_id and a.art = s.art group by s.k
    union all select 'abwFeiertag', to_jsonb(true) where exists (select 1 from public.abwesenheiten a where a.nachweis_id = v_id and a.art = 'feiertag')
    union all select 'abwFortz', to_jsonb(true) where exists (select 1 from public.abwesenheiten a where a.nachweis_id = v_id and a.art = 'fortzahlung')
    union all select 'abwFortzStd', to_jsonb(replace(trim(trailing '.' from trim(trailing '0' from max(a.menge)::text)),'.',','))
      from public.abwesenheiten a where a.nachweis_id = v_id and a.art = 'fortzahlung' having count(*) > 0
  ) q;
  -- Hinweis "nur Stunden" nur behalten, solange noch Zeilen ohne Uhrzeit da sind
  v_unsicher := coalesce(n.daten #> '{scan,unsicher}', '[]');
  if not exists (select 1 from public.zeiten z where z.nachweis_id = v_id and z.beginn is null and z.ende is null and coalesce(z.stunden,0) > 0) then
    select coalesce(jsonb_agg(e), '[]') into v_unsicher from jsonb_array_elements(v_unsicher) e where e #>> '{}' not like 'Auf dem Zettel stehen nur Stunden%';
  end if;
  update public.nachweise set daten = coalesce(daten,'{}'::jsonb)
      || jsonb_build_object(
        'header', coalesce(daten->'header','{}'::jsonb) || jsonb_build_object('auftraggeber', coalesce(n.auftraggeber,''), 'datum', n.datum::text,
           'adresse', coalesce(n.baustelle,''), 'auftragsnr', coalesce(n.auftragsnummer,''), 'leistung', coalesce(n.leistung,''),
           'sigName', coalesce(n.unterschrift_name,''), 'geschoss', '', 'raum', ''),
        'zeit', v_zeit, 'regie', v_regie, 'ws', v_ws, 'abwNeu', v_abw,
        'scan', coalesce(daten->'scan','{}'::jsonb) || jsonb_build_object('unsicher', v_unsicher, 'zuordnung', case when v_zugeordnet then false else coalesce((daten #>> '{scan,zuordnung}')::boolean, false) end, 'buero_geaendert_am', now(),
           'buero_geaendert_von', (select name from public.profiles where id = auth.uid())))
   where id = v_id;
end $$;
revoke all on function privat.scan_entwurf_auffrischen(uuid, boolean) from public, anon;
grant execute on function privat.scan_entwurf_auffrischen(uuid, boolean) to authenticated;

CREATE OR REPLACE FUNCTION public.nachweis_bearbeiten(p jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare v_id uuid := (p->>'id')::uuid; v_ma uuid; v_alt uuid; r jsonb;
begin
  if not privat.ist_verwaltung() then raise exception 'Nur Verwaltung und Administratoren dürfen Nachweise bearbeiten'; end if;
  if (p->>'datum') is null then raise exception 'Datum ist Pflicht'; end if;
  select coalesce(nullif(p->>'erstellt_von','')::uuid, erstellt_von), erstellt_von into v_ma, v_alt from public.nachweise where id = v_id;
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
  -- Scan-Entwurf: App-Formular (daten) an die Büro-Änderung anpassen
  if (select status from public.nachweise where id = v_id) = 'scan' then perform privat.scan_entwurf_auffrischen(v_id, v_ma is distinct from v_alt); end if;
  return jsonb_build_object('id', v_id);
end $function$;

