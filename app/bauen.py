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
# --- Dezember 20: Arbeitszeiten je Mitarbeiter statt fester Positionen (Zeilen bleiben als Speicherplätze) ---
rep("""          name: document.getElementById('z'+i+'name').value
        });""", """          name: document.getElementById('z'+i+'name').value,
          desc: (document.getElementById('z'+i+'desc') || {}).value || ""
        });""")
rep("""        document.getElementById('z'+i+'name').value = row.name || "";
      });""", """        document.getElementById('z'+i+'name').value = row.name || "";
        var zd = document.getElementById('z'+i+'desc'); if(zd) zd.value = row.desc || "";
      });""")
rep("""    ZEIT_ROWS.forEach(function(r, i){ if(r === role) sum += calcZeitRow(i); });""",
    """    var rName = (document.getElementById(targetId.replace("std", "name")) || {}).value || "";
    ZEIT_ROWS.forEach(function(r, i){ var zn = val("z"+i+"name").trim(); if(rName ? zn.toLowerCase() === rName.trim().toLowerCase() : i === 0) sum += calcZeitRow(i); });
    if(!rName && val("z0name").trim()){ document.getElementById(targetId.replace("std", "name")).value = val("z0name").trim(); }""")
rep("""    ZEIT_ROWS.forEach(function(role, i){
      var tr = document.createElement("tr");
      tr.innerHTML =
        "<td>"+esc(role)+"</td>" +
        "<td>"+esc(val("z"+i+"beginn"))+"</td>" +
        "<td>"+esc(val("z"+i+"ende"))+"</td>" +
        "<td>"+esc(val("z"+i+"pause"))+"</td>" +
        "<td>"+esc(val("z"+i+"name"))+"</td>" +
        "<td>"+esc(document.getElementById("z"+i+"total").textContent)+"</td>";
      zb.appendChild(tr);
    });""", """    ZEIT_ROWS.forEach(function(role, i){
      if(!zeitGefuellt(i)) return;
      var tr = document.createElement("tr");
      tr.innerHTML =
        "<td>"+esc(val("z"+i+"name"))+"</td>" +
        "<td>"+esc(val("z"+i+"beginn"))+"</td>" +
        "<td>"+esc(val("z"+i+"ende"))+"</td>" +
        "<td>"+esc(val("z"+i+"pause"))+"</td>" +
        "<td>"+esc(document.getElementById("z"+i+"total").textContent)+"</td>" +
        "<td>"+esc(val("z"+i+"desc"))+"</td>";
      zb.appendChild(tr);
    });""")
rep("""<thead><tr><th>Position</th><th>Beginn</th><th>Ende</th><th>Pause</th><th>Name</th><th>Gesamt-Std.</th></tr></thead>""",
    """<thead><tr><th>Mitarbeiter</th><th>Beginn</th><th>Ende</th><th>Pause</th><th>Gesamt-Std.</th><th>Leistungsbeschreibung</th></tr></thead>""")
rep("""    var zeitRows = ZEIT_ROWS.map(function(role, i){
      return [role, val("z"+i+"beginn"), val("z"+i+"ende"), val("z"+i+"pause"), val("z"+i+"name"), document.getElementById("z"+i+"total").textContent];
    });
    doc.autoTable(Object.assign({}, tableOpts, {
      startY:y, head:[["Position","Beginn","Ende","Pause","Name","Gesamt-Std."]], body:zeitRows,
      columnStyles:{ 0:{cellWidth:30, fontStyle:"bold"}, 1:{cellWidth:18}, 2:{cellWidth:18}, 3:{cellWidth:16}, 5:{cellWidth:24, halign:"right"} }
    }));""", """    var zeitRows = [];
    ZEIT_ROWS.forEach(function(role, i){
      if(zeitGefuellt(i)) zeitRows.push([val("z"+i+"name"), val("z"+i+"beginn"), val("z"+i+"ende"), val("z"+i+"pause"), document.getElementById("z"+i+"total").textContent, val("z"+i+"desc")]);
    });
    if(!zeitRows.length) zeitRows.push(["", "", "", "", "", ""]);
    doc.autoTable(Object.assign({}, tableOpts, {
      startY:y, head:[["Mitarbeiter","Beginn","Ende","Pause","Std.","Leistungsbeschreibung"]], body:zeitRows,
      columnStyles:{ 0:{cellWidth:38, fontStyle:"bold"}, 1:{cellWidth:16}, 2:{cellWidth:16}, 3:{cellWidth:14}, 4:{cellWidth:18, halign:"right"} }
    }));""")
open(os.path.join(d, 'index.html'), 'w', encoding='utf-8').write(s)
print("index.html gebaut:", len(s), "Zeichen")
