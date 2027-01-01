-- Kontakte im Portal anlegen und löschen (Verwaltung und Administrator).
-- Eigene Kontakte (quelle = manuell) überstehen den Import, gelöschte ERP-Kontakte kommen nicht zurück.
alter table public.kontakte add column quelle text not null default 'erp' check (quelle in ('erp', 'manuell'));
create sequence public.kontakt_nr;
revoke all on sequence public.kontakt_nr from anon, authenticated;

create table public.kontakte_geloescht (
  schluessel text primary key, inhalt jsonb not null, geloescht_am timestamptz not null default now(), geloescht_von uuid default auth.uid()
);
alter table public.kontakte_geloescht enable row level security;
revoke all on public.kontakte_geloescht from anon, authenticated;

create function privat.kontakt_schluessel(k public.kontakte) returns text language sql immutable set search_path to '' as $f$
  select concat_ws('|', coalesce(k.kundennr, ''), coalesce(k.lieferantennr, ''), coalesce(k.personalnr, ''), k.name, coalesce(k.angelegt_am, ''))
$f$;
-- „Thaler, Josef“ = „Josef Thaler“
create function privat.name_norm(t text) returns text language sql immutable set search_path to '' as $f$
  select string_agg(w, ' ' order by w) from regexp_split_to_table(lower(coalesce(t, '')), '[^a-z0-9äöüß]+') w where w <> ''
$f$;

-- Belege zu einem Kontakt: über die Kundennummer, bei Belegen ohne Kundennummer über den Namen
create function public.kontakt_verwendung(p_id bigint) returns table (art text, id uuid, nummer text, kunde text, datum date)
language sql stable security definer set search_path to '' as $f$
  with k as (select nullif(kundennr, '') nr, array_remove(array[privat.name_norm(name), privat.name_norm(firma)], null) namen
               from public.kontakte where kontakte.id = p_id and privat.ist_verwaltung()),
  b as (
    select 'nachweis' art, n.id, n.auftragsnummer nummer, n.auftraggeber kunde, n.datum, nullif(n.kundennr, '') nr from public.nachweise n
    union all
    select 'service', s.id, s.nummer, s.kunde, coalesce(s.termin, s.created_at)::date, substring(s.bemerkung_intern from 'Kunden-Nr\. ([^[:space:]·]+)') from public.serviceauftraege s
    union all
    select 'baustelle', a.id, a.nummer, a.auftraggeber, a.created_at::date, null from public.baustellen_auftraege a)
  select b.art, b.id, b.nummer, b.kunde, b.datum from b, k
   where b.nr = k.nr or (b.nr is null and privat.name_norm(b.kunde) = any(k.namen))
   order by b.datum desc
$f$;

create function public.kontakt_speichern(p jsonb) returns bigint
language plpgsql security definer set search_path to '' as $f$
declare v_id bigint := nullif(p->>'id', '')::bigint; v_nr text := nullif(trim(p->>'kundennr'), ''); v_name text := nullif(trim(p->>'name'), '');
begin
  if not privat.ist_verwaltung() then raise exception 'Nur Verwaltung und Administratoren dürfen Kontakte anlegen'; end if;
  if v_name is null then raise exception 'Der Name ist Pflicht'; end if;
  lock table public.kontakte in share row exclusive mode;
  if v_id is null then
    if v_nr is null then v_nr := 'M-' || lpad(nextval('public.kontakt_nr')::text, 4, '0'); end if;
    if v_nr ~ '[[:space:]·]' then raise exception 'Die Kundennummer darf keine Leerzeichen enthalten'; end if;
    if exists (select 1 from public.kontakte where kundennr = v_nr) then raise exception 'Die Kundennummer % gibt es schon', v_nr; end if;
    insert into public.kontakte (quelle, kundennr, name, angelegt_am, angelegt_von)
      values ('manuell', v_nr, v_name, to_char(now() at time zone 'Europe/Vienna', 'DD.MM.YYYY HH24:MI:SS'), (select name from public.profiles where id = auth.uid()))
      returning id into v_id;
  end if;
  update public.kontakte set name = v_name, firma = nullif(trim(p->>'firma'), ''), strasse = nullif(trim(p->>'strasse'), ''), hausnummer = nullif(trim(p->>'hausnummer'), ''),
         plz = nullif(trim(p->>'plz'), ''), ort = nullif(trim(p->>'ort'), ''), land = nullif(trim(p->>'land'), ''), telefon = nullif(trim(p->>'telefon'), ''), email = nullif(trim(p->>'email'), '')
   where id = v_id and quelle = 'manuell';
  if not found then raise exception 'Kontakt nicht gefunden. Kontakte aus dem ERP bitte im ERP ändern.'; end if;
  return v_id;
