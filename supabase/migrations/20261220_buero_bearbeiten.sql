-- Arbeitsnachweis: Verwaltung und Administrator bearbeiten Nachweise vollständig
-- Einfügen in Supabase > SQL Editor > "New query" > Run

alter table public.nachweise add column if not exists bearbeitet_am timestamptz, add column if not exists bearbeitet_von uuid references public.profiles(id);
create index if not exists nachweise_bearbeitet_von_idx on public.nachweise (bearbeitet_von);

drop trigger if exists protokoll_zeiten on public.zeiten;
create trigger protokoll_zeiten after insert or update or delete on public.zeiten for each row execute function privat.protokolliere();
drop trigger if exists protokoll_regiestunden on public.regiestunden;
create trigger protokoll_regiestunden after insert or update or delete on public.regiestunden for each row execute function privat.protokolliere();
drop trigger if exists protokoll_werkstattstunden on public.werkstattstunden;
create trigger protokoll_werkstattstunden after insert or update or delete on public.werkstattstunden for each row execute function privat.protokolliere();
drop trigger if exists protokoll_fotos on public.fotos;
create trigger protokoll_fotos after insert or update or delete on public.fotos for each row execute function privat.protokolliere();

drop policy if exists "Büro lädt Dateien hoch" on storage.objects;
create policy "Büro lädt Dateien hoch" on storage.objects for insert to authenticated
  with check (bucket_id = 'nachweise' and (select privat.ist_verwaltung()));

create or replace function public.nachweis_bearbeiten(p jsonb) returns jsonb
language plpgsql security invoker set search_path = '' as $$
declare v_id uuid := (p->>'id')::uuid; v_ma uuid; r jsonb;
begin
  if not privat.ist_verwaltung() then raise exception 'Nur Verwaltung und Administratoren dürfen Nachweise bearbeiten'; end if;
  if (p->>'datum') is null then raise exception 'Datum ist Pflicht'; end if;
  select coalesce(nullif(p->>'erstellt_von','')::uuid, erstellt_von) into v_ma from public.nachweise where id = v_id;
  if v_ma is null then raise exception 'Nachweis nicht gefunden'; end if;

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

-- Testdaten von den Probeläufen entfernen
delete from public.nachweise where client_id in ('sa-test-1','sa-test-2');
delete from public.serviceauftraege where kunde = 'Testkunde SA';
delete from auth.users where email in ('test.sa.a@example.invalid','test.sa.b@example.invalid');

do $$ begin
  if not exists (select 1 from public.serviceauftraege where nummer like 'SA-____-____') then
    alter sequence public.serviceauftrag_nr restart with 1;
  end if;
end $$;

select 'fertig' as ergebnis;
