-- Lohnvorbereitungsliste: manuelle Werte je Monat und Mitarbeiter (überschreiben die automatisch ermittelten)
create table if not exists public.lohn_vorbereitung (
  id uuid primary key default gen_random_uuid(),
  monat date not null,
  mitarbeiter_id uuid not null references public.profiles(id) on delete cascade,
  diaeten numeric(6,2), km_geld numeric(8,2), krankenstand text, sonstiges text,
  geaendert_von uuid default auth.uid() references public.profiles(id),
  updated_at timestamptz not null default now(),
  unique (monat, mitarbeiter_id)
);
alter table public.lohn_vorbereitung enable row level security;
create policy "Verwaltung liest" on public.lohn_vorbereitung for select using ((select privat.ist_verwaltung()));
create policy "Verwaltung schreibt" on public.lohn_vorbereitung for insert with check ((select privat.ist_verwaltung()));
create policy "Verwaltung ändert" on public.lohn_vorbereitung for update using ((select privat.ist_verwaltung())) with check ((select privat.ist_verwaltung()));
create policy "Verwaltung löscht" on public.lohn_vorbereitung for delete using ((select privat.ist_verwaltung()));
grant select, insert, update, delete on public.lohn_vorbereitung to authenticated;
create trigger protokoll_lohn_vorbereitung after insert or update or delete on public.lohn_vorbereitung for each row execute function privat.protokolliere();
