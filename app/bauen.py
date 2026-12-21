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
zx = r('zxing.min.js')
rep('<div class="phone">', '<style>' + css + '</style>\n<script>/* Supabase JS 2.45.4 (MIT), gebündelt */\n' + sbjs + '\n</script>\n<script>/* ZXing 0.21.3 (Apache-2.0), Barcode */\n' + zx + '\n</script>\n<div class="phone">')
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
# --- Dezember 20: Arbeitszeiten und Regie je Mitarbeiter statt fester Positionen (Zeilen bleiben als Speicherplätze) ---
rep("""          name: document.getElementById('r'+i+'name').value
        });""", """          name: document.getElementById('r'+i+'name').value,
          desc: (document.getElementById('r'+i+'desc') || {}).value || ""
        });""")
rep("""        document.getElementById('r'+i+'name').value = row.name || "";
      });""", """        document.getElementById('r'+i+'name').value = row.name || "";
        var rd = document.getElementById('r'+i+'desc'); if(rd) rd.value = row.desc || "";
      });""")
rep("""    ZEIT_ROWS.forEach(function(r, i){ if(r === role) sum += calcZeitRow(i); });""",
    """    var rName = (document.getElementById(targetId.replace("std", "name")) || {}).value || "";
    ZEIT_ROWS.forEach(function(r, i){ var zn = val("z"+i+"name").trim(); if(rName ? zn.toLowerCase() === rName.trim().toLowerCase() : i === 0) sum += calcZeitRow(i); });
    if(!rName && val("z0name").trim()){ document.getElementById(targetId.replace("std", "name")).value = val("z0name").trim(); }""")
