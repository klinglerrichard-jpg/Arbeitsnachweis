-- Einmal im Supabase SQL Editor ausführen: keine Doppelbuchung im selben Zeitfenster

-- Keine Doppelbuchung: Ein Mitarbeiter darf nicht zweimal im selben Zeitfenster eingetragen sein
-- (über alle Nachweise, auch Nachweise von Kollegen; gilt für App und Portal).
-- Prüft nur neu gespeicherte Zeilen – bestehende Altdaten bleiben unberührt.

create or replace function privat.zeit_doppelbuchung()
returns trigger language plpgsql security definer set search_path = '' as $function$
declare
  v_datum date; v_von timestamp; v_bis timestamp; k record;
begin
  if new.beginn is null or new.ende is null or coalesce(trim(new.mitarbeiter_name), '') = '' then return null; end if;
  select n.datum into v_datum from public.nachweise n where n.id = new.nachweis_id;
  if v_datum is null then return null; end if;
  v_von := v_datum + new.beginn;
  v_bis := v_datum + new.ende;
  if v_bis <= v_von then v_bis := v_bis + interval '1 day'; end if;   -- über Mitternacht

  select z.beginn, z.ende, n.datum, coalesce(nullif(n.auftraggeber, ''), 'ohne Auftraggeber') as auftraggeber
    into k
    from public.zeiten z join public.nachweise n on n.id = z.nachweis_id
   where z.id <> new.id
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
end $function$;

drop trigger if exists zeiten_keine_doppelbuchung on public.zeiten;
create trigger zeiten_keine_doppelbuchung after insert or update of beginn, ende, mitarbeiter_name, nachweis_id on public.zeiten
  for each row execute function privat.zeit_doppelbuchung();
