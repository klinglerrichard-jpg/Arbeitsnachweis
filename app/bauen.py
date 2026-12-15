"""Baut app/index.html aus der Basis-App (basis.html) und den Zusätzen für die zentrale Ablage."""
import sys, os
d = os.path.dirname(os.path.abspath(__file__))
r = lambda f: open(os.path.join(d, f), encoding='utf-8').read()
s, css, html, js, sbjs = r('basis.html'), r('zusatz.css'), r('zusatz.html'), r('zusatz.js'), r('supabase.min.js')
def rep(a, b):
    global s
    if s.count(a) != 1: sys.exit("Stelle nicht eindeutig: " + a[:70])
    s = s.replace(a, b)
rep('<title>Arbeitsnachweis v2</title>', '<title>Arbeitsnachweis</title>')
rep('<div class="phone">', '<style>' + css + '</style>\n<script>/* Supabase JS 2.45.4 (MIT), gebündelt */\n' + sbjs + '\n</script>\n<div class="phone">')
rep('  <div class="toast" id="toast" hidden></div>\n', '  <div class="toast" id="toast" hidden></div>\n' + html)
rep('  /* ---------- Draft save / restore (per-viewer convenience only) ---------- */', js + '\n  /* ---------- Draft save / restore (per-viewer convenience only) ---------- */')
rep('    try{ localStorage.removeItem(STORAGE_KEY); }catch(e){}\n    ctx.clearRect', '    try{ localStorage.removeItem(STORAGE_KEY); }catch(e){}\n    formularNeu();\n    ctx.clearRect')
rep('    setToday();\n    Object.keys(CAL_KEYS).forEach(renderCal);\n    recalcAll();\n    showScreen("auftrag");', '    document.getElementById("datum").value = "";\n    setToday();\n    Object.keys(CAL_KEYS).forEach(renderCal);\n    recalcAll();\n    showScreen("auftrag");')
# --- Dezember: Mail-Button und Firmen-Upload entfernen, Regie-Feld umbenennen ---
rep('        <span class="cap">Beschreibung</span>\n        <textarea id="beschreibung" rows="4" placeholder="Anmerkungen, Besonderheiten…"></textarea>',
    '        <span class="cap">Leistungsbeschreibung</span>\n        <textarea id="beschreibung" rows="4" placeholder="Was wurde in Regie gemacht?"></textarea>')
rep('    <label>Beschreibung</label>\n', '    <label>Leistungsbeschreibung (Regie)</label>\n')
rep('textBlock("Beschreibung", val("beschreibung"), 4);', 'textBlock("Leistungsbeschreibung (Regie)", val("beschreibung"), 4);')
rep('    return u || DEFAULT_UPLOAD_URL;', '    return "";  /* Firmen-Upload entfernt: Nachweise gehen über „An Büro senden“ */')
rep('<div class="phone">', '<style>#pdfMail,#mailSteps,#uploadSetupToggle,#uploadSetup,#uploadSteps,#uploadReopen{display:none!important}</style>\n<div class="phone">')
open(os.path.join(d, 'index.html'), 'w', encoding='utf-8').write(s)
print("index.html gebaut:", len(s), "Zeichen")
