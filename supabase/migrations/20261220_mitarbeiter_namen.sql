-- Namensliste der aktiven Mitarbeiter für die App (Auswahl „Weitere Mitarbeiter“ bei den Arbeitszeiten).
-- Gibt nur die Namen zurück, keine E-Mail oder Rolle; nur für angemeldete, aktive Benutzer.
create or replace function public.mitarbeiter_namen()
returns table(name text)
language sql
stable
security definer
set search_path = ''
as $$
  select p.name from public.profiles p
  where p.aktiv and coalesce(p.name, '') <> '' and privat.ist_aktiv()
  order by p.name
$$;
revoke all on function public.mitarbeiter_namen() from public, anon;
grant execute on function public.mitarbeiter_namen() to authenticated;
