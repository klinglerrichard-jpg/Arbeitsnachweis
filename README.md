# Arbeitsnachweis

App und Verwaltungsportal für Arbeitsnachweise der Klingler Installationen GmbH.

- `docs/` – Verwaltungsportal (wird über GitHub Pages ausgeliefert)
- `supabase/functions/` – Server-Funktionen (Mitarbeiter anlegen, Passwort zurücksetzen)

Daten, Anmeldung und Rechte liegen in Supabase (Projekt „Arbeitsnachweis“, Region Frankfurt).
Der Schlüssel im Portal ist der öffentliche Projektschlüssel; der Zugriff auf Daten wird
in der Datenbank über Rollen geregelt (Anwender, Verwaltung, Administrator).
