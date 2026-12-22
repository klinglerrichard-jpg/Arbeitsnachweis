-- KM-Geld (Dienstfahrten mit Privat-PKW), gepflegt im Portal von Verwaltung/Admin
create table if not exists public.km_geld (
  id uuid primary key default gen_random_uuid(),
  mitarbeiter_id uuid not null references public.profiles(id) on delete cascade,
  datum date not null,
  von_ort text,
  nach_ort text,
  zweck text,
  km numeric(8,1) not null check (km > 0 and km <= 5000),
  mitfahrer int not null default 0 check (mitfahrer between 0 and 8),
  satz numeric(6,2) not null default 0.50 check (satz >= 0 and satz <= 5),
  satz_mitfahrer numeric(6,2) not null default 0.15 check (satz_mitfahrer >= 0 and satz_mitfahrer <= 5),
  betrag numeric(10,2) generated always as (round(km * (satz + mitfahrer * satz_mitfahrer), 2)) stored,
  erstellt_von uuid default auth.uid(),
  created_at timestamptz not null default now()
);
create index if not exists km_geld_ma_datum on public.km_geld (mitarbeiter_id, datum);
alter table public.km_geld enable row level security;
drop policy if exists "Verwaltung verwaltet KM-Geld" on public.km_geld;
create policy "Verwaltung verwaltet KM-Geld" on public.km_geld for all to authenticated
  using (privat.ist_verwaltung()) with check (privat.ist_verwaltung());
drop policy if exists "Mitarbeiter sieht eigenes KM-Geld" on public.km_geld;
create policy "Mitarbeiter sieht eigenes KM-Geld" on public.km_geld for select to authenticated
  using (mitarbeiter_id = auth.uid() and privat.ist_aktiv());
grant select, insert, update, delete on public.km_geld to authenticated;
