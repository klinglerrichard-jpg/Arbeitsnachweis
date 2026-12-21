-- Personalnummer je Mitarbeiter (vom Administrator im Portal gepflegt), eindeutig wenn vergeben.
alter table public.profiles add column if not exists personalnummer text;
create unique index if not exists profiles_personalnummer_eindeutig on public.profiles (personalnummer) where personalnummer is not null and personalnummer <> '';
