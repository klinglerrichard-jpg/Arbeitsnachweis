# Arbeitsnachweis

App und Verwaltungsportal für Arbeitsnachweise der Klingler Installationen GmbH.

- `docs/` – Verwaltungsportal (wird über GitHub Pages ausgeliefert)
- `supabase/functions/` – Server-Funktionen (Mitarbeiter anlegen, Passwort zurücksetzen)

Daten, Anmeldung und Rechte liegen in Supabase (Projekt „Arbeitsnachweis“, Region Frankfurt).
Der Schlüssel im Portal ist der öffentliche Projektschlüssel; der Zugriff auf Daten wird
in der Datenbank über Rollen geregelt (Anwender, Verwaltung, Administrator).

## Baustellenliste aus dem ERP

Das Portal liest CSV/Excel aus dem Ordner „Export Auftragsdaten Baustellen“ (je PC einmal verbinden) in die Tabelle `baustellen` ein: beim Öffnen, danach stündlich, solange das Portal offen ist. Portal und App bieten die offenen Baustellen beim Schreiben eines Nachweises an. Datenbank: `supabase/migrations/20261226_baustellen.sql`. Beträge werden nicht übernommen.
