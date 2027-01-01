-- Belegnummer für neue Serviceaufträge: SA12504, SA12505, … (Portal und Handy). Schon verwendete Nummern werden übersprungen.
alter sequence public.serviceauftrag_nr restart with 12504;
alter table public.serviceauftraege alter column nummer drop default;
alter table public.serviceauftraege add column nummer_portal boolean not null default false;   -- Nummer hier vergeben, nicht aus dem ERP

create function privat.sa_nummer_vergeben() returns trigger
language plpgsql security definer set search_path to '' as $f$
declare v_nr text;
begin
  new.nummer_portal := false;
  if nullif(trim(new.nummer), '') is not null then return new; end if;
  loop
    v_nr := 'SA' || nextval('public.serviceauftrag_nr');
    exit when not exists (select 1 from public.serviceauftraege where upper(replace(nummer, ' ', '')) = v_nr)
          and not exists (select 1 from public.nachweise where upper(replace(auftragsnummer, ' ', '')) = v_nr)
          and not exists (select 1 from public.protokoll where tabelle = 'serviceauftraege' and aktion = 'DELETE' and upper(replace(vorher->>'nummer', ' ', '')) = v_nr);
  end loop;
  new.nummer := v_nr; new.nummer_portal := true;
  return new;
end $f$;
create trigger serviceauftrag_nummer before insert on public.serviceauftraege for each row execute function privat.sa_nummer_vergeben();

-- Nachweis zu einem Serviceauftrag trägt immer dessen Belegnummer
create function privat.nachweis_sa_nummer() returns trigger
language plpgsql security definer set search_path to '' as $f$
begin
  if new.serviceauftrag_id is not null then
    if tg_op = 'INSERT' or new.serviceauftrag_id is distinct from old.serviceauftrag_id or nullif(trim(new.auftragsnummer), '') is null then
      new.auftragsnummer := coalesce((select nummer from public.serviceauftraege where id = new.serviceauftrag_id), new.auftragsnummer);
    end if;
  end if;
  return new;
end $f$;
create trigger nachweis_sa_nummer before insert or update on public.nachweise for each row execute function privat.nachweis_sa_nummer();

-- Vom Monteur ohne vorhandenen Auftrag erfasst: neue Belegnummer. Eine eingetippte Nummer gilt nur, wenn es den Auftrag gibt
-- oder sie aus der alten Nummernreihe stammt (unter SA12504); sonst steht sie in der internen Bemerkung.
create or replace function privat.sa_vom_monteur(p jsonb) returns uuid
language plpgsql security definer set search_path to '' as $f$
declare v_id uuid; v_ein text := nullif(trim(coalesce(p->>'auftragsnummer', '')), ''); v_nr text := upper(regexp_replace(coalesce(p->>'auftragsnummer', ''), '\s', '', 'g'));
begin
  if auth.uid() is null or not privat.ist_aktiv() then return null; end if;
  if v_nr <> '' then
    select id into v_id from public.serviceauftraege where upper(regexp_replace(nummer, '\s', '', 'g')) = v_nr limit 1;
    if v_id is not null then return v_id; end if;
  end if;
  if v_nr !~ '^SA[0-9]{5}$' or substr(v_nr, 3)::int >= 12504 then v_nr := null; end if;
  insert into public.serviceauftraege (nummer, kunde, adresse, auftragstext, termin, status, monteur_id, erstellt_von, bemerkung_intern)
  values (v_nr, coalesce(nullif(trim(p->>'auftraggeber'), ''), '(ohne Name)'), nullif(trim(p->>'baustelle'), ''), nullif(trim(p->>'leistung'), ''),
          nullif(p->>'datum', '')::date, 'in_bearbeitung', auth.uid(), auth.uid(),
          'Vom Monteur in der App angelegt – bitte prüfen' || case when v_nr is null and v_ein is not null then ' · Vom Monteur eingetragene Nummer: ' || v_ein else '' end)
  returning id into v_id;
  return v_id;
end $f$;
