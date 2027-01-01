-- Kontakte aus dem ERP (Kontakt.csv): nur Verwaltung und Administrator. Jeder Import ersetzt den ganzen Bestand.
create table public.kontakte (
  id bigint generated always as identity primary key,
  art text, kundennr text, personalnr text, fibu_nr text, lieferantennr text, name text not null, firma text, zahlungskondition text,
  angelegt_am text, angelegt_von text, strasse text, hausnummer text, plz text, ort text, land text, telefon text, fax text, email text,
  importiert_am timestamptz not null default now(), importiert_von uuid default auth.uid()
);
alter table public.kontakte enable row level security;
revoke all on public.kontakte from anon, authenticated;
grant select on public.kontakte to authenticated;
create policy "Büro liest Kontakte" on public.kontakte for select to authenticated using ((select privat.ist_verwaltung()));

create or replace function public.kontakte_import(p jsonb, p_trotzdem boolean default false) returns jsonb
language plpgsql security definer set search_path to '' as $f$
declare v_alt int; v_neu int := jsonb_array_length(p);
begin
  if not privat.ist_verwaltung() then raise exception 'Nur Verwaltung und Administratoren dürfen Kontakte importieren'; end if;
  if v_neu = 0 then raise exception 'Keine Kontakte in der Datei'; end if;
  lock table public.kontakte in exclusive mode;   -- zwei Importe nie gleichzeitig
  select count(*) into v_alt from public.kontakte;
  if not p_trotzdem and v_neu < v_alt * 0.8 then return jsonb_build_object('rueckfrage', true, 'alt', v_alt, 'neu', v_neu); end if;
  delete from public.kontakte where true;
  insert into public.kontakte (art, kundennr, personalnr, fibu_nr, lieferantennr, name, firma, zahlungskondition, angelegt_am, angelegt_von,
                               strasse, hausnummer, plz, ort, land, telefon, fax, email)
  select art, kundennr, personalnr, fibu_nr, lieferantennr, coalesce(name, firma, '(ohne Name)'), firma, zahlungskondition, angelegt_am, angelegt_von,
         strasse, hausnummer, plz, ort, land, telefon, fax, email
    from jsonb_to_recordset(p) as x(art text, kundennr text, personalnr text, fibu_nr text, lieferantennr text, name text, firma text, zahlungskondition text,
         angelegt_am text, angelegt_von text, strasse text, hausnummer text, plz text, ort text, land text, telefon text, fax text, email text);
  return jsonb_build_object('alt', v_alt, 'neu', v_neu);
end $f$;
revoke all on function public.kontakte_import(jsonb, boolean) from public, anon;
grant execute on function public.kontakte_import(jsonb, boolean) to authenticated;
