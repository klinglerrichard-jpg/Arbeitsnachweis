# App

- `basis.html` – die bisherige Arbeitsnachweis-App (Formular, PDF, Fotos)
- `zusatz.css`, `zusatz.html`, `zusatz.js` – Anmeldung, „An Büro senden“, Warteschlange ohne Netz, Meine Nachweise, Konto
- `supabase.min.js` – Supabase-Client 2.45.4, gebündelt (offline verfügbar)
- `bauen.py` – setzt daraus `index.html` zusammen: `python3 app/bauen.py`

`index.html` wird von GitHub Actions in die Android-App gepackt (`android/`).
