-- Ausgefüllte Serviceauftrags-Formulare (SA…) vom Scanner: Auftrag suchen oder anlegen, Notizen dazuschreiben,
-- je Tag einen Nachweis „Vom Scan – bitte prüfen“ anlegen. Schon eingelesene Zettel werden als „doppelt“ vermerkt.
-- Nur für die geplante Aufgabe (nicht für angemeldete Benutzer aufrufbar).
alter table public.scan_eingang drop constraint if exists scan_eingang_ergebnis_check;
alter table public.scan_eingang add constraint scan_eingang_ergebnis_check
  check (ergebnis = any (array['angelegt','kein_nachweis','fehler','doppelt','auftrag']));
alter table public.scan_eingang add column if not exists serviceauftrag_id uuid references public.serviceauftraege(id) on delete set null;
create index if not exists scan_eingang_serviceauftrag_id_idx on public.scan_eingang (serviceauftrag_id);

create or replace function public.scan_serviceauftrag(p jsonb) returns jsonb
language plpgsql security definer set search_path to '' as $function$
declare
  v_msg text := p->>'message_id'; v_teil int := coalesce((p->>'teil')::int, 1);
  v_nr text := upper(regexp_replace(coalesce(p->>'nummer', ''), '\s', '', 'g'));
  v_admin uuid := 'b4734e8f-f096-42fc-abb2-599cd12c21ef';
  v_sa uuid; v_neu boolean := false; v_notiz text; v_tag jsonb; v_datum date; v_alt uuid; v_r jsonb;
  v_tage jsonb := coalesce(p->'tage', '[]'); v_plan jsonb := '[]'; v_neue int := 0; v_dopp int := 0; v_aus jsonb := '[]'; i int := 0;