end $f$;

create function public.kontakt_loeschen(p_id bigint) returns void
language plpgsql security definer set search_path to '' as $f$
declare k public.kontakte; v_anz int;
begin
  if not privat.ist_verwaltung() then raise exception 'Nur Verwaltung und Administratoren dürfen Kontakte löschen'; end if;
  lock table public.kontakte in share row exclusive mode;
  select * into k from public.kontakte where id = p_id;
  if not found then raise exception 'Kontakt nicht gefunden – bitte die Seite neu laden'; end if;
  select count(*) into v_anz from public.kontakt_verwendung(p_id);
  if v_anz > 0 then raise exception 'Der Kontakt wird in % Beleg(en) verwendet und kann nicht gelöscht werden', v_anz; end if;
  insert into public.kontakte_geloescht (schluessel, inhalt) values (privat.kontakt_schluessel(k), to_jsonb(k))
    on conflict (schluessel) do update set inhalt = excluded.inhalt, geloescht_am = now(), geloescht_von = auth.uid();
  delete from public.kontakte where id = p_id;
end $f$;

create or replace function public.kontakte_import(p jsonb, p_trotzdem boolean default false) returns jsonb
language plpgsql security definer set search_path to '' as $f$
declare v_alt int; v_neu int := jsonb_array_length(p); v_weg int;
begin
  if not privat.ist_verwaltung() then raise exception 'Nur Verwaltung und Administratoren dürfen Kontakte importieren'; end if;
  if v_neu = 0 then raise exception 'Keine Kontakte in der Datei'; end if;
  lock table public.kontakte in exclusive mode;   -- zwei Importe nie gleichzeitig
  select count(*) into v_alt from public.kontakte where quelle = 'erp';
  if not p_trotzdem and v_neu < v_alt * 0.8 then return jsonb_build_object('rueckfrage', true, 'alt', v_alt, 'neu', v_neu); end if;
  delete from public.kontakte where quelle = 'erp';
  insert into public.kontakte (art, kundennr, personalnr, fibu_nr, lieferantennr, name, firma, zahlungskondition, angelegt_am, angelegt_von,
                               strasse, hausnummer, plz, ort, land, telefon, fax, email)
  select art, kundennr, personalnr, fibu_nr, lieferantennr, coalesce(name, firma, '(ohne Name)'), firma, zahlungskondition, angelegt_am, angelegt_von,
         strasse, hausnummer, plz, ort, land, telefon, fax, email
    from jsonb_to_recordset(p) as x(art text, kundennr text, personalnr text, fibu_nr text, lieferantennr text, name text, firma text, zahlungskondition text,
         angelegt_am text, angelegt_von text, strasse text, hausnummer text, plz text, ort text, land text, telefon text, fax text, email text);
  -- im Portal gelöschte nicht wieder aufnehmen
  delete from public.kontakte k using public.kontakte_geloescht g where k.quelle = 'erp' and g.schluessel = privat.kontakt_schluessel(k);
  get diagnostics v_weg = row_count;
  -- eigener Kontakt mit derselben Kundennummer: das ERP gilt
  delete from public.kontakte m where m.quelle = 'manuell' and exists (select 1 from public.kontakte e where e.quelle = 'erp' and e.kundennr = m.kundennr);
  return jsonb_build_object('alt', v_alt, 'neu', v_neu - v_weg, 'geloescht', v_weg);
end $f$;

revoke all on function public.kontakt_verwendung(bigint), public.kontakt_speichern(jsonb), public.kontakt_loeschen(bigint) from public, anon;
grant execute on function public.kontakt_verwendung(bigint), public.kontakt_speichern(jsonb), public.kontakt_loeschen(bigint) to authenticated;
revoke all on function privat.kontakt_schluessel(public.kontakte), privat.name_norm(text) from public, anon;
