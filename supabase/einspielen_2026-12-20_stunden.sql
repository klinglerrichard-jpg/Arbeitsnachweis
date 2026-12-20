-- Einmal im Supabase SQL Editor ausführen (Stand 20.12.2026, abends): Stundenauswertung + Wochen-/Monatsübersicht

-- Stundenauswertung: Werkstatt, Abwesenheiten, Fortzahlung und Zulagen trägt ab jetzt das Büro im Portal ein
-- (vorher in der App unter „Sonstiges“). Ein Eintrag je Mitarbeiter, Tag und Art.

create table if not exists public.stunden_eintraege (
  id uuid primary key default gen_random_uuid(),
  mitarbeiter_id uuid not null references public.profiles(id) on delete cascade,
  tag date not null,
  art text not null check (art in ('werkstatt','krankenstand','urlaub','schule','feiertag','fortzahlung','zulage')),
  menge numeric(6,2) not null default 1,      -- Std. bei werkstatt/fortzahlung, Tage bei Abwesenheiten, Anzahl bei zulage
  bemerkung text,
  erstellt_von uuid default auth.uid() references public.profiles(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (mitarbeiter_id, tag, art)
);
create index if not exists stunden_eintraege_tag on public.stunden_eintraege (tag);

alter table public.stunden_eintraege enable row level security;
drop policy if exists "eigene oder Verwaltung lesen" on public.stunden_eintraege;
create policy "eigene oder Verwaltung lesen" on public.stunden_eintraege for select
  using ((mitarbeiter_id = (select auth.uid()) and (select privat.ist_aktiv())) or (select privat.ist_verwaltung()));
drop policy if exists "Verwaltung trägt ein" on public.stunden_eintraege;
create policy "Verwaltung trägt ein" on public.stunden_eintraege for insert with check ((select privat.ist_verwaltung()));
drop policy if exists "Verwaltung ändert" on public.stunden_eintraege;
create policy "Verwaltung ändert" on public.stunden_eintraege for update using ((select privat.ist_verwaltung())) with check ((select privat.ist_verwaltung()));
drop policy if exists "Verwaltung löscht" on public.stunden_eintraege;
create policy "Verwaltung löscht" on public.stunden_eintraege for delete using ((select privat.ist_verwaltung()));
grant select, insert, update, delete on public.stunden_eintraege to authenticated;

drop trigger if exists protokoll_stunden_eintraege on public.stunden_eintraege;
create trigger protokoll_stunden_eintraege after insert or update or delete on public.stunden_eintraege
  for each row execute function privat.protokolliere();

-- Wochen- und Monatsübersicht für die App: alle Stunden des angemeldeten Benutzers je Tag,
-- auch aus Nachweisen von Kollegen, in denen er namentlich eingetragen ist.
create or replace function public.meine_stunden(p_von date, p_bis date)
returns table(tag date, art text, menge numeric, info text)
language sql stable security definer set search_path = ''
as $$
  with ich as (
    select p.id, lower(trim(p.name)) as name from public.profiles p
    where p.id = auth.uid() and privat.ist_aktiv()
  ), nw as (
    select n.id, n.datum, n.erstellt_von, n.auftraggeber from public.nachweise n
    where n.datum between p_von and p_bis
  )
  select nw.datum, 'arbeitszeit', z.stunden, nw.auftraggeber
    from nw join public.zeiten z on z.nachweis_id = nw.id, ich
    where lower(trim(coalesce(z.mitarbeiter_name, ''))) = ich.name or (coalesce(trim(z.mitarbeiter_name), '') = '' and nw.erstellt_von = ich.id)
  union all
  select nw.datum, 'regie', r.stunden, nw.auftraggeber
    from nw join public.regiestunden r on r.nachweis_id = nw.id, ich
    where lower(trim(coalesce(r.mitarbeiter_name, ''))) = ich.name or (coalesce(trim(r.mitarbeiter_name), '') = '' and nw.erstellt_von = ich.id)
  union all
  select nw.datum, 'werkstatt', w.stunden, w.beschreibung
    from nw join public.werkstattstunden w on w.nachweis_id = nw.id, ich
    where lower(trim(coalesce(w.mitarbeiter_name, ''))) = ich.name or (coalesce(trim(w.mitarbeiter_name), '') = '' and nw.erstellt_von = ich.id)
  union all
  select coalesce(a.tag, n.datum), a.art, coalesce(a.menge, 1), null
    from public.abwesenheiten a join public.nachweise n on n.id = a.nachweis_id, ich
    where a.mitarbeiter_id = ich.id and coalesce(a.tag, n.datum) between p_von and p_bis
  union all
  select e.tag, e.art, e.menge, e.bemerkung
    from public.stunden_eintraege e, ich
    where e.mitarbeiter_id = ich.id and e.tag between p_von and p_bis
$$;
revoke all on function public.meine_stunden(date, date) from public, anon;
grant execute on function public.meine_stunden(date, date) to authenticated;