begin
  if coalesce(v_msg, '') = '' then raise exception 'message_id fehlt'; end if;
  if v_nr !~ '^SA[0-9]{4,6}$' then raise exception 'Auftragsnummer nicht lesbar: „%“', p->>'nummer'; end if;
  if exists (select 1 from public.scan_eingang where message_id = v_msg and teil = v_teil) then
    return jsonb_build_object('bereits_vorhanden', true);
  end if;
  select id into v_sa from public.serviceauftraege where upper(regexp_replace(nummer, '\s', '', 'g')) = v_nr limit 1;

  -- Erst prüfen, was es schon gibt: gleicher Auftrag, gleicher Tag und ein gemeinsamer Mitarbeiter
  for v_tag in select * from jsonb_array_elements(v_tage) loop
    v_datum := nullif(v_tag->>'datum', '')::date;
    if v_datum is null then raise exception 'datum fehlt bei Tag %', v_tag; end if;
    select n.id into v_alt from public.nachweise n
     where n.datum = v_datum
       and (n.serviceauftrag_id = v_sa or upper(regexp_replace(coalesce(n.auftragsnummer, ''), '\s', '', 'g')) = v_nr)
       and exists (select 1 from jsonb_array_elements(coalesce(v_tag->'zeiten', '[]')) x
                    where n.erstellt_von = privat.ma_finden(x->>'name')
                       or exists (select 1 from public.zeiten z where z.nachweis_id = n.id
                                   and lower(trim(z.mitarbeiter_name)) = lower(trim(coalesce((select name from public.profiles where id = privat.ma_finden(x->>'name')), x->>'name')))))
     limit 1;
    v_plan := v_plan || jsonb_build_object('tag', v_tag, 'alt', v_alt);
    if v_alt is null then v_neue := v_neue + 1; else v_dopp := v_dopp + 1; end if;
  end loop;

  v_notiz := concat_ws(E'\n', 'Material: ' || nullif(p->>'material', ''), 'Arbeiten: ' || nullif(p->>'arbeiten', ''),
                       'Angekreuzt: ' || nullif(p->>'angekreuzt', ''), 'Vermerke: ' || nullif(p->>'vermerke', ''),
                       'Unsicher gelesen: ' || nullif((select string_agg(value, '; ') from jsonb_array_elements_text(coalesce(p->'unsicher', '[]'))), ''));

  -- Ganzer Zettel schon bekannt: nichts anlegen, nichts ändern
  if (v_dopp > 0 and v_neue = 0)
     or (jsonb_array_length(v_tage) = 0 and v_sa is not null and exists (select 1 from public.scan_eingang where serviceauftrag_id = v_sa and ergebnis in ('auftrag', 'angelegt'))) then
    insert into public.scan_eingang (message_id, teil, datei, scan_url, erhalten, ergebnis, hinweis, serviceauftrag_id)
      values (v_msg, v_teil, p->>'datei', p->>'scan_url', nullif(p->>'erhalten', '')::timestamptz, 'doppelt', 'Zettel zu ' || v_nr || ' wurde schon eingelesen', v_sa);
    return jsonb_build_object('doppelt', true, 'nummer', v_nr);
  end if;

  perform set_config('request.jwt.claims', json_build_object('sub', v_admin, 'role', 'authenticated')::text, true);
  v_notiz := concat_ws(E'\n', 'Vom Scan' || coalesce(' ' || to_char(nullif(p->>'erhalten', '')::timestamptz at time zone 'Europe/Vienna', 'DD.MM.YYYY'), '') || ' – bitte prüfen', nullif(v_notiz, ''), 'Original: ' || nullif(p->>'scan_url', ''));
  if v_sa is null then
    -- Ohne Monteur, damit ein schon erledigter Auftrag nicht in dessen App-Liste auftaucht
    insert into public.serviceauftraege (nummer, kunde, adresse, telefon, auftragstext, termin, status, bemerkung_intern, erstellt_von)
      values (v_nr, coalesce(nullif(p->>'kunde', ''), '(ohne Name)'), nullif(p->>'adresse', ''), nullif(p->>'telefon', ''), nullif(p->>'auftragstext', ''),
              (nullif(p->>'termin', '')::date)::timestamp at time zone 'Europe/Vienna', 'in_bearbeitung', v_notiz, v_admin)
      returning id into v_sa;
    v_neu := true;
  else
    update public.serviceauftraege set bemerkung_intern = concat_ws(E'\n\n', nullif(bemerkung_intern, ''), v_notiz) where id = v_sa;
  end if;

  for v_r in select * from jsonb_array_elements(v_plan) loop
    v_tag := v_r->'tag';
    if v_r->>'alt' is not null then
      insert into public.scan_eingang (message_id, teil, datei, scan_url, erhalten, ergebnis, hinweis, serviceauftrag_id)
        values (v_msg, v_teil + i, p->>'datei', p->>'scan_url', nullif(p->>'erhalten', '')::timestamptz, 'doppelt', v_nr || ' vom ' || (v_tag->>'datum') || ' gibt es schon', v_sa)
        on conflict (message_id, teil) do nothing;
    else
      v_aus := v_aus || public.scan_anlegen(jsonb_build_object('message_id', v_msg, 'teil', v_teil + i, 'datei', p->>'datei', 'scan_url', p->>'scan_url', 'erhalten', p->>'erhalten',
        'mitarbeiter', v_tag->'zeiten'->0->>'name', 'datum', v_tag->>'datum', 'auftraggeber', p->>'kunde', 'adresse', p->>'adresse', 'auftragsnr', v_nr,
        'leistung', p->>'arbeiten', 'beschreibung', case when nullif(p->>'material', '') is not null then 'Material: ' || (p->>'material') end,
        'zeiten', coalesce(v_tag->'zeiten', '[]'), 'unsicher', coalesce(p->'unsicher', '[]')));
      update public.scan_eingang set serviceauftrag_id = v_sa where message_id = v_msg and teil = v_teil + i;
    end if;
    i := i + 1;
  end loop;
  if i = 0 then
    insert into public.scan_eingang (message_id, teil, datei, scan_url, erhalten, ergebnis, hinweis, serviceauftrag_id)
      values (v_msg, v_teil, p->>'datei', p->>'scan_url', nullif(p->>'erhalten', '')::timestamptz, 'auftrag', 'Keine Montagezeiten am Zettel', v_sa);
  end if;
  return jsonb_build_object('nummer', v_nr, 'auftrag_neu', v_neu, 'nachweise', v_aus, 'doppelte_tage', v_dopp, 'naechster_teil', v_teil + greatest(i, 1));
end $function$;
revoke all on function public.scan_serviceauftrag(jsonb) from public, anon, authenticated;