rep('<div class="screen-title">Regiestunden<span class="hint">Stunden je Position</span></div>',
    '<div class="screen-title">Regiestunden<span class="hint">Stunden je Mitarbeiter</span></div>')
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
        "<td>"+esc(document.getElementById("z"+i+"total").textContent)+"</td>";
      zb.appendChild(tr);
    });""")
rep("""<thead><tr><th>Position</th><th>Beginn</th><th>Ende</th><th>Pause</th><th>Name</th><th>Gesamt-Std.</th></tr></thead>""",
    """<thead><tr><th>Mitarbeiter</th><th>Beginn</th><th>Ende</th><th>Pause</th><th>Gesamt-Std.</th></tr></thead>""")
rep("""    var zeitRows = ZEIT_ROWS.map(function(role, i){
      return [role, val("z"+i+"beginn"), val("z"+i+"ende"), val("z"+i+"pause"), val("z"+i+"name"), document.getElementById("z"+i+"total").textContent];
    });
    doc.autoTable(Object.assign({}, tableOpts, {
      startY:y, head:[["Position","Beginn","Ende","Pause","Name","Gesamt-Std."]], body:zeitRows,
      columnStyles:{ 0:{cellWidth:30, fontStyle:"bold"}, 1:{cellWidth:18}, 2:{cellWidth:18}, 3:{cellWidth:16}, 5:{cellWidth:24, halign:"right"} }
    }));""", """    var zeitRows = [];
    ZEIT_ROWS.forEach(function(role, i){
      if(zeitGefuellt(i)) zeitRows.push([val("z"+i+"name"), val("z"+i+"beginn"), val("z"+i+"ende"), val("z"+i+"pause"), document.getElementById("z"+i+"total").textContent]);
    });
    if(!zeitRows.length) zeitRows.push(["", "", "", "", ""]);
    doc.autoTable(Object.assign({}, tableOpts, {
      startY:y, head:[["Mitarbeiter","Beginn","Ende","Pause","Gesamt-Std."]], body:zeitRows,
      columnStyles:{ 0:{fontStyle:"bold"}, 1:{cellWidth:20}, 2:{cellWidth:20}, 3:{cellWidth:18}, 4:{cellWidth:26, halign:"right"} }
    }));""")
rep("""    REGIE_ROWS.forEach(function(role, i){
      var tr = document.createElement("tr");
      var std = val("r"+i+"std");
      tr.innerHTML =
        "<td>"+esc(role)+"</td>" +
        "<td>"+(std ? esc(fmtHours(parseFloat(std))) : "")+"</td>" +
        "<td>"+esc(val("r"+i+"name"))+"</td>";
      rb.appendChild(tr);
    });""", """    REGIE_ROWS.forEach(function(role, i){
      if(!regieGefuellt(i)) return;
      var tr = document.createElement("tr");
      var std = val("r"+i+"std");
      tr.innerHTML =
        "<td>"+esc(val("r"+i+"name"))+"</td>" +
        "<td>"+(std ? esc(fmtHours(parseFloat(std))) : "")+"</td>" +
        "<td>"+esc(val("r"+i+"desc"))+"</td>";
      rb.appendChild(tr);
    });""")
rep("""<thead><tr><th>Position</th><th>Std.</th><th>Name</th></tr></thead>""",
    """<thead><tr><th>Mitarbeiter</th><th>Std.</th><th>Leistungsbeschreibung</th></tr></thead>""")
rep("""    var regieRows = REGIE_ROWS.map(function(role, i){
      var std = val("r"+i+"std");
      return [role, std ? fmtHours(parseFloat(std)) : "", val("r"+i+"name")];
    });
    doc.autoTable(Object.assign({}, tableOpts, {
      startY:y, head:[["Position","Std.","Name"]], body:regieRows,
      columnStyles:{ 0:{cellWidth:30, fontStyle:"bold"}, 1:{cellWidth:18, halign:"right"} }
    }));""", """    var regieRows = [];
    REGIE_ROWS.forEach(function(role, i){
      var std = val("r"+i+"std");
      if(regieGefuellt(i)) regieRows.push([val("r"+i+"name"), std ? fmtHours(parseFloat(std)) : "", val("r"+i+"desc")]);
    });
    if(!regieRows.length) regieRows.push(["", "", ""]);
    doc.autoTable(Object.assign({}, tableOpts, {
      startY:y, head:[["Mitarbeiter","Std.","Leistungsbeschreibung"]], body:regieRows,
      columnStyles:{ 0:{cellWidth:42, fontStyle:"bold"}, 1:{cellWidth:18, halign:"right"} }
    }));""")
# --- Dezember 20 abends: „Sonstiges“ aus der App (Eingabe macht das Büro im Portal) – nicht mehr im PDF/Druck ---
rep("""    caption("Werkstattstunden");
    var pdfWs = wsRows();
    if(!pdfWs.length) pdfWs = [["","","","",""]];
    doc.autoTable(Object.assign({}, tableOpts, {
      startY:y, head:[["Beginn","Ende","Name","Tätigkeit","Std."]], body:pdfWs,
      columnStyles:{ 0:{cellWidth:16}, 1:{cellWidth:16}, 2:{cellWidth:34}, 4:{cellWidth:20, halign:"right"} }
    }));
    y = doc.lastAutoTable.finalY + 6;

    caption("Sonstiges");
    doc.autoTable(Object.assign({}, tableOpts, {
      startY:y, head:[["Position","Anzahl","Details"]], body:sonstigesRows(),
      columnStyles:{ 0:{cellWidth:38, fontStyle:"bold"}, 1:{cellWidth:24, halign:"right"} }
    }));
    y = doc.lastAutoTable.finalY + 4;
""", """    var pdfWs = wsRows();
    if(pdfWs.length){
      caption("Werkstattstunden");
      doc.autoTable(Object.assign({}, tableOpts, {
        startY:y, head:[["Beginn","Ende","Name","Tätigkeit","Std."]], body:pdfWs,
        columnStyles:{ 0:{cellWidth:16}, 1:{cellWidth:16}, 2:{cellWidth:34}, 4:{cellWidth:20, halign:"right"} }
      }));
      y = doc.lastAutoTable.finalY + 6;
    }
""")
rep('<div class="phone">', '<style>.ps-table:has(#psSonstBody){display:none!important}.ps-table.ws-leer{display:none!important}</style>\n<div class="phone">')
rep("""    if(i < 0) return true;
    showScreen("sonstiges");""", """    if(i < 0) return true;
    showScreen("regie");""")
open(os.path.join(d, 'index.html'), 'w', encoding='utf-8').write(s)
print("index.html gebaut:", len(s), "Zeichen")
