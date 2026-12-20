-- Einmal im Supabase SQL Editor ausführen: Monteure dürfen eigene offene Nachweise löschen

-- Monteure dürfen eigene Nachweise löschen, solange sie sie auch ändern dürften:
-- „Zur Korrektur“ oder bis 9:00 Uhr am Tag nach dem Einreichen (nicht freigegeben, nicht vom Büro bearbeitet).
-- Zeiten, Regie, Werkstatt, Fotos-Einträge und Fassungen werden mitgelöscht; das Protokoll behält den Vorgang.
drop policy if exists "Ersteller löscht offene Nachweise" on public.nachweise;
create policy "Ersteller löscht offene Nachweise" on public.nachweise for delete
  using (erstellt_von = (select auth.uid()) and (select privat.ist_aktiv()) and privat.nachweis_offen(status, created_at, bearbeitet_am));
