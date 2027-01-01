-- Arbeitsnachweis mit einem Kontakt verknüpfen. Bewusst über die Kundennummer und ohne Fremdschlüssel:
-- Jeder Import ersetzt alle Kontakte, die Kundennummer bleibt gleich.
alter table public.nachweise add column if not exists kundennr text;
