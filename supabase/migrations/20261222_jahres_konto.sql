-- Jahreszusammenstellung: Urlaubskonto und Sollstunden je Mitarbeiter und Jahr (nur Administrator)
create table if not exists public.jahres_konto (
  jahr int not null check (jahr between 2000 and 2100),
  mitarbeiter_id uuid not null references public.profiles(id) on delete cascade,
  urlaub_vorjahr numeric(6,2), urlaub_anspruch numeric(6,2), std_mo_do numeric(5,2), std_fr numeric(5,2),
  bemerkung text, updated_at timestamptz not null default now(),
  primary key (jahr, mitarbeiter_id)
);
alter table public.jahres_konto enable row level security;
create policy "Admin liest Jahreskonto" on public.jahres_konto for select to authenticated using ((select privat.ist_admin()));
create policy "Admin schreibt Jahreskonto" on public.jahres_konto for insert to authenticated with check ((select privat.ist_admin()));
create policy "Admin ändert Jahreskonto" on public.jahres_konto for update to authenticated using ((select privat.ist_admin())) with check ((select privat.ist_admin()));
create policy "Admin löscht Jahreskonto" on public.jahres_konto for delete to authenticated using ((select privat.ist_admin()));
grant select, insert, update, delete on public.jahres_konto to authenticated;
