-- Baustellenliste aus dem ERP (Ordner „Export Auftragsdaten Baustellen“): Auswahl beim Schreiben von Arbeitsnachweisen.
-- Beträge (Netto, Aufschlag) werden bewusst nicht gespeichert.
create table if not exists public.baustellen (
  id uuid primary key default gen_random_uuid(),
  nummer text not null unique,
  kunde text not null,
  betreff text,
  adresse text,
  status text,
  abgeschlossen boolean not null default false,
  sachbearbeiter text,
  belegdatum date,
  aktualisiert_am timestamptz not null default now()
);
alter table public.baustellen enable row level security;
revoke all on public.baustellen from anon, authenticated;
grant select, insert, update, delete on public.baustellen to authenticated;
drop policy if exists "Büro alle, Monteur offene lesen" on public.baustellen;
create policy "Büro alle, Monteur offene lesen" on public.baustellen for select to authenticated
  using ((select privat.ist_verwaltung()) or (not abgeschlossen and (select privat.ist_aktiv())));
drop policy if exists "Büro legt an" on public.baustellen;
create policy "Büro legt an" on public.baustellen for insert to authenticated with check ((select privat.ist_verwaltung()));
drop policy if exists "Büro ändert" on public.baustellen;
create policy "Büro ändert" on public.baustellen for update to authenticated
  using ((select privat.ist_verwaltung())) with check ((select privat.ist_verwaltung()));
drop policy if exists "Admin löscht" on public.baustellen;
create policy "Admin löscht" on public.baustellen for delete to authenticated using ((select privat.ist_admin()));
