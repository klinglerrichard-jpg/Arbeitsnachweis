
  /* =====================================================================
     Zentrale Ablage (Supabase): Anmeldung, „An Büro senden“, Warteschlange
     ohne Netz, „Meine Nachweise“ mit Korrektur, Passwort ändern.
     ===================================================================== */
  var SB_URL = "https://scyjcxvtaklfgnwvurth.supabase.co";
  var SB_KEY = "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InNjeWpjeHZ0YWtsZmdud3Z1cnRoIiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTY2MzA2MzgsImV4cCI6MjExMjIwNjYzOH0.3DOiLFKfQW1BRCIiXLsN0vdqEw8sxQLkn7okRtEPA7A";
  var sbc = null;
  try{ sbc = window.supabase.createClient(SB_URL, SB_KEY, { auth:{ persistSession:true, autoRefreshToken:true, storageKey:"arbeitsnachweis-anmeldung" } }); }catch(e){ sbc = null; }
  var account = { user:null, profile:null };
  var CLIENT_KEY = "arbeitsnachweis-client-id", SENT_KEY = "arbeitsnachweis-gesendet", KORR_KEY = "arbeitsnachweis-korrektur", SA_KEY = "arbeitsnachweis-serviceauftrag", BA_KEY = "arbeitsnachweis-baustelle";

  function lsGet(k){ try{ return localStorage.getItem(k); }catch(e){ return null; } }
  function lsSet(k, v){ try{ if(v === null) localStorage.removeItem(k); else localStorage.setItem(k, v); }catch(e){} }
  function neueId(){
    try{ if(window.crypto && crypto.randomUUID) return crypto.randomUUID(); }catch(e){}
    return "id-" + Date.now().toString(36) + "-" + Math.random().toString(36).slice(2, 10);
  }
  function clientId(){ var c = lsGet(CLIENT_KEY); if(!c){ c = neueId(); lsSet(CLIENT_KEY, c); } return c; }
  function formularNeu(){ lsSet(CLIENT_KEY, null); lsSet(SENT_KEY, null); lsSet(KORR_KEY, null); lsSet(SA_KEY, null); lsSet(BA_KEY, null); zeigeKorrektur(); zeigeAuftrag(); }
  function aktSa(){ try{ return JSON.parse(lsGet(SA_KEY) || "null"); }catch(e){ return null; } }
  function aktBa(){ try{ return JSON.parse(lsGet(BA_KEY) || "null"); }catch(e){ return null; } }
  function fmtD(d){ if(!d) return ""; var p = String(d).slice(0,10).split("-"); return p[2] + "." + p[1] + "." + p[0]; }

  /* ---------- Daten aus dem Formular für die Datenbank ---------- */
  function sammleDaten(){
    recalcAll();
    var d = { client_id: clientId(), datum: val("datum") || null,
      auftraggeber: val("auftraggeber").trim(), auftragsnummer: val("auftragsnr").trim(),
      baustelle: [val("adresse").trim(), val("geschoss").trim() ? "Geschoss " + val("geschoss").trim() : "", val("raum").trim() ? "Raum " + val("raum").trim() : ""].filter(Boolean).join(", "),
      leistung: [val("leistung").trim(), val("beschreibung").trim() ? "Leistungsbeschreibung Regie: " + val("beschreibung").trim() : ""].filter(Boolean).join("\n\n"),
      unterschrift_name: val("sigName").trim(),
      zeiten: [], regie: [], werkstatt: [], abwesenheiten: [], fotos: [], daten: null, serviceauftrag_id: null };
    try{ var kk = JSON.parse(lsGet(KORR_KEY) || "null"); if(kk && kk.art === "nachtrag") d.nachtrag = true; }catch(e){}
    var sa = aktSa();
    if(sa){ d.serviceauftrag_id = sa.id; if(sa.kunde) d.auftraggeber = sa.kunde; if(sa.nummer) d.auftragsnummer = sa.nummer; }
    var ba = aktBa(); if(ba && !sa) d.baustellen_auftrag_id = ba.id;
    // Im Reiter „Serviceauftrag“ ohne vorhandenen Auftrag erfasst: das Büro legt daraus einen Serviceauftrag an
    if(!sa && !ba && wahlModus === "sa") d.art = "service";
    ZEIT_ROWS.forEach(function(pos, i){
      var b = val("z"+i+"beginn"), e = val("z"+i+"ende"), n = val("z"+i+"name").trim();
      if(!b && !e && !n) return;
      d.zeiten.push({ position:"Mitarbeiter", name:n, beginn:b, ende:e, pause:val("z"+i+"pause"), stunden: Math.round(calcZeitRow(i) * 100) / 100 });
    });
    REGIE_ROWS.forEach(function(pos, i){
      var s = parseFloat(val("r"+i+"std")) || 0, n = val("r"+i+"name").trim();
      if(!s && !n) return;
      d.regie.push({ position:"Mitarbeiter", name:n, stunden:s, beschreibung: val("r"+i+"desc").trim() });
    });
    var weitere = [];
    REGIE_ROWS.forEach(function(_, i){ var t = val("r"+i+"desc").trim(); if(i > 0 && t) weitere.push("Leistung Regie " + (val("r"+i+"name").trim() || "Mitarbeiter") + ": " + t); });
    if(weitere.length) d.leistung = [d.leistung].concat(weitere).filter(Boolean).join("\n\n");
    for(var i = 0; i < wsCount; i++){
      if(!wsExists(i) || !wsFilled(i)) continue;
      d.werkstatt.push({ name:val("w"+i+"name").trim(), beginn:val("w"+i+"beginn"), ende:val("w"+i+"ende"), stunden: Math.round(calcWsRow(i) * 100) / 100, beschreibung:val("w"+i+"desc").trim() });
    }
    var ART = { krank:"krankenstand", urlaub:"urlaub", schule:"schule" };
    Object.keys(ART).forEach(function(k){ (calSel[k] || []).forEach(function(tag){ d.abwesenheiten.push({ art:ART[k], tag:tag, menge:1, einheit:"tag" }); }); });
    var ft = parseFloat(val("feiertag")) || 0, fz = parseFloat(val("fortzahlung")) || 0;
    if(ft) d.abwesenheiten.push({ art:"feiertag", menge:ft, einheit:"tag" });
    if(fz) d.abwesenheiten.push({ art:"fortzahlung", menge:fz, einheit:"std" });
    if(document.getElementById("zulage").checked) d.abwesenheiten.push({ art:"zulage", menge:1, einheit:"stk" });
    if(document.getElementById("abwBox")){
      ABW_ZR.forEach(function(z){ abwTage(z.k).forEach(function(t){ d.abwesenheiten.push({ art:z.art, tag:t, menge:1, einheit:"tag" }); }); });
      var ab = abwLesen();
      if(d.datum){
        if(ab.abwFeiertag) d.abwesenheiten.push({ art:"feiertag", tag:d.datum, menge:1, einheit:"tag" });
        var fzh = parseFloat(String(ab.abwFortzStd || "").replace(",", ".")) || 0;
        if(ab.abwFortz && fzh > 0 && fzh <= 24) d.abwesenheiten.push({ art:"fortzahlung", tag:d.datum, menge:fzh, einheit:"std" });
      }
    }
    saveDraft();
    try{ d.daten = JSON.parse(lsGet(STORAGE_KEY) || "null"); }catch(e){ d.daten = null; }
    return d;
  }
  function dataUrlZuBlob(u){
    var p = String(u).split(","), mime = (p[0].match(/data:([^;]+)/) || [])[1] || "image/jpeg";
    var bin = atob(p[1] || ""), arr = new Uint8Array(bin.length);
    for(var i = 0; i < bin.length; i++) arr[i] = bin.charCodeAt(i);
    return new Blob([arr], { type:mime });
  }

  /* ---------- Warteschlange (IndexedDB), damit nichts verloren geht ---------- */
  var OB_DB = "arbeitsnachweis-ausgang", obMem = {};
  function obOpen(){
    return new Promise(function(res, rej){
      if(!window.indexedDB){ rej(new Error("kein IndexedDB")); return; }
      var rq; try{ rq = indexedDB.open(OB_DB, 1); }catch(e){ rej(e); return; }
      rq.onupgradeneeded = function(){ rq.result.createObjectStore("items", { keyPath:"client_id" }); };
      rq.onsuccess = function(){ res(rq.result); };
      rq.onerror = function(){ rej(rq.error); };
    });
  }
  function obTx(mode, fn){
    return obOpen().then(function(db){
      return new Promise(function(res, rej){
        var tx = db.transaction("items", mode), st = tx.objectStore("items"), out;
        var r = fn(st); if(r) r.onsuccess = function(){ out = r.result; };
        tx.oncomplete = function(){ res(out); }; tx.onerror = function(){ rej(tx.error); };
      });
    });
  }
  function obPut(item){ return obTx("readwrite", function(st){ return st.put(item); }).catch(function(){ obMem[item.client_id] = item; }); }
  function obDel(id){ delete obMem[id]; return obTx("readwrite", function(st){ return st["delete"](id); }).catch(function(){}); }
  function obAll(){
    return obTx("readonly", function(st){ return st.getAll(); }).then(function(list){ return (list || []).concat(Object.keys(obMem).map(function(k){ return obMem[k]; })); },
      function(){ return Object.keys(obMem).map(function(k){ return obMem[k]; }); });
  }
  function zeigeAusgang(){
    obAll().then(function(list){
      var b = document.getElementById("outboxBadge"), abg = list.filter(function(x){ return x.abgelehnt; }).length, n = list.length - abg;
      b.hidden = !n && !abg;
      b.textContent = [n ? (n === 1 ? "1 wartet auf Senden" : n + " warten auf Senden") : "", abg ? abg + " abgelehnt – siehe Meine Nachweise" : ""].filter(Boolean).join(" · ");
    });
  }

  var sendetGerade = false;
  function ausgangSenden(){
    if(sendetGerade || !sbc || !account.user) return Promise.resolve({ gesendet:0, offen:0 });
    sendetGerade = true;
    var uid = account.user.id, gesendet = 0, offen = 0, abgelehnt = 0, doppel = 0, fehler = "";
    return obAll().then(function(list){
      var kette = Promise.resolve();
      list.forEach(function(item){
        kette = kette.then(function(){
          if(item.uid && item.uid !== uid){ offen++; return; }
          if(item.abgelehnt) return;
          return einenSenden(uid, item).then(function(){ gesendet++; return obDel(item.client_id); },
            function(err){
              var m = (err && err.message) || String(err);
              if(/Änderungszeit abgelaufen|kann nur von der Verwaltung/.test(m)){ abgelehnt++; fehler = m; return obDel(item.client_id); }
              if(/Doppelbuchung/.test(m)){ abgelehnt++; doppel++; fehler = m; item.abgelehnt = m; return obPut(item); }
              offen++; fehler = m;
            });
        });
      });
      return kette;
    }).then(function(){
      sendetGerade = false; zeigeAusgang();
      if(doppel) toast("Nicht gesendet – Doppelbuchung. Bitte unter „Meine Nachweise“ die Zeiten korrigieren.", true);
      else if(abgelehnt) toast("Änderung nicht übernommen: Die Zeit zum Ändern ist abgelaufen – bitte das Büro kontaktieren.", true);
      return { gesendet:gesendet, offen:offen, abgelehnt:abgelehnt, doppel:doppel, fehler:fehler };
    }, function(err){ sendetGerade = false; zeigeAusgang(); return { gesendet:gesendet, offen:offen, fehler:String(err) }; });
  }
  function hochladen(pfad, blob, typ){
    return sbc.storage.from("nachweise").upload(pfad, blob, { contentType:typ, upsert:true }).then(function(r){ if(r.error) throw r.error; return pfad; });
  }
  function einenSenden(uid, item){
    var p = item.payload, basis = uid + "/" + item.client_id + "/" + (p.nachtrag ? "v" + (item.version || Date.now()) + "/" : ""), schritte = Promise.resolve();
    if(item.pdf){ schritte = schritte.then(function(){ return hochladen(basis + "nachweis.pdf", item.pdf, "application/pdf"); }).then(function(x){ p.pdf_pfad = x; }); }
    p.fotos = [];
    (item.fotos || []).forEach(function(blob, i){
      schritte = schritte.then(function(){ return hochladen(basis + "foto_" + (i + 1) + ".jpg", blob, blob.type || "image/jpeg"); }).then(function(x){ p.fotos.push(x); });
    });
    return schritte.then(function(){ return sbc.rpc("nachweis_einreichen", { p:p }); }).then(function(r){
      if(r.error) throw r.error;
      if(p.nachtrag && r.data && r.data.bereits_vorhanden) throw new Error("Änderungszeit abgelaufen oder Änderung im Büro noch nicht freigeschaltet – bitte das Büro kontaktieren.");
      return r.data;
    });
  }

  /* ---------- „An Büro senden“ im PDF-Fenster ---------- */
  var pdfInner = document.getElementById("pdfSheet").querySelector(".sheet");
  var sendBtn = document.createElement("button");
  sendBtn.type = "button"; sendBtn.className = "primary-btn send-btn"; sendBtn.id = "sendOffice";
  sendBtn.innerHTML = '<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"><path d="M22 2 11 13"/><path d="m22 2-7 20-4-9-9-4z"/></svg><span class="share-lbl">An Büro senden<span class="share-sub">direkt ins Verwaltungsportal</span></span>';
  var sendRes = document.createElement("div"); sendRes.className = "send-result"; sendRes.hidden = true;
  var neuBtn = document.createElement("button"); neuBtn.type = "button"; neuBtn.className = "secondary-btn"; neuBtn.textContent = "Neuen Nachweis beginnen"; neuBtn.hidden = true;
  pdfInner.insertBefore(neuBtn, pdfInner.querySelector("#pdfShare"));
  pdfInner.insertBefore(sendRes, neuBtn);
  pdfInner.insertBefore(sendBtn, sendRes);
  new MutationObserver(function(){ if(!document.getElementById("pdfSheet").hidden){ sendRes.hidden = true; neuBtn.hidden = true; sendBtn.disabled = false; } })
    .observe(document.getElementById("pdfSheet"), { attributes:true, attributeFilter:["hidden"] });

  function ergebnis(text, art){ sendRes.textContent = text; sendRes.className = "send-result" + (art ? " " + art : ""); sendRes.hidden = false; }
  sendBtn.addEventListener("click", function(){
    if(!sbc){ ergebnis("Die Verbindung zur Datenbank fehlt in dieser App-Version.", "err"); return; }
    if(!account.user){ zeigeAnmeldung(true); return; }
    if(!pdfState.blob){ ergebnis("Bitte zuerst das PDF erstellen.", "err"); return; }
    if(lsGet(SENT_KEY) === clientId()){
      ergebnis("Dieser Nachweis wurde schon gesendet. Für einen neuen Nachweis unten „Neuen Nachweis beginnen“ tippen.", "wait");
      neuBtn.hidden = false; return;
    }
    var d = sammleDaten();
    if(!d.datum){ ergebnis("Bitte im Reiter Auftrag ein Datum eintragen.", "err"); return; }
    var hatStunden = d.zeiten.some(function(z){ return (Number(z.stunden) || 0) > 0; })
                  || d.regie.some(function(r){ return (Number(r.stunden) || 0) > 0; })
                  || d.werkstatt.some(function(w){ return (Number(w.stunden) || 0) > 0; });
    var hatInhalt = !!d.auftraggeber && (photos.length > 0 || !!val("leistung").trim() || !!val("beschreibung").trim());
    var hatAbw = d.abwesenheiten.some(function(a){ return a.art !== "zulage"; });
    if(!hatStunden && !hatInhalt && !hatAbw){
      if(d.zeiten.concat(d.werkstatt).some(function(z){ return z.beginn || z.ende; })){
        ergebnis("Nicht gesendet: Die eingetragenen Zeiten ergeben 0 Stunden. Bitte Beginn, Ende und Pause prüfen, danach das PDF neu erstellen und erneut senden. Deine Eingaben bleiben erhalten.", "err");
        return;
      }
      ergebnis("Nicht gesendet: Im Nachweis ist nichts eingetragen. Bitte Stunden eintragen (Zeiten, Regie oder Werkstatt), eine Abwesenheit – oder einen Auftraggeber und dazu ein Foto oder eine Leistungsbeschreibung.", "err");
      return;
    }
    var heute = new Date(), heuteIso = heute.getFullYear() + "-" + String(heute.getMonth()+1).padStart(2,"0") + "-" + String(heute.getDate()).padStart(2,"0");
    if(d.datum !== heuteIso && sendBtn.getAttribute("data-datum-ok") !== d.datum){
      sendBtn.setAttribute("data-datum-ok", d.datum);
      ergebnis("Achtung: Das Datum im Nachweis ist der " + fmtD(d.datum) + ", nicht heute. Wenn das stimmt, nochmals „An Büro senden“ tippen – sonst im Reiter Auftrag das Datum ändern und das PDF neu erstellen.", "wait");
      return;
    }
    sendBtn.disabled = true; ergebnis("Wird gesendet …", "wait");
    var item = { client_id:d.client_id, uid:account.user.id, erstellt:new Date().toISOString(), version:Date.now(), payload:d, pdf:pdfState.blob,
                 korr:lsGet(KORR_KEY), sa:lsGet(SA_KEY), ba:lsGet(BA_KEY), fotosDaten:photos.slice(),
                 fotos: (lsGet(KORR_KEY) && !photos.length) ? [] : photos.map(function(ph){ return dataUrlZuBlob(ph.data); }) };
    obPut(item).then(function(){
      lsSet(SENT_KEY, d.client_id);
      return ausgangSenden();
    }).then(function(r){
      sendBtn.disabled = false; neuBtn.hidden = false;
      parkLoeschen(parkSchluessel());
      if(r.doppel){ ergebnis("Nicht gesendet: " + r.fehler.replace(/^.*?Doppelbuchung/, "Doppelbuchung") + " Danach PDF neu erstellen und erneut senden.", "err"); lsSet(SENT_KEY, null); neuBtn.hidden = true; return; }
      if(r.abgelehnt){ ergebnis("Nicht übernommen: " + r.fehler, "err"); lsSet(KORR_KEY, null); zeigeKorrektur(); return; }
      if(r.offen === 0){ ergebnis("Gesendet. Der Nachweis ist jetzt im Büro. Das Formular wird geleert …", ""); lsSet(KORR_KEY, null); zeigeKorrektur(); korrekturZahl(); nachSendenLeeren("Nachweis ans Büro gesendet – Formular ist leer für den nächsten"); }
      else if(!navigator.onLine || /fetch|network|Failed|Load failed/i.test(r.fehler || "")){ ergebnis("Kein Netz. Der Nachweis ist gespeichert und wird automatisch gesendet, sobald wieder Empfang da ist. Das Formular wird geleert …", "wait"); nachSendenLeeren("Nachweis gespeichert – wird bei Empfang automatisch gesendet"); }
      else { ergebnis("Senden hat nicht geklappt: " + r.fehler + " – der Nachweis bleibt gespeichert und wird später erneut versucht.", "err"); }
    });
  });
  // Nach erfolgreichem Senden (oder sicher im Ausgang gespeichert) automatisch ein leeres Formular
  function nachSendenLeeren(meldung){
    setTimeout(function(){
      document.getElementById("pdfSheetClose").click();
      formularZuruecksetzen();
      showScreen("auftrag");
      toast(meldung);
    }, 1600);
  }
  neuBtn.addEventListener("click", function(){
    document.getElementById("pdfSheetClose").click();
    formularZuruecksetzen();
  });
  function formularZuruecksetzen(){
    var rb = document.getElementById("resetBtn");
    rb.click(); if(rb.getAttribute("data-armed") === "1") rb.click();
  }
  // Echtes Zurücksetzen des Formulars = neuer Nachweis (neue ID)
  document.getElementById("resetBtn").addEventListener("click", function(){
    if(this.getAttribute("data-armed") === "1") formularNeu();
  }, true);

  /* ---------- Korrektur ---------- */
  function zeigeKorrektur(){
    var k = null; try{ k = JSON.parse(lsGet(KORR_KEY) || "null"); }catch(e){}
    document.getElementById("korrBanner").hidden = !k;
    if(!k) return;
    var nach = k.art === "nachtrag", scan = k.art === "scan";
    document.getElementById("korrTitel").textContent = nach ? "Gesendeten Nachweis ändern" : scan ? "Zettel vom Scan prüfen" : "Korrektur für das Büro";
    document.getElementById("korrText").textContent = nach
      ? "Nachweis vom " + fmtD(k.datum) + " – änderbar bis " + fmtBis(k.bis) + ". Nach dem Ändern PDF erstellen und erneut „An Büro senden“."
      : scan ? "Papierzettel vom " + fmtD(k.datum) + " wurde automatisch gelesen. Bitte alle Felder mit dem Zettel vergleichen, ergänzen und dann PDF erstellen und „An Büro senden“." + (k.unsicher && k.unsicher.length ? " Nicht sicher gelesen: " + k.unsicher.join("; ") + "." : "")
      : "Nachweis vom " + fmtD(k.datum) + ": " + (k.bemerkung || "bitte prüfen") + " – nach dem Ändern PDF erstellen und erneut „An Büro senden“.";
    document.getElementById("korrCancel").textContent = nach ? "Änderung abbrechen und neues Formular" : scan ? "Prüfen später – neues Formular" : "Korrektur abbrechen und neues Formular";
  }
  document.getElementById("korrCancel").addEventListener("click", function(){ formularZuruecksetzen(); });
  function korrekturLaden(n, art){
    n.art = art || "korrektur";
    var key = "korr:" + n.client_id;
    if(parkSchluessel() === key){ document.getElementById("mySheet").hidden = true; showScreen("auftrag"); toast("Diese Korrektur ist bereits offen"); return; }
    parken().then(function(){ return parkDo("readonly", function(st){ return st.get(key); }).catch(function(){ return null; }); }).then(function(snap){
      if(snap){ wiederherstellen(snap); parkLoeschen(key); showScreen("auftrag"); document.getElementById("mySheet").hidden = true; toast("Angefangene Korrektur geladen"); return; }
      korrekturNeuLaden(n);
    });
  }
  function korrekturNeuLaden(n){
    formularZuruecksetzen();
    if(n.daten){ lsSet(STORAGE_KEY, JSON.stringify(n.daten)); restoreDraft(); }
    Object.keys(CAL_KEYS).forEach(renderCal); recalcAll();
    lsSet(CLIENT_KEY, n.client_id); lsSet(SENT_KEY, null);
    lsSet(KORR_KEY, JSON.stringify(n.art === "nachtrag" ? { art:"nachtrag", datum:n.datum, bis:bearbeitbarBis(n).toISOString() }
      : n.art === "scan" ? { art:"scan", datum:n.datum, unsicher:(n.daten && n.daten.scan && n.daten.scan.unsicher) || [] }
      : { art:"korrektur", datum:n.datum, bemerkung:n.bemerkung_verwaltung || "" }));
    if(n.serviceauftrag_id) lsSet(SA_KEY, JSON.stringify({ id:n.serviceauftrag_id, nummer:n.auftragsnummer || "", kunde:n.auftraggeber || "", adresse:"" }));
    else if(n.baustellen_auftrag_id) lsSet(BA_KEY, JSON.stringify({ id:n.baustellen_auftrag_id, nummer:n.auftragsnummer || "", auftraggeber:n.auftraggeber || "", adresse:"" }));
    zeigeKorrektur(); zeigeAuftrag(); showScreen("auftrag");
    document.getElementById("mySheet").hidden = true;
    toast(n.art === "nachtrag" ? "Nachweis zum Ändern geladen" : n.art === "scan" ? "Zettel vom Scan geladen – bitte prüfen" : "Nachweis zum Korrigieren geladen");
    fotosZurueckholen(n.id);
  }
  /* Fotos eines Nachweises vom Server zurück ins Formular holen (bei Korrektur) */
  function fotosZurueckholen(nachweisId){
    if(!sbc) return;
    sbc.from("fotos").select("pfad").eq("nachweis_id", nachweisId).order("created_at").then(function(r){
      if(r.error || !r.data || !r.data.length) return;
      var liste = r.data.slice(0, PHOTO_LIMIT), geladen = 0, fehler = 0, kette = Promise.resolve();
      toast(liste.length === 1 ? "Foto wird geladen …" : liste.length + " Fotos werden geladen …");
      liste.forEach(function(f){
        kette = kette.then(function(){
          return sbc.storage.from("nachweise").download(f.pfad).then(function(x){
            if(x.error || !x.data) throw x.error || new Error("leer");
            return shrink(x.data);
          }).then(function(p){ photos.push(p); geladen++; }, function(){ fehler++; });
        });
      });
      kette.then(function(){
        renderPhotos(); recalcAll(); savePhotos();
        if(geladen) toast(geladen === 1 ? "1 Foto übernommen" : geladen + " Fotos übernommen");
        if(fehler) toast(fehler + " Foto(s) nicht geladen – kein Netz? Sie bleiben im Büro gespeichert.", true);
      });
    });
  }


  /* ---------- Arbeitszeiten und Regie je Mitarbeiter: erste Zeile = angemeldeter Benutzer, weitere über „Weitere Mitarbeiter“ ---------- */
  function zeitGefuellt(i){ return !!(val("z"+i+"name").trim() || val("z"+i+"beginn") || val("z"+i+"ende") || val("z"+i+"pause")); }
  function regieGefuellt(i){ return !!(val("r"+i+"name").trim() || val("r"+i+"std") || val("r"+i+"desc").trim()); }
  var maDl = document.createElement("datalist"); maDl.id = "maNamen"; document.body.appendChild(maDl);
  function meinName(){ return (account && account.profile && account.profile.name) || ""; }
  var bekannteNamen = [];
  function namenLaden(){
    var namen = {};
    if(meinName()) namen[meinName()] = 1;
    function zeigen(){
      bekannteNamen = Object.keys(namen).sort(function(a, b){ return a.localeCompare(b, "de"); });
      maDl.textContent = ""; bekannteNamen.forEach(function(n){ var o = document.createElement("option"); o.value = n; maDl.appendChild(o); });
      if(!maSheet.hidden) maAuswahl();
    }
    try{ JSON.parse(lsGet("arbeitsnachweis-namen") || "[]").forEach(function(n){ namen[n] = 1; }); }catch(e){}
    zeigen();
    if(!sbc || !account.user) return;
    sbc.rpc("mitarbeiter_namen").then(function(r){
      if(r.error || !r.data) return;
      var liste = r.data.map(function(x){ return x.name; }).filter(Boolean);
      liste.forEach(function(n){ namen[n] = 1; });
      lsSet("arbeitsnachweis-namen", JSON.stringify(liste));
      zeigen();
    });
  }

  /* Gemeinsamer Aufbau für beide Listen.
     cfg: p = Kürzel der Felder (z / r), rows, listId, gefuellt(i), felder (ohne name), mitDesc, vorschau(i), titel */
  function personenListe(cfg){
    var karten = cfg.rows.map(function(_, i){
      var card = document.getElementById(cfg.p+i+"total").closest(".card");
      var nf = document.getElementById(cfg.p+i+"name");
      nf.readOnly = true; nf.classList.add("gesperrt");
      nf.title = i === 0 ? "Angemeldeter Mitarbeiter" : "Name wird über „+ Weitere Mitarbeiter“ gewählt";
      if(i > 0){
        var body = card.querySelector(".card-body");
        if(cfg.mitDesc){
          var lb = document.createElement("label"); lb.className = "field";
          lb.innerHTML = '<span class="cap">Leistungsbeschreibung</span><textarea id="'+cfg.p+i+'desc" rows="3" placeholder="Was hat dieser Mitarbeiter gemacht?"></textarea>';
          body.appendChild(lb);
          lb.querySelector("textarea").addEventListener("input", function(){ recalcAll(); saveDraft(); });
        }
        var weg = document.createElement("button"); weg.type = "button"; weg.className = "link-btn zeit-weg"; weg.textContent = "Mitarbeiter entfernen";
        weg.addEventListener("click", function(){
          if(weg.getAttribute("data-armed") !== "1"){ weg.setAttribute("data-armed", "1"); weg.textContent = "Wirklich entfernen? Nochmals tippen"; return; }
          weg.removeAttribute("data-armed"); weg.textContent = "Mitarbeiter entfernen";
          cfg.felder.concat(["name"], cfg.mitDesc ? ["desc"] : []).forEach(function(k){ document.getElementById(cfg.p+i+k).value = ""; });
          recalcAll(); saveDraft();
        });
        body.appendChild(weg);
      }
      return card;
    });
    function kopf(i){
      var card = karten[i]; if(!card) return;
      var n = val(cfg.p+i+"name").trim();
      card.querySelector(".role").textContent = n || (i === 0 ? "Mein Name" : "Mitarbeiter");
      document.getElementById(cfg.p+i+"preview").textContent = cfg.vorschau(i);
      card.hidden = i > 0 && !cfg.gefuellt(i);
    }
    var btn = document.createElement("button"); btn.type = "button"; btn.className = "secondary-btn weiter-ma"; btn.textContent = "+ Weitere Mitarbeiter";
    document.getElementById(cfg.listId).insertAdjacentElement("afterend", btn);
    btn.addEventListener("click", function(){
      var frei = -1; for(var i = 1; i < cfg.rows.length; i++){ if(!cfg.gefuellt(i)){ frei = i; break; } }
      if(frei < 0){ toast("Mehr als " + (cfg.rows.length - 1) + " weitere Mitarbeiter sind nicht möglich", true); return; }
      maOeffnen(cfg, frei);
    });
    return kopf;
  }
  function zeitVorschau(i){ var b = val("z"+i+"beginn"), e = val("z"+i+"ende"); return b && e ? b + " – " + e : (b ? "ab " + b : "Antippen zum Ausfüllen"); }
  function regieVorschau(i){ var t = val("r"+i+"desc").trim(); return t ? (t.length > 40 ? t.slice(0, 40) + " …" : t) : (val("r"+i+"std") ? "Regie" : "Antippen zum Ausfüllen"); }

  // Fenster für einen weiteren Mitarbeiter (für Zeiten und Regie)
  var maSheet = document.createElement("div"); maSheet.className = "sheet-backdrop"; maSheet.id = "maSheet"; maSheet.hidden = true;
  maSheet.innerHTML =
    '<div class="sheet" role="dialog" aria-labelledby="maTitle">' +
      '<div class="sheet-title" id="maTitle">Weiterer Mitarbeiter</div>' +
      '<div class="sheet-sub" id="maSub"></div>' +
      '<label class="field"><span class="cap">Name</span><select id="maName"></select></label>' +
      '<div id="maZeit">' +
        '<div class="grid2"><label class="field"><span class="cap">Beginn</span><input type="time" id="maBeginn"></label><label class="field"><span class="cap">Ende</span><input type="time" id="maEnde"></label></div>' +
        '<div class="grid2"><label class="field"><span class="cap">Pause (Min.)</span><input type="number" min="0" step="5" placeholder="0" id="maPause"></label>' +
          '<div class="field"><span class="cap">Stunden</span><div class="ma-std" id="maStd">0,0 Std.</div></div></div>' +
      '</div>' +
      '<div id="maRegie">' +
        '<label class="field"><span class="cap">Stunden</span><input type="number" min="0" step="0.25" placeholder="0" id="maRStd"></label>' +
        '<label class="field"><span class="cap">Leistungsbeschreibung</span><textarea id="maDesc" rows="3" placeholder="Was hat dieser Mitarbeiter in Regie gemacht?"></textarea></label>' +
      '</div>' +
      '<div class="send-result err" id="maFehler" hidden></div>' +
      '<button type="button" class="primary-btn" id="maOk">Übernehmen</button>' +
      '<button type="button" class="ghost-btn" id="maAbbr">Abbrechen</button>' +
    '</div>';
  document.body.appendChild(maSheet);
  var maCfg = null, maZeile = -1;
  function maStunden(){
    var b = val("maBeginn"), e = val("maEnde"), p = parseFloat(val("maPause")) || 0, h = 0;
    if(b && e){ var d = toMinutes(e) - toMinutes(b); if(d < 0) d += 1440; h = Math.max(0, (d - p) / 60); }
    document.getElementById("maStd").textContent = fmtHours(h) + " Std.";
  }
  ["maBeginn","maEnde","maPause"].forEach(function(id){ document.getElementById(id).addEventListener("input", maStunden); });
  document.getElementById("maName").addEventListener("change", function(){ document.getElementById("maFehler").hidden = true; });
  function maAuswahl(){
    var sel = document.getElementById("maName"), vorher = sel.value, p = maCfg ? maCfg.p : "z", rows = maCfg ? maCfg.rows : ZEIT_ROWS;
    var belegt = rows.map(function(_, k){ return val(p+k+"name").trim().toLowerCase(); });
    var frei = bekannteNamen.filter(function(n){ return belegt.indexOf(n.toLowerCase()) < 0; });
    sel.textContent = "";
    var o0 = document.createElement("option"); o0.value = ""; o0.textContent = frei.length ? "– Mitarbeiter wählen –" : (bekannteNamen.length ? "Alle Mitarbeiter sind schon eingetragen" : "Namensliste wird geladen …"); sel.appendChild(o0);
    frei.forEach(function(n){ var o = document.createElement("option"); o.value = n; o.textContent = n; sel.appendChild(o); });
    sel.value = frei.indexOf(vorher) >= 0 ? vorher : "";
    document.getElementById("maOk").disabled = !frei.length;
  }
  function maOeffnen(cfg, zeile){
    maCfg = cfg; maZeile = zeile;
    var regie = cfg.p === "r";
    document.getElementById("maTitle").textContent = regie ? "Weiterer Mitarbeiter – Regie" : "Weiterer Mitarbeiter";
    document.getElementById("maSub").textContent = regie ? "Stunden sind von der ersten Zeile übernommen – bei Bedarf ändern." : "Zeiten sind von der ersten Zeile übernommen – bei Bedarf ändern.";
    document.getElementById("maZeit").hidden = regie; document.getElementById("maRegie").hidden = !regie;
    document.getElementById("maName").value = "";
    maAuswahl();
    document.getElementById("maBeginn").value = val("z0beginn");
    document.getElementById("maEnde").value = val("z0ende");
    document.getElementById("maPause").value = val("z0pause");
    document.getElementById("maRStd").value = val("r0std");
    document.getElementById("maDesc").value = "";
    document.getElementById("maFehler").hidden = true;
    maStunden(); namenLaden();
    maSheet.hidden = false;
    setTimeout(function(){ document.getElementById("maName").focus(); }, 50);
  }
  document.getElementById("maAbbr").addEventListener("click", function(){ maSheet.hidden = true; });
  document.getElementById("maOk").addEventListener("click", function(){
    var name = val("maName").trim(), fe = document.getElementById("maFehler"), p = maCfg.p, i = maZeile;
    if(!name){ fe.textContent = "Bitte einen Mitarbeiter aus der Liste wählen."; fe.hidden = false; return; }
    if(bekannteNamen.indexOf(name) < 0){ fe.textContent = "Nur Mitarbeiter aus der Liste sind möglich."; fe.hidden = false; return; }
    var doppelt = maCfg.rows.some(function(_, k){ return val(p+k+"name").trim().toLowerCase() === name.toLowerCase(); });
    if(doppelt){ fe.textContent = name + " ist schon eingetragen."; fe.hidden = false; return; }
    document.getElementById(p+i+"name").value = name;
    if(p === "z"){
      document.getElementById("z"+i+"beginn").value = val("maBeginn");
      document.getElementById("z"+i+"ende").value = val("maEnde");
      document.getElementById("z"+i+"pause").value = val("maPause");
    } else {
      document.getElementById("r"+i+"std").value = val("maRStd");
      document.getElementById("r"+i+"desc").value = val("maDesc").trim();
    }
    maSheet.hidden = true;
    recalcAll(); saveDraft();
    toast(name + " übernommen");
  });

  var zeitKopf = personenListe({ p:"z", rows:ZEIT_ROWS, listId:"zeitList", gefuellt:zeitGefuellt, felder:["beginn","ende","pause"], mitDesc:false, vorschau:zeitVorschau });
  var regieKopf = personenListe({ p:"r", rows:REGIE_ROWS, listId:"regieList", gefuellt:regieGefuellt, felder:["std"], mitDesc:true, vorschau:regieVorschau });
  var calcZeitRowBasis = calcZeitRow;
  calcZeitRow = function(i){ var h = calcZeitRowBasis(i); zeitKopf(i); return h; };
  var calcRegieRowBasis = calcRegieRow;
  calcRegieRow = function(i){ var h = calcRegieRowBasis(i); regieKopf(i); return h; };
  function meinenNamenEintragen(){
    var n = meinName(), neu = false;
    ["z0name", "r0name"].forEach(function(id){ var f = document.getElementById(id); if(f && !f.value.trim() && n){ f.value = n; neu = true; } });
    if(neu) recalcAll();
  }
  document.getElementById("resetBtn").addEventListener("click", function(){ setTimeout(meinenNamenEintragen, 0); });
  (function(){
    var sec = document.querySelector('[data-screen="auftrag"]'); if(!sec) return;
    var b = document.createElement("button"); b.type = "button"; b.className = "ghost-btn reset-unten"; b.id = "resetBtnAuftrag"; b.textContent = "Formular zurücksetzen";
    var t;
    b.addEventListener("click", function(){
      if(b.getAttribute("data-armed") !== "1"){
        b.setAttribute("data-armed", "1"); b.textContent = "Wirklich zurücksetzen? Alle Eingaben gehen verloren – nochmals tippen";
        clearTimeout(t); t = setTimeout(function(){ b.removeAttribute("data-armed"); b.textContent = "Formular zurücksetzen"; }, 4000);
        return;
      }
      clearTimeout(t); b.removeAttribute("data-armed"); b.textContent = "Formular zurücksetzen";
      formularZuruecksetzen(); toast("Formular zurückgesetzt");
    });
    sec.appendChild(b);
  })();


  /* ---------- „Sonstiges“ ersetzt durch „Stunden“: Wochen- und Monatsübersicht des angemeldeten Mitarbeiters ---------- */
  var stdTab = document.querySelector('.tab[data-target="sonstiges"]'), stdScreen = document.querySelector('[data-screen="sonstiges"]');
  if(stdTab && stdScreen){
    // unterer Reiter: Abwesenheiten (Urlaub, Feiertag, Krankenstand, Schule)
    stdTab.querySelector(".lbl").textContent = "Abwesend";
    var ic = stdTab.querySelector("svg"); if(ic) ic.innerHTML = '<rect x="3" y="5" width="18" height="16" rx="2"/><path d="M3 10h18M8 3v4M16 3v4"/>';
    // Werkstattstunden wandern auf die Regie-Seite, der Rest von „Sonstiges“ entfällt
    var regieScreen = document.querySelector('[data-screen="regie"]'), wsListe = document.getElementById("wsList"), wsBtn = document.getElementById("addWsRow");
    if(regieScreen && wsListe && wsBtn){
      var wsTitel = document.createElement("div"); wsTitel.className = "screen-title ws-titel"; wsTitel.innerHTML = 'Werkstattstunden<span class="hint">Beginn · Ende · Tätigkeit</span>';
      regieScreen.appendChild(wsTitel); regieScreen.appendChild(wsListe); regieScreen.appendChild(wsBtn);
      var altTitel = wsListe.previousElementSibling; if(altTitel && altTitel.classList && altTitel.classList.contains("sub-title")) altTitel.remove();
      [].forEach.call(stdScreen.querySelectorAll(".sub-title"), function(t){ if(/Werkstatt/.test(t.textContent)) t.remove(); });
    }
    [].forEach.call(stdScreen.children, function(c){ c.hidden = true; c.style.display = "none"; });
    var box = document.createElement("div"); box.id = "stdBox";
    box.innerHTML =
      '<div class="screen-title">Meine Stunden<span class="hint" id="stdHint">aus Nachweisen und Einträgen des Büros</span></div>' +
      '<div class="std-seg"><button type="button" data-std="woche">Woche</button><button type="button" data-std="monat">Monat</button></div>' +
      '<div class="std-nav"><button type="button" id="stdPrev" aria-label="Zurück">‹</button><b id="stdLabel"></b><button type="button" id="stdNext" aria-label="Weiter">›</button></div>' +
      '<div class="std-kacheln" id="stdKacheln"></div>' +
      '<div class="std-tab" id="stdListe"></div>' +
      '<div class="std-info" id="stdInfo"></div>';
    // „Meine Stunden“ als Fenster, geöffnet über den Knopf oben rechts
    var stdSheet = document.createElement("div"); stdSheet.className = "sheet-backdrop"; stdSheet.id = "stdSheet"; stdSheet.hidden = true;
    var stdInner = document.createElement("div"); stdInner.className = "sheet std-sheet"; stdInner.setAttribute("role", "dialog");
    stdInner.appendChild(box);
    var stdZu = document.createElement("button"); stdZu.type = "button"; stdZu.className = "ghost-btn"; stdZu.textContent = "Schließen";
    stdZu.addEventListener("click", function(){ stdSheet.hidden = true; });
    stdInner.appendChild(stdZu); stdSheet.appendChild(stdInner); document.body.appendChild(stdSheet);
    stdSheet.addEventListener("click", function(e){ if(e.target === stdSheet) stdSheet.hidden = true; });
    var stdTop = document.createElement("button"); stdTop.type = "button"; stdTop.className = "icon-btn std-top"; stdTop.id = "stdTopBtn";
    stdTop.setAttribute("aria-label", "Meine Stunden"); stdTop.title = "Meine Stunden";
    stdTop.innerHTML = '<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M4 20V10M10 20V4M16 20v-7M21 20H3"/></svg><span>Stunden</span>';
    var pdfB = document.getElementById("pdfBtn"); pdfB.parentNode.insertBefore(stdTop, pdfB); pdfB.hidden = true; pdfB.style.display = "none";   // PDF über „Signatur“
    stdTop.addEventListener("click", function(){ stdSheet.hidden = false; stdLaden(); });
    // Abwesenheits-Formular
    function abwKarte(k, titel, mitHaken){
      return '<div class="abw-karte" id="abwK' + k + '">' +
        (mitHaken ? '<label class="abw-kopf"><input type="checkbox" id="abw' + k + 'An"><b>' + titel + '</b></label>' : '<div class="abw-t">' + titel + '</div>') +
        '<div class="grid2 abw-vb"' + (mitHaken ? ' hidden' : '') + '><label class="field"><span class="cap">von</span><input type="date" id="abw' + k + 'Von"></label><label class="field"><span class="cap">bis</span><input type="date" id="abw' + k + 'Bis"></label></div>' +
        '<div class="abw-info" id="abw' + k + 'Info"></div></div>';
    }
    var abw = document.createElement("div"); abw.id = "abwBox";
    abw.innerHTML =
      '<div class="screen-title">Abwesenheit<span class="hint" id="abwHint">gilt für den Tag des Nachweises</span></div>' +
      abwKarte("Url", "Urlaub", true) + abwKarte("Kr", "Krankenstand", true) + abwKarte("Sc", "Schule", true) +
      '<label class="abw-check"><input type="checkbox" id="abwFeiertag"><span><b>Feiertag</b><small class="abw-tag"></small></span></label>' +
      '<div class="abw-karte" id="abwKFz"><label class="abw-kopf"><input type="checkbox" id="abwFortz"><span><b>Andere Fortzahlung</b><small class="abw-tag"></small></span></label>' +
        '<div class="abw-fz" hidden><label class="field"><span class="cap">Stunden</span><input type="text" id="abwFortzStd" inputmode="decimal" autocomplete="off" placeholder="z. B. 8"></label></div>' +
        '<div class="abw-info" id="abwFzInfo"></div></div>' +
      '<div class="std-info">Wird mit dem Nachweis ans Büro gesendet. Ein Nachweis nur mit Abwesenheit ist möglich. Von–bis zählt nur Montag bis Freitag ohne Feiertage.</div>';
    stdScreen.appendChild(abw);
  }
  var stdStand = { modus:"woche", ref:new Date() };
  try{ var gs = JSON.parse(lsGet("arbeitsnachweis-stunden-ansicht") || "null"); if(gs && gs.modus) stdStand.modus = gs.modus; }catch(e){}
  var STD_WT = ["So","Mo","Di","Mi","Do","Fr","Sa"], STD_MON = ["Jänner","Februar","März","April","Mai","Juni","Juli","August","September","Oktober","November","Dezember"];
  var STD_ABW = { krankenstand:"Krankenstand", urlaub:"Urlaub", schule:"Schule", feiertag:"Feiertag" };
  function isoD(d){ return d.getFullYear() + "-" + String(d.getMonth()+1).padStart(2,"0") + "-" + String(d.getDate()).padStart(2,"0"); }
  function stdKw(d){ var t = new Date(Date.UTC(d.getFullYear(), d.getMonth(), d.getDate())); var n = t.getUTCDay() || 7; t.setUTCDate(t.getUTCDate() + 4 - n); var j1 = new Date(Date.UTC(t.getUTCFullYear(), 0, 1)); return Math.ceil(((t - j1) / 864e5 + 1) / 7); }
  function stdZeitraum(){
    var r = stdStand.ref;
    if(stdStand.modus === "woche"){ var m = new Date(r.getFullYear(), r.getMonth(), r.getDate() - ((r.getDay() + 6) % 7)), so = new Date(m.getFullYear(), m.getMonth(), m.getDate() + 6);
      return { von:isoD(m), bis:isoD(so), label:"KW " + stdKw(m) + " · " + fmtD(isoD(m)).slice(0, 6) + " – " + fmtD(isoD(so)) }; }
    var a = new Date(r.getFullYear(), r.getMonth(), 1), e = new Date(r.getFullYear(), r.getMonth() + 1, 0);
    return { von:isoD(a), bis:isoD(e), label:STD_MON[r.getMonth()] + " " + r.getFullYear() };
  }
  function stdH(n){ return (Math.round((Number(n) || 0) * 100) / 100).toLocaleString("de-AT", { minimumFractionDigits:1, maximumFractionDigits:2 }); }
  function stdLaden(){
    if(!document.getElementById("stdBox")) return;
    var z = stdZeitraum(), liste = document.getElementById("stdListe"), info = document.getElementById("stdInfo");
    document.querySelectorAll("[data-std]").forEach(function(b){ b.classList.toggle("an", b.getAttribute("data-std") === stdStand.modus); });
    document.getElementById("stdLabel").textContent = z.label;
    liste.textContent = "Lädt …"; info.textContent = "";
    var key = "arbeitsnachweis-stunden-" + z.von + "-" + z.bis;
    function zeigen(rows, offline){
      var tage = {}, d = new Date(z.von + "T12:00:00"), ende = new Date(z.bis + "T12:00:00"), heute = isoD(new Date());
      for(; d <= ende; d.setDate(d.getDate() + 1)) tage[isoD(d)] = { arbeit:0, regie:0, werk:0, abw:[], fortz:0, zulage:0, kunden:[] };
      var s = { arbeit:0, regie:0, werk:0, fortz:0, zulage:0, abw:{} };
      rows.forEach(function(r){
        var t = tage[r.tag]; if(!t) return; var m = Number(r.menge) || 0;
        if(r.art === "arbeitszeit"){ t.arbeit += m; s.arbeit += m; if(r.info && t.kunden.indexOf(r.info) < 0) t.kunden.push(r.info); }
        else if(r.art === "regie"){ t.regie += m; s.regie += m; }
        else if(r.art === "werkstatt"){ t.werk += m; s.werk += m; }
        else if(STD_ABW[r.art]){ if(t.abw.indexOf(STD_ABW[r.art]) < 0){ t.abw.push(STD_ABW[r.art]); s.abw[r.art] = (s.abw[r.art] || 0) + 1; } }
        else if(r.art === "fortzahlung"){ t.fortz += m; s.fortz += m; }
        else if(r.art === "zulage"){ t.zulage += 1; s.zulage += 1; }
      });
      var k = document.getElementById("stdKacheln");
      k.innerHTML = "";
      [["Arbeitszeit", stdH(s.arbeit) + " Std."], ["Regie", stdH(s.regie) + " Std."], ["Werkstatt", stdH(s.werk) + " Std."],
       ["Abwesend", Object.keys(s.abw).reduce(function(a, x){ return a + s.abw[x]; }, 0) + " Tage"]].forEach(function(x){
        var e = document.createElement("div"); e.className = "std-k"; e.innerHTML = "<span></span><b></b>"; e.firstChild.textContent = x[0]; e.lastChild.textContent = x[1]; k.appendChild(e);
      });
      liste.textContent = "";
      var kopf = document.createElement("div"); kopf.className = "std-z std-kopf"; kopf.innerHTML = "<span>Tag</span><span>Arbeit</span><span>Regie</span><span>Sonstiges</span>"; liste.appendChild(kopf);
      Object.keys(tage).forEach(function(tag){
        var t = tage[tag], wd = new Date(tag + "T12:00:00").getDay();
        var leer = !t.arbeit && !t.regie && !t.werk && !t.abw.length && !t.fortz && !t.zulage;
        if(stdStand.modus === "monat" && leer && (wd === 0 || wd === 6)) return;
        var z1 = document.createElement("div"); z1.className = "std-z" + (wd === 0 || wd === 6 ? " we" : "") + (tag === heute ? " heute" : "") + (leer ? " leer" : "");
        var sonst = [t.werk ? "Werkstatt " + stdH(t.werk) : "", t.abw.join(", "), t.fortz ? "Fortz. " + stdH(t.fortz) : "", t.zulage ? "Zulage" : ""].filter(Boolean).join(" · ");
        var c = [STD_WT[wd] + " " + fmtD(tag).slice(0, 6), t.arbeit ? stdH(t.arbeit) : "–", t.regie ? stdH(t.regie) : "–", sonst];
        c.forEach(function(x, i){ var sp = document.createElement("span"); sp.textContent = x; if(i === 0 && t.kunden.length){ var kd = document.createElement("small"); kd.textContent = t.kunden.join(", "); sp.appendChild(kd); } z1.appendChild(sp); });
        liste.appendChild(z1);
      });
      var fuss = document.createElement("div"); fuss.className = "std-z std-fuss";
      ["Summe", stdH(s.arbeit), stdH(s.regie), [s.werk ? "Werkstatt " + stdH(s.werk) : "", Object.keys(s.abw).map(function(a){ return s.abw[a] + "× " + STD_ABW[a]; }).join(", "), s.fortz ? "Fortz. " + stdH(s.fortz) : "", s.zulage ? s.zulage + "× Zulage" : ""].filter(Boolean).join(" · ")]
        .forEach(function(x){ var sp = document.createElement("span"); sp.textContent = x; fuss.appendChild(sp); });
      liste.appendChild(fuss);
      info.textContent = offline ? "Kein Netz – zuletzt geladener Stand." : "Werkstatt, Urlaub, Krankenstand usw. trägt das Büro ein. Fehlt etwas, bitte im Büro melden.";
    }
    if(!sbc || !account.user){ liste.textContent = "Bitte anmelden."; return; }
    sbc.rpc("meine_stunden", { p_von:z.von, p_bis:z.bis }).then(function(r){
      if(r.error){
        var alt = null; try{ alt = JSON.parse(lsGet(key) || "null"); }catch(e){}
        if(alt) zeigen(alt, true); else { liste.textContent = /meine_stunden|function/i.test(r.error.message) ? "Die Übersicht wird vom Büro gerade eingerichtet." : "Übersicht nicht erreichbar – kein Netz?"; }
        return;
      }
      lsSet(key, JSON.stringify(r.data || [])); zeigen(r.data || [], false);
    }, function(){ var alt = null; try{ alt = JSON.parse(lsGet(key) || "null"); }catch(e){} if(alt) zeigen(alt, true); else liste.textContent = "Übersicht nicht erreichbar – kein Netz?"; });
  }
  /* Abwesenheiten: im Entwurf mitspeichern, beim Senden als Abwesenheiten mitschicken */
  var ABW_IDS = ["abwUrlAn","abwUrlVon","abwUrlBis","abwKrAn","abwKrVon","abwKrBis","abwScAn","abwScVon","abwScBis","abwFeiertag","abwFortz","abwFortzStd"];
  var ABW_ZR = [{ k:"Url", art:"urlaub", name:["Urlaubstag","Urlaubstage"], haken:true }, { k:"Kr", art:"krankenstand", name:["Krankenstandstag","Krankenstandstage"], haken:true }, { k:"Sc", art:"schule", name:["Schultag","Schultage"], haken:true }];
  function abwLesen(){ var o = {}; ABW_IDS.forEach(function(id){ var f = document.getElementById(id); if(f) o[id] = f.type === "checkbox" ? f.checked : f.value; }); return o; }
  function abwSetzen(o){
    o = o || {};
    if(o.abwUrlVon && o.abwUrlAn === undefined){ o.abwUrlAn = true; }
    if(o.abwKrank && !o.abwKrAn){ o.abwKrAn = true; } if(o.abwSchule && !o.abwScAn){ o.abwScAn = true; }   // ältere Entwürfe
    ABW_IDS.forEach(function(id){ var f = document.getElementById(id); if(!f) return; if(f.type === "checkbox") f.checked = !!o[id]; else f.value = o[id] || ""; });
    abwAnzeigen();
  }
  // Österreichische gesetzliche Feiertage (zählen nicht als Abwesenheitstag)
  function feiertageAT(j){
    var a = j % 19, b = Math.floor(j / 100), c = j % 100, d = Math.floor(b / 4), e = b % 4, f = Math.floor((b + 8) / 25), g = Math.floor((b - f + 1) / 3),
        h = (19 * a + b - d - g + 15) % 30, i = Math.floor(c / 4), k = c % 4, l = (32 + 2 * e + 2 * i - h - k) % 7, m = Math.floor((a + 11 * h + 22 * l) / 451),
        mon = Math.floor((h + l - 7 * m + 114) / 31), tag = ((h + l - 7 * m + 114) % 31) + 1, ostern = new Date(j, mon - 1, tag, 12);
    var plus = function(n){ var x = new Date(ostern); x.setDate(x.getDate() + n); return isoD(x); };
    return ["01-01","01-06","05-01","08-15","10-26","11-01","12-08","12-25","12-26"].map(function(x){ return j + "-" + x; }).concat([plus(1), plus(39), plus(50), plus(60)]);
  }
  function abwTage(k){
    var o = abwLesen(), von = o["abw" + k + "Von"], bis = o["abw" + k + "Bis"] || von, out = [];
    if(!o["abw" + k + "An"]) return out;
    if(von && bis >= von){
      var a = new Date(von + "T12:00:00"), b = new Date(bis + "T12:00:00"), ft = feiertageAT(a.getFullYear()).concat(feiertageAT(b.getFullYear()));
      for(var d = new Date(a), n = 0; d <= b && n < 120; d.setDate(d.getDate() + 1), n++){ var s = isoD(d); if(d.getDay() !== 0 && d.getDay() !== 6 && ft.indexOf(s) < 0) out.push(s); }
    }
    return out;
  }
  function abwAnzeigen(){
    if(!document.getElementById("abwBox")) return;
    var dat = val("datum"), o = abwLesen();
    var fzK = document.getElementById("abwKFz"); fzK.classList.toggle("an", !!o.abwFortz); fzK.querySelector(".abw-fz").hidden = !o.abwFortz;
    var fzStd = parseFloat(String(o.abwFortzStd || "").replace(",", ".")) || 0;
    document.getElementById("abwFzInfo").textContent = o.abwFortz ? (fzStd > 24 ? "Höchstens 24 Stunden pro Tag." : fzStd > 0 ? fmtStdAbw(fzStd) + " Stunden am " + (dat ? fmtD(dat) : "Tag des Nachweises") : "Bitte Stunden eintragen.") : "";
    document.querySelectorAll("#abwBox .abw-tag").forEach(function(s){ s.textContent = dat ? " am " + fmtD(dat) : " – bitte Datum im Reiter Auftrag eintragen"; });
    ABW_ZR.forEach(function(z){
      var an = !z.haken || o["abw" + z.k + "An"], karte = document.getElementById("abwK" + z.k), info = document.getElementById("abw" + z.k + "Info");
      karte.querySelector(".abw-vb").hidden = !an; karte.classList.toggle("an", !!(z.haken && an));
      var von = o["abw" + z.k + "Von"], bis = o["abw" + z.k + "Bis"], t = abwTage(z.k);
      if(!an) info.textContent = "";
      else if(von && bis && bis < von) info.textContent = "„bis“ liegt vor „von“ – bitte prüfen.";
      else if(von && !t.length) info.textContent = "Kein Arbeitstag im Zeitraum (Wochenende oder Feiertag).";
      else info.textContent = t.length ? t.length + " " + z.name[t.length === 1 ? 0 : 1] + " (Mo–Fr, ohne Feiertage)" : "";
    });
  }
  function fmtStdAbw(h){ return String(Math.round(h * 100) / 100).replace(".", ","); }
  var fzFeld = document.getElementById("abwFortzStd"); if(fzFeld) fzFeld.addEventListener("input", function(){ abwAnzeigen(); saveDraft(); });
  ABW_IDS.forEach(function(id){ var f = document.getElementById(id); if(f) f.addEventListener("change", function(){
    if(id === "abwFortz" && f.checked){ setTimeout(function(){ var s = document.getElementById("abwFortzStd"); s.focus(); try{ s.select(); }catch(e){} }, 50); }
    var m = /^abw(Url|Kr|Sc)(An|Von)$/.exec(id);
    if(m && m[2] === "An" && f.checked){ var v = document.getElementById("abw" + m[1] + "Von"), b = document.getElementById("abw" + m[1] + "Bis"); if(!v.value) v.value = val("datum"); if(!b.value) b.value = v.value; }
    if(m && m[2] === "Von" && f.value){ var bb = document.getElementById("abw" + m[1] + "Bis"); if(!bb.value || bb.value < f.value) bb.value = f.value; }
    abwAnzeigen(); saveDraft();
  }); });
  var saveDraftBasis = saveDraft;
  saveDraft = function(){
    saveDraftBasis();
    try{ var d = JSON.parse(lsGet(STORAGE_KEY) || "null"); if(d){ d.abwNeu = abwLesen(); lsSet(STORAGE_KEY, JSON.stringify(d)); } }catch(e){}
  };
  // Kopf-Felder waren direkt an die alte Speicherfunktion gebunden – umhängen, damit Abwesenheiten beim Tippen nicht verloren gehen
  headerIds.forEach(function(id){ var f = document.getElementById(id); if(f){ f.removeEventListener("input", saveDraftBasis); f.addEventListener("input", function(){ saveDraft(); }); } });
  var restoreDraftBasis = restoreDraft;
  restoreDraft = function(){
    var r = restoreDraftBasis.apply(this, arguments);
    try{ var d = JSON.parse(lsGet(STORAGE_KEY) || "null"); abwSetzen(d && d.abwNeu); }catch(e){ abwSetzen(null); }
    return r;
  };
  document.getElementById("resetBtn").addEventListener("click", function(){ if(this.getAttribute("data-armed") !== "1") abwSetzen(null); });
  var datumFeld = document.getElementById("datum"); if(datumFeld) datumFeld.addEventListener("change", abwAnzeigen);
  if(stdTab){
    stdTab.addEventListener("click", function(){ abwAnzeigen(); });
    document.querySelectorAll("[data-std]").forEach(function(b){ b.addEventListener("click", function(){ stdStand.modus = b.getAttribute("data-std"); lsSet("arbeitsnachweis-stunden-ansicht", JSON.stringify({ modus:stdStand.modus })); stdLaden(); }); });
    document.getElementById("stdPrev").addEventListener("click", function(){ var r = stdStand.ref; stdStand.ref = stdStand.modus === "woche" ? new Date(r.getFullYear(), r.getMonth(), r.getDate() - 7) : new Date(r.getFullYear(), r.getMonth() - 1, 1); stdLaden(); });
    document.getElementById("stdNext").addEventListener("click", function(){ var r = stdStand.ref; stdStand.ref = stdStand.modus === "woche" ? new Date(r.getFullYear(), r.getMonth(), r.getDate() + 7) : new Date(r.getFullYear(), r.getMonth() + 1, 1); stdLaden(); });
    document.getElementById("stdLabel").addEventListener("click", function(){ stdStand.ref = new Date(); stdLaden(); });
  }

  /* Werkstatt-Zeilen: Name nur aus der Namensliste, eigener Name vorbelegt */
  (function(){
    var wl = document.getElementById("wsList"); if(!wl) return;
    function einrichten(card){
      var f = card.querySelector('input[id$="name"]'); if(!f || f.getAttribute("data-ws-ok")) return;
      f.setAttribute("data-ws-ok", "1"); f.setAttribute("list", "maNamen"); f.placeholder = "Mitarbeiter wählen"; f.autocomplete = "off";
      // eigener Name erst, wenn eine Zeit eingetragen wird (leere Zeile bleibt leer)
      card.querySelectorAll('input[type="time"]').forEach(function(t){ t.addEventListener("input", function(){ if(!f.value.trim() && meinName()){ f.value = meinName(); recalcAll(); } }); });
      f.addEventListener("change", function(){
        var v = f.value.trim(); if(!v) return;
        var treffer = bekannteNamen.filter(function(n){ return n.toLowerCase() === v.toLowerCase(); })[0];
        if(treffer){ f.value = treffer; } else if(bekannteNamen.length){ f.value = meinName(); toast("Nur Mitarbeiter aus der Liste sind möglich", true); }
        recalcAll(); saveDraft();
      });
      f.addEventListener("focus", function(){ namenLaden(); });
    }
    [].forEach.call(wl.children, einrichten);
    new MutationObserver(function(m){ m.forEach(function(x){ [].forEach.call(x.addedNodes, function(n){ if(n.nodeType === 1) einrichten(n); }); }); }).observe(wl, { childList:true });
    // Druckansicht: Werkstatt-Tabelle nur wenn etwas eingetragen ist
    window.addEventListener("beforeprint", function(){ var t = document.getElementById("psWsBody"); if(t) t.closest("table").classList.toggle("ws-leer", !wsRows().length); });
  })();

  /* ---------- Meine Nachweise ---------- */
  var STATUS = { eingereicht:"Im Büro", korrektur:"Zur Korrektur", freigegeben:"Freigegeben", scan:"Vom Scan – prüfen" };
  function eintrag(titel, datum, status, statusText, extra){
    var it = document.createElement("div"); it.className = "my-item";
    var row = document.createElement("div"); row.className = "row";
    var t = document.createElement("span"); t.className = "t"; t.textContent = titel || "(ohne Auftraggeber)";
    var s = document.createElement("span"); s.className = "st " + status; s.textContent = statusText;
    row.appendChild(t); row.appendChild(s); it.appendChild(row);
    var dd = document.createElement("span"); dd.className = "d"; dd.textContent = fmtD(datum); it.appendChild(dd);
    (extra || []).forEach(function(x){ it.appendChild(x); });
    return it;
  }
  function bearbeitbarBis(n){ var d = new Date(n.created_at); return new Date(d.getFullYear(), d.getMonth(), d.getDate() + 1, 9, 0, 0); }
  function fmtBis(iso){ var d = new Date(iso); return d.toLocaleDateString("de-AT", { weekday:"short", day:"2-digit", month:"2-digit" }) + " 9:00 Uhr"; }
  function nachtragMoeglich(n){ return n.status === "eingereicht" && !n.bearbeitet_am && n.created_at && Date.now() < bearbeitbarBis(n).getTime(); }
  var meineDaten = [];
  function meineZeigen(){
    var list = document.getElementById("myList"), q = (document.getElementById("mySuche").value || "").trim().toLowerCase();
    list.textContent = "";
    var zeilen = meineDaten.filter(function(x){ return !q || x.such.indexOf(q) >= 0; });
    if(!zeilen.length){ var e = document.createElement("div"); e.className = "my-leer"; e.textContent = meineDaten.length ? "Nichts gefunden." : "Noch keine Nachweise gesendet."; list.appendChild(e); return; }
    zeilen.forEach(function(x){ list.appendChild(x.el); });
  }
  document.getElementById("mySuche").addEventListener("input", meineZeigen);
  document.getElementById("mySub").textContent = "Die letzten 100 Nachweise · gesendete bis 9:00 Uhr am Folgetag änderbar und löschbar";
  function meineZeile(o){
    // o: { datum, titel, nr, status, statusText, pdf (fn), extra: [] }
    var z = document.createElement("div"); z.className = "my-z";
    var d = document.createElement("span"); d.className = "my-d"; d.textContent = fmtD(o.datum).slice(0, 6) + String(o.datum || "").slice(2, 4);
    var t = document.createElement("span"); t.className = "my-t";
    var tt = document.createElement("span"); tt.className = "my-tt"; tt.textContent = o.titel || "(ohne Auftraggeber)"; t.appendChild(tt);
    if(o.nr){ var nr = document.createElement("span"); nr.className = "my-nr"; nr.textContent = o.nr; t.appendChild(nr); }
    var s = document.createElement("span"); s.className = "st " + o.status; s.textContent = o.statusText;
    z.appendChild(d); z.appendChild(t); z.appendChild(s);
    if(o.pdf) z.appendChild(o.pdf); else { var leer = document.createElement("span"); leer.className = "my-pdf-leer"; z.appendChild(leer); }
    if(o.extra && o.extra.length){ var ex = document.createElement("div"); ex.className = "my-ex"; o.extra.forEach(function(x){ ex.appendChild(x); }); z.appendChild(ex); }
    return z;
  }
  function abgelehntLaden(o){
    parken().then(function(){
      formularZuruecksetzen();
      if(o.payload.daten){ lsSet(STORAGE_KEY, JSON.stringify(o.payload.daten)); restoreDraft(); }
      photos = (o.fotosDaten || []).slice(); renderPhotos(); savePhotos();
      Object.keys(CAL_KEYS).forEach(renderCal); recalcAll();
      lsSet(CLIENT_KEY, o.client_id); lsSet(SENT_KEY, null);
      lsSet(KORR_KEY, o.korr || null); lsSet(SA_KEY, o.sa || null); lsSet(BA_KEY, o.ba || null);
      zeigeKorrektur(); zeigeAuftrag(); saveDraft();
      return obDel(o.client_id);
    }).then(function(){
      zeigeAusgang();
      document.getElementById("mySheet").hidden = true; showScreen("zeiten");
      toast("Nachweis geladen – bitte die Zeiten korrigieren und erneut senden", false);
    });
  }
  function nachLoeschen(clientId){
    // ist genau dieser Nachweis gerade im Formular oder zwischengespeichert, auch dort entfernen
    var p = parkLoeschen("korr:" + clientId);
    if(lsGet(CLIENT_KEY) === clientId){ formularZuruecksetzen(); }
    return p;
  }
  function loeschKnopf(fn, frage){
    var b = document.createElement("button"); b.type = "button"; b.className = "my-btn loeschen"; b.textContent = "Löschen";
    var t;
    b.addEventListener("click", function(){
      if(b.getAttribute("data-armed") !== "1"){
        b.setAttribute("data-armed", "1"); b.textContent = frage || "Wirklich löschen? Nochmals tippen";
        clearTimeout(t); t = setTimeout(function(){ b.removeAttribute("data-armed"); b.textContent = "Löschen"; }, 4000); return;
      }
      clearTimeout(t); b.disabled = true; b.textContent = "Wird gelöscht …";
      Promise.resolve().then(fn).then(function(){
        toast("Nachweis gelöscht");
        var z = b.closest(".my-z"); meineDaten = meineDaten.filter(function(x){ return x.el !== z; }); meineZeigen();
        korrekturZahl();
      }, function(e){
        b.disabled = false; b.removeAttribute("data-armed"); b.textContent = "Löschen";
        toast((e && e.message && !/fetch|network/i.test(e.message)) ? e.message : "Löschen nicht möglich – kein Netz?", true);
      });
    });
    return b;
  }
  function kleinKnopf(text, art, fn){
    var b = document.createElement("button"); b.type = "button"; b.className = "my-btn " + (art || ""); b.textContent = text;
    b.addEventListener("click", fn);  // ein angefangenes Formular wird dabei automatisch zwischengespeichert
    return b;
  }
  document.getElementById("myListBtn").addEventListener("click", function(){
    var list = document.getElementById("myList"); list.textContent = "Lädt …";
    document.getElementById("mySuche").value = "";
    document.getElementById("mySheet").hidden = false;
    Promise.all([obAll(), sbc.from("nachweise").select("id,client_id,datum,auftraggeber,auftragsnummer,serviceauftrag_id,baustellen_auftrag_id,status,bemerkung_verwaltung,daten,pdf_pfad,created_at,bearbeitet_am").eq("erstellt_von", account.user.id).order("datum", { ascending:false }).order("created_at", { ascending:false }).limit(100)])
      .then(function(res){
        meineDaten = [];
        res[0].forEach(function(o){
          var p = o.payload, ex = [];
          if(o.abgelehnt){
            var bm = document.createElement("div"); bm.className = "bem"; bm.textContent = o.abgelehnt.replace(/^.*?Doppelbuchung/, "Doppelbuchung"); ex.push(bm);
            ex.push(kleinKnopf("Zeiten korrigieren", "rot", function(){ abgelehntLaden(o); }));
          }
          ex.push(loeschKnopf(function(){ return obDel(o.client_id).then(function(){ zeigeAusgang(); return nachLoeschen(o.client_id); }); }, o.abgelehnt ? "" : "Noch nicht gesendet – wirklich löschen? Nochmals tippen"));
          meineDaten.push({ such:[p.auftraggeber, p.auftragsnummer, fmtD(p.datum), o.abgelehnt ? "abgelehnt" : "wartet"].join(" ").toLowerCase(),
            el: meineZeile({ datum:p.datum, titel:p.auftraggeber, nr:p.auftragsnummer, status:o.abgelehnt ? "korrektur" : "wartet", statusText:o.abgelehnt ? "Abgelehnt" : "Wartet auf Netz",
                             pdf: o.pdf ? oeffnenKnopf(function(){ return Promise.resolve(o.pdf); }, p.datum) : null, extra:ex }) });
        });
        if(res[1].error){ list.textContent = ""; var e = document.createElement("div"); e.className = "send-result err"; e.textContent = "Liste nicht erreichbar – kein Netz?"; list.appendChild(e); return; }
        (res[1].data || []).forEach(function(n){
          var extra = [];
          if(n.status === "scan"){
            var sh = document.createElement("div"); sh.className = "bem scan";
            var su = (n.daten && n.daten.scan && n.daten.scan.unsicher) || [];
            sh.textContent = "Vom gescannten Papierzettel gelesen – bitte Werte prüfen und senden." + (su.length ? " Unsicher: " + su.join("; ") : "");
            extra.push(sh);
            extra.push(kleinKnopf("Prüfen", "rot", function(){ korrekturLaden(n, "scan"); }));
          } else if(n.status === "korrektur"){
            if(n.bemerkung_verwaltung){ var b = document.createElement("div"); b.className = "bem"; b.textContent = "Büro: " + n.bemerkung_verwaltung; extra.push(b); }
            extra.push(kleinKnopf("Korrigieren", "rot", function(){ korrekturLaden(n, "korrektur"); }));
          } else if(nachtragMoeglich(n)){
            extra.push(kleinKnopf("Ändern – bis " + fmtBis(bearbeitbarBis(n)), "", function(){ korrekturLaden(n, "nachtrag"); }));
          }
          if(n.status === "korrektur" || n.status === "scan" || nachtragMoeglich(n)){
            extra.push(loeschKnopf(function(){
              return sbc.from("nachweise").delete().eq("id", n.id).select("id").then(function(r){
                if(r.error) throw r.error;
                if(!r.data || !r.data.length) throw new Error("Löschen nicht möglich – die Frist ist abgelaufen oder das Büro hat den Nachweis schon bearbeitet.");
                return nachLoeschen(n.client_id);
              });
            }));
          }
          var pdf = n.pdf_pfad ? oeffnenKnopf(function(){
            return sbc.storage.from("nachweise").download(n.pdf_pfad).then(function(x){ if(x.error || !x.data) throw x.error || new Error("leer"); return x.data; });
          }, n.datum) : null;
          meineDaten.push({ such:[n.auftraggeber, n.auftragsnummer, fmtD(n.datum), STATUS[n.status]].join(" ").toLowerCase(),
            el: meineZeile({ datum:n.datum, titel:n.auftraggeber, nr:n.auftragsnummer, status:n.status, statusText:STATUS[n.status] || n.status, pdf:pdf, extra:extra }) });
        });
        meineZeigen();
      });
  });
  function oeffnenKnopf(holen, datum){
    var b = document.createElement("button"); b.type = "button"; b.className = "my-pdf"; b.textContent = "PDF"; b.title = "PDF öffnen"; b.setAttribute("aria-label", "PDF öffnen");
    b.addEventListener("click", function(){
      b.disabled = true; b.textContent = "…";
      holen().then(function(blob){
        var name = "Arbeitsnachweis_" + String(datum || "").slice(0, 10) + ".pdf";
        if(AND && AND.handlePdf){
          return new Promise(function(ok, nein){
            var fr = new FileReader();
            fr.onload = function(){ var r = AND.handlePdf(String(fr.result).split(",")[1], name, "view"); if(r === "ok") ok(); else nein(new Error(r)); };
            fr.onerror = function(){ nein(fr.error); };
            fr.readAsDataURL(blob);
          });
        }
        var url = URL.createObjectURL(blob.type === "application/pdf" ? blob : new Blob([blob], { type:"application/pdf" }));
        var w = window.open(url, "_blank"); if(!w){ var a = document.createElement("a"); a.href = url; a.download = name; document.body.appendChild(a); a.click(); a.remove(); }
        setTimeout(function(){ URL.revokeObjectURL(url); }, 60000);
      }).then(function(){ b.disabled = false; b.textContent = "PDF"; }, function(){
        b.disabled = false; b.textContent = "PDF"; toast("PDF konnte nicht geöffnet werden – kein Netz?", true);
      });
    });
    return b;
  }
  document.getElementById("myClose").addEventListener("click", function(){ document.getElementById("mySheet").hidden = true; korrekturZahl(); });


  /* ---------- Pausen: Häkchen „Pause 1“, „Pause 2“, „Einkauf Jause“ (je 15 Min.) statt Minutenfeld ---------- */
  var PAUSEN = [["Pause 1", 15], ["Pause 2", 15], ["Einkauf Jause", 15]];
  function pauseHaken(inp){
    if(!inp || inp.getAttribute("data-haken")) return; inp.setAttribute("data-haken", "1");
    var box = document.createElement("div"); box.className = "pause-haken";
    var cbs = PAUSEN.map(function(pz){
      var l = document.createElement("label"), c = document.createElement("input"); c.type = "checkbox";
      l.appendChild(c); l.appendChild(document.createTextNode(" " + pz[0])); box.appendChild(l);
      c.addEventListener("change", function(){
        var min = cbs.reduce(function(s, x, k){ return s + (x.checked ? PAUSEN[k][1] : 0); }, 0);
        setze.call(inp, min ? String(min) : ""); inp.dispatchEvent(new Event("input", { bubbles:true }));
      });
      return c;
    });
    var d = Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, "value"), setze = d.set;
    function abgleichen(v){ var rest = parseFloat(v) || 0; cbs.forEach(function(c, k){ c.checked = rest >= PAUSEN[k][1]; if(c.checked) rest -= PAUSEN[k][1]; }); }
    // Wird der Wert von außen gesetzt (Entwurf laden, Zeile übernehmen), die Häkchen nachziehen
    Object.defineProperty(inp, "value", { configurable:true, get:function(){ return d.get.call(inp); }, set:function(v){ setze.call(inp, v); abgleichen(v); } });
    inp.hidden = true; inp.parentNode.appendChild(box); abgleichen(inp.value);
    var cap = inp.parentNode.querySelector(".cap"); if(cap) cap.textContent = "Pause";
  }
  ZEIT_ROWS.forEach(function(_, i){ pauseHaken(document.getElementById("z" + i + "pause")); });
  pauseHaken(document.getElementById("maPause"));

  /* ---------- Meine Aufträge (Serviceaufträge vom Büro) ---------- */
  var SA_ST = { offen:"Offen", in_bearbeitung:"In Bearbeitung" };
  function aussenOeffnen(url){ try{ if(AND && AND.openUrl){ AND.openUrl(url); return; } }catch(e){} window.open(url, "_blank"); }
  function fmtTerminApp(t){ if(!t) return ""; var d = new Date(t); return d.toLocaleDateString("de-AT") + ", " + d.toLocaleTimeString("de-AT", { hour:"2-digit", minute:"2-digit" }) + " Uhr"; }
  function zeigeAuftrag(){
    var a = aktSa();
    document.getElementById("saBanner").hidden = !a;
    ["auftraggeber", "auftragsnr"].forEach(function(id){
      var f = document.getElementById(id); if(!f) return;
      f.readOnly = !!a; f.classList.toggle("gesperrt", !!a);
      f.title = a ? "Vom Serviceauftrag vorgegeben – nur im Büro änderbar" : "";
      if(a){ var soll = id === "auftraggeber" ? a.kunde : a.nummer; if(soll && f.value !== soll){ f.value = soll; } }
    });
    if(a){ document.getElementById("saBannerTitel").textContent = "Serviceauftrag " + a.nummer; document.getElementById("saBannerText").textContent = a.kunde + (a.adresse ? ", " + a.adresse : "") + " – dieser Nachweis wird dem Auftrag zugeordnet."; }
    var b = a ? null : aktBa(), sb_ = document.getElementById("saBanner");
    sb_.classList.toggle("ba-banner", !!b);
    farbeVomNachweis();
    if(b){ sb_.hidden = false; document.getElementById("saBannerTitel").textContent = "Baustellen-Auftrag" + (b.nummer ? " " + b.nummer : ""); document.getElementById("saBannerText").textContent = b.auftraggeber + (b.adresse ? ", " + b.adresse : "") + " – dieser Nachweis wird dem Auftrag zugeordnet."; }
  }
  // Farbe der App: Serviceauftrag grün, Baustellen-Auftrag blau, freier Nachweis Firmenblau (dunkel).
  // Wechselt sofort beim Antippen des Reiters oben; beim Schließen ohne Auswahl zurück zur Farbe des offenen Nachweises.
  function appFarbe(m){
    var ph = document.querySelector(".phone");
    if(ph){ ph.classList.toggle("modus-sa", m === "sa"); ph.classList.toggle("modus-ba", m === "ba"); }
    ["saBtn", "baBtn"].forEach(function(id){ var x = document.getElementById(id); if(x) x.classList.toggle("an", (id === "saBtn" && m === "sa") || (id === "baBtn" && m === "ba")); });
    try{ var tc = document.querySelector('meta[name="theme-color"]'); if(tc) tc.content = m === "sa" ? "#1d4d32" : m === "ba" ? "#1a5a9c" : "#0d2c3e"; }catch(e){}
  }
  // oben gewählter Reiter: "sa" Serviceauftrag, "ba" Baustelle, "" Grundanzeige – bleibt über einen Neustart der App erhalten
  var MODUS_KEY = "arbeitsnachweis-modus", wahlModus = lsGet(MODUS_KEY) || "";
  function setModus(m){ wahlModus = m || ""; lsSet(MODUS_KEY, wahlModus || null); }
  function farbeVomNachweis(){ modusAnzeigen(); }
  // Reiter oben: wechselt nur die Art (Farbe, Vorschläge) – kein Fenster. Nochmal antippen = zurück zur Grundanzeige.
  function modusAnzeigen(){
    appFarbe(aktSa() ? "sa" : aktBa() ? "ba" : wahlModus);
    var af = document.getElementById("auftraggeber");
    if(af) af.placeholder = wahlModus === "sa" ? "Serviceauftrag suchen: Kunde, Nummer …" : wahlModus === "ba" ? "Baustellen-Auftrag suchen: Auftraggeber, Nummer …" : "Name / Firma";
    var an = document.getElementById("auftragsnr");
    if(an) an.placeholder = wahlModus ? "Nr. tippen" : "optional";
  }
  // Reiter oben: beginnt immer mit einem leeren Formular der gewählten Art (kein Fenster).
  // Ein angefangener Nachweis wird vorher zwischengespeichert und kommt zurück, wenn derselbe Auftrag wieder gewählt wird.
  // Nochmal auf denselben Reiter = zurück zur Grundanzeige.
  // Hat der Monteur etwas eingetragen? (Datum und der eigene Name in der ersten Zeile zählen nicht)
  function eigeneEingaben(){
    if(photos.length) return true;
    var ja = false;
    document.querySelectorAll('.screens input[type=text], .screens textarea, .screens input[type=time], .screens input[type=number]').forEach(function(f){ if(!/^(datum|[a-z]0name)$/.test(f.id) && f.value && f.value.trim()) ja = true; });
    return ja || Object.keys(CAL_KEYS).some(function(k){ return (calSel[k] || []).length; });
  }
  function tabWaehlen(m){
    var neu = wahlModus === m && !aktSa() && !aktBa() ? "" : m;
    var leeren = eigeneEingaben() || aktSa() || aktBa() || lsGet(KORR_KEY);
    (leeren ? parken() : Promise.resolve(false)).then(function(geparkt){
      if(leeren){ lsSet(SA_KEY, null); lsSet(BA_KEY, null); formularZuruecksetzen(); }
      setModus(neu); zeigeAuftrag(); modusAnzeigen(); showScreen("auftrag"); window.scrollTo(0, 0);
      if(geparkt) toast("Voriger Nachweis zwischengespeichert – leeres Formular");
    });
  }
  // Abbrechen: zweimal tippen (Rückfrage ohne Dialog, der in der Android-App nicht erscheint)
  function nachweisAbbrechen(btn){
    if((eigeneEingaben() || aktSa() || aktBa()) && btn && btn.getAttribute("data-armed") !== "1"){
      btn.setAttribute("data-armed", "1"); btn.textContent = "Wirklich? Nochmal tippen";
      setTimeout(function(){ btn.removeAttribute("data-armed"); btn.textContent = "Abbrechen"; }, 4000);
      return;
    }
    if(btn){ btn.removeAttribute("data-armed"); btn.textContent = "Abbrechen"; }
    parkLoeschen(parkSchluessel());
    lsSet(SA_KEY, null); lsSet(BA_KEY, null);
    formularZuruecksetzen();
    setModus(""); zeigeAuftrag(); modusAnzeigen(); showScreen("auftrag");
    window.scrollTo(0, 0); toast("Abgebrochen – leerer Nachweis");
  }
  document.getElementById("saBannerCancel").addEventListener("click", function(){ lsSet(SA_KEY, null); lsSet(BA_KEY, null); zeigeAuftrag(); modusAnzeigen(); toast("Zuordnung aufgehoben"); });
  function auftragsZahl(){
    if(!sbc || !account.user) return;
    sbc.from("serviceauftraege").select("id", { count:"exact", head:true }).eq("monteur_id", account.user.id).in("status", ["offen","in_bearbeitung"]).then(function(r){
      var b = document.getElementById("saBtn");
      b.innerHTML = "Serviceauftrag<small>Reparatur</small>";
      if(!r.error && r.count){ var z = document.createElement("span"); z.className = "zahl"; z.textContent = String(r.count); b.appendChild(z); }
    });
  }
  /* Angefangene Nachweise je Auftrag zwischenspeichern, damit beim Wechseln nichts verloren geht */
  var PARK_DB = "arbeitsnachweis-entwuerfe";
  function parkDo(mode, fn){
    return new Promise(function(ok, nein){
      if(!window.indexedDB){ nein(new Error("kein IndexedDB")); return; }
      var rq = indexedDB.open(PARK_DB, 1);
      rq.onupgradeneeded = function(){ rq.result.createObjectStore("entwurf"); };
      rq.onerror = function(){ nein(rq.error); };
      rq.onsuccess = function(){
        var db = rq.result, tx = db.transaction("entwurf", mode), out, r = fn(tx.objectStore("entwurf"));
        if(r) r.onsuccess = function(){ out = r.result; };
        tx.oncomplete = function(){ db.close(); ok(out); };
        tx.onerror = tx.onabort = function(){ db.close(); nein(tx.error); };
      };
    });
  }
  function parkSchluessel(){ if(lsGet(KORR_KEY) && lsGet(CLIENT_KEY)) return "korr:" + lsGet(CLIENT_KEY); var a = aktSa(); if(a) return "sa:" + a.id; var b = aktBa(); return b ? "ba:" + b.id : "frei"; }
  function formularHatInhalt(){
    if(photos.length) return true;
    var leer = true;
    document.querySelectorAll('.screens input[type=text], .screens textarea, .screens input[type=time], .screens input[type=number]').forEach(function(f){ if(f.id !== "datum" && f.value && f.value.trim()) leer = false; });
    return !leer || Object.keys(CAL_KEYS).some(function(k){ return (calSel[k] || []).length; });
  }
  function parken(){
    // bereits gesendete Nachweise und leere Formulare nicht parken
    if(lsGet(SENT_KEY) && lsGet(SENT_KEY) === lsGet(CLIENT_KEY)) return Promise.resolve(false);
    if(!formularHatInhalt()) return Promise.resolve(false);
    saveDraft();
    var snap = { sa: aktSa(), ba: aktBa(), modus: wahlModus, draft: lsGet(STORAGE_KEY), photos: photos.slice(), client: lsGet(CLIENT_KEY), korr: lsGet(KORR_KEY),
                 titel: val("auftraggeber") || "", gespeichert: Date.now() };
    return parkDo("readwrite", function(st){ return st.put(snap, parkSchluessel()); }).then(function(){ return true; }, function(){ return false; });
  }
  function geparkt(){
    var out = {};
    return parkDo("readonly", function(st){
      var c = st.openCursor();
      c.onsuccess = function(){ var x = c.result; if(x){ out[x.key] = x.value; x.continue(); } };
      return null;
    }).then(function(){ return out; }, function(){ return {}; });
  }
  function parkLoeschen(key){ return parkDo("readwrite", function(st){ return st.delete(key); }).catch(function(){}); }
  function wiederherstellen(snap){
    formularZuruecksetzen();
    if(snap.draft){ lsSet(STORAGE_KEY, snap.draft); restoreDraft(); }
    photos = (snap.photos || []).slice(); renderPhotos(); savePhotos();
    Object.keys(CAL_KEYS).forEach(renderCal); recalcAll();
    lsSet(CLIENT_KEY, snap.client); lsSet(SENT_KEY, null); lsSet(KORR_KEY, snap.korr);
    lsSet(SA_KEY, snap.sa ? JSON.stringify(snap.sa) : null); lsSet(BA_KEY, snap.ba ? JSON.stringify(snap.ba) : null);
    setModus(snap.modus || (snap.sa ? "sa" : snap.ba ? "ba" : ""));
    zeigeKorrektur(); zeigeAuftrag(); saveDraft();
  }
  function wechseln(key, neuAnlegen){
    var vorher = parkSchluessel();
    return parken().then(function(geparktOk){
      return parkDo("readonly", function(st){ return st.get(key); }).catch(function(){ return null; }).then(function(snap){
        if(snap){ wiederherstellen(snap); parkLoeschen(key); }
        else neuAnlegen();
        showScreen("auftrag");
        document.getElementById("saSheet").hidden = true; document.getElementById("baSheet").hidden = true;
        return { weiter: !!snap, geparkt: geparktOk && vorher !== key };
      });
    });
  }
  function auftragUebernehmen(a){
    var key = "sa:" + a.id;
    if(parkSchluessel() === key){ document.getElementById("saSheet").hidden = true; showScreen("auftrag"); toast("Auftrag " + a.nummer + " ist bereits offen"); return; }
    wechseln(key, function(){
      formularZuruecksetzen();
      var set = function(id, v){ var e = document.getElementById(id); if(e && v){ e.value = v; e.dispatchEvent(new Event("input", { bubbles:true })); } };
      set("auftraggeber", a.kunde); set("adresse", a.adresse); set("auftragsnr", a.nummer);
      lsSet(SA_KEY, JSON.stringify({ id:a.id, nummer:a.nummer, kunde:a.kunde, adresse:a.adresse || "" }));
      saveDraft(); zeigeAuftrag();
    }).then(function(r){
      toast((r.weiter ? "Auftrag " + a.nummer + " – angefangener Nachweis geladen" : "Auftrag " + a.nummer + " übernommen") + (r.geparkt ? " · voriger Nachweis zwischengespeichert" : ""));
    });
  }
  function freiOeffnen(){
    wechseln("frei", function(){ formularZuruecksetzen(); }).then(function(r){
      toast((r.weiter ? "Freier Nachweis geladen" : "Neuer Nachweis") + (r.geparkt ? " · voriger Nachweis zwischengespeichert" : ""));
    });
  }
  document.getElementById("saBtn").addEventListener("click", function(){ tabWaehlen("sa"); });
  function saListeOeffnen(){
    appFarbe("sa");
    var list = document.getElementById("saList"); list.textContent = "Lädt …";
    document.getElementById("saSheet").hidden = false;
    var offenKey = parkSchluessel();
    geparkt().then(function(park){
    var freiSnap = park["frei"];
    sbc.from("serviceauftraege").select("id,nummer,kunde,adresse,telefon,auftragstext,termin,status,monteur_id,serviceauftrag_fotos(id,pfad)").in("status", ["offen","in_bearbeitung"]).order("termin", { ascending:true, nullsFirst:false }).limit(300).then(function(r){
      list.textContent = "";
      if(r.error){ var e = document.createElement("div"); e.className = "send-result err"; e.textContent = "Aufträge nicht erreichbar – kein Netz?"; list.appendChild(e); return; }
      var alle = (r.data || []).slice(), uid = account.user.id;
      alle.sort(function(x, y){ return (x.monteur_id === uid ? 0 : 1) - (y.monteur_id === uid ? 0 : 1); });
      saSuche.value = ""; saSuche.hidden = alle.length < 6;
      alle.forEach(function(a){
        var extra = [];
        var zu = document.createElement("span"); zu.className = "sa-zu" + (a.monteur_id === uid ? " mir" : "");
        zu.textContent = a.monteur_id === uid ? "Dir zugeteilt" : a.monteur_id ? "Anderer Monteur zugeteilt" : "Noch niemand zugeteilt"; extra.push(zu);
        if(a.termin){ var t = document.createElement("span"); t.className = "d"; t.textContent = "Termin: " + fmtTerminApp(a.termin); extra.push(t); }
        if(a.adresse){ var ad = document.createElement("span"); ad.className = "d"; ad.textContent = a.adresse; extra.push(ad); }
        if(a.auftragstext){ var tx = document.createElement("div"); tx.className = "sa-text"; tx.textContent = a.auftragstext; extra.push(tx); }
        var links = document.createElement("div"); links.className = "sa-links";
        if(a.telefon){ var tb = document.createElement("button"); tb.type = "button"; tb.textContent = "Anrufen " + a.telefon; tb.addEventListener("click", function(){ aussenOeffnen("tel:" + a.telefon.replace(/[^\d+]/g, "")); }); links.appendChild(tb); }
        if(a.adresse){ var mb = document.createElement("button"); mb.type = "button"; mb.textContent = "Route"; mb.addEventListener("click", function(){ aussenOeffnen("https://www.google.com/maps/search/?api=1&query=" + encodeURIComponent(a.adresse)); }); links.appendChild(mb); }
        if(a.status === "offen" && (!a.monteur_id || a.monteur_id === uid)){ var bb = document.createElement("button"); bb.type = "button"; bb.textContent = "Begonnen"; bb.addEventListener("click", function(){
          sbc.from("serviceauftraege").update({ status:"in_bearbeitung" }).eq("id", a.id).then(function(x){ if(x.error){ toast("Nicht möglich: " + x.error.message, true); return; } toast("Auftrag in Bearbeitung"); saListeOeffnen(); });
        }); links.appendChild(bb); }
        extra.push(links);
        var fotos = a.serviceauftrag_fotos || [];
        if(fotos.length){   // Fotos, die das Büro im Portal zum Auftrag hochgeladen hat
          var fw = document.createElement("div"); fw.className = "sa-fotos"; fw.hidden = true;
          var fbn = document.createElement("button"); fbn.type = "button"; fbn.textContent = "Fotos vom Büro (" + fotos.length + ")";
          fbn.addEventListener("click", function(){
            if(!fw.hidden){ fw.hidden = true; return; }
            fw.hidden = false;
            if(fw.getAttribute("data-geladen")) return;
            fw.textContent = "Lädt …";
            sbc.storage.from("service").createSignedUrls(fotos.map(function(f){ return f.pfad; }), 3600).then(function(x){
              fw.textContent = "";
              var urls = (x.data || []).filter(function(u){ return u.signedUrl; });
              if(x.error || !urls.length){ fw.textContent = "Fotos nicht erreichbar – kein Netz?"; return; }
              fw.setAttribute("data-geladen", "1");
              urls.forEach(function(u){
                var img = document.createElement("img"); img.src = u.signedUrl; img.alt = "Foto zum Auftrag"; img.loading = "lazy";
                img.addEventListener("click", function(){ aussenOeffnen(u.signedUrl); });
                fw.appendChild(img);
              });
            });
          });
          links.appendChild(fbn); extra.push(fw);
        }
        var key = "sa:" + a.id, istOffen = offenKey === key, istAngefangen = !!park[key];
        if(istOffen || istAngefangen){
          var hinweis = document.createElement("div"); hinweis.className = "sa-angefangen";
          hinweis.textContent = istOffen ? "✎ Gerade im Formular geöffnet" : "✎ Angefangener Nachweis gespeichert (" + new Date(park[key].gespeichert).toLocaleString("de-AT", { day:"2-digit", month:"2-digit", hour:"2-digit", minute:"2-digit" }) + ")";
          extra.push(hinweis);
        }
        var nb = document.createElement("button"); nb.type = "button"; nb.className = istAngefangen || istOffen ? "primary-btn" : "secondary-btn";
        nb.textContent = istOffen ? "Zum Formular" : istAngefangen ? "Weiterschreiben" : "Arbeitsnachweis dazu schreiben";
        nb.addEventListener("click", function(){ auftragUebernehmen(a); });
        extra.push(nb);
        var it = eintrag(a.nummer + " · " + a.kunde, null, a.status, SA_ST[a.status] || a.status, extra);
        it.setAttribute("data-suche", [a.nummer, a.kunde, a.adresse, a.telefon, a.auftragstext].join(" ").toLowerCase());
        list.appendChild(it);
      });
      if(!list.children.length) list.textContent = "Keine offenen Serviceaufträge.";
      if(offenKey !== "frei" || freiSnap){
        var fb = document.createElement("div"); fb.className = "my-item";
        var ft = document.createElement("div"); ft.className = "row";
        var ftt = document.createElement("span"); ftt.className = "t"; ftt.textContent = "Nachweis ohne Serviceauftrag"; ft.appendChild(ftt); fb.appendChild(ft);
        if(freiSnap){ var fh = document.createElement("div"); fh.className = "sa-angefangen"; fh.textContent = "✎ Angefangen: " + (freiSnap.titel || "(ohne Auftraggeber)"); fb.appendChild(fh); }
        var fbtn = document.createElement("button"); fbtn.type = "button"; fbtn.className = "secondary-btn";
        fbtn.textContent = freiSnap ? "Weiterschreiben" : "Neuen freien Nachweis beginnen";
        fbtn.addEventListener("click", freiOeffnen); fb.appendChild(fbtn);
        list.appendChild(fb);
      }
      auftragsZahl();
    });
    });
  }
  document.getElementById("saClose").addEventListener("click", function(){ document.getElementById("saSheet").hidden = true; farbeVomNachweis(); });
  /* Suche in der Serviceauftrags-Liste */
  var saSuche = document.getElementById("saSuche");
  function listeFiltern(feld, liste){
    var q = feld.value.trim().toLowerCase();
    Array.prototype.forEach.call(document.getElementById(liste).children, function(it){ var t = it.getAttribute("data-suche"); if(t === null) return; it.hidden = !!q && t.indexOf(q) < 0; });
  }
  saSuche.addEventListener("input", function(){ listeFiltern(saSuche, "saList"); });

  /* ---------- Baustellen-Aufträge (vom Büro im Portal angelegt) ---------- */
  function baustelleUebernehmen(b){
    var key = "ba:" + b.id, titel = b.nummer ? "Auftrag " + b.nummer : b.auftraggeber;
    if(parkSchluessel() === key){ document.getElementById("baSheet").hidden = true; showScreen("auftrag"); toast(titel + " ist bereits offen"); return; }
    wechseln(key, function(){
      formularZuruecksetzen();
      var set = function(id, v){ var e = document.getElementById(id); if(e && v){ e.value = v; e.dispatchEvent(new Event("input", { bubbles:true })); } };
      set("auftraggeber", b.auftraggeber); set("adresse", b.adresse); set("auftragsnr", b.nummer);
      lsSet(BA_KEY, JSON.stringify({ id:b.id, nummer:b.nummer || "", auftraggeber:b.auftraggeber || "", adresse:b.adresse || "" }));
      saveDraft(); zeigeAuftrag();
    }).then(function(r){
      toast((r.weiter ? titel + " – angefangener Nachweis geladen" : titel + " übernommen") + (r.geparkt ? " · voriger Nachweis zwischengespeichert" : ""));
    });
  }
  var baSuche = document.getElementById("baSuche");
  baSuche.addEventListener("input", function(){ listeFiltern(baSuche, "baList"); });
  document.getElementById("baBtn").addEventListener("click", function(){ tabWaehlen("ba"); });
  function baListeOeffnen(){
    appFarbe("ba");
    var list = document.getElementById("baList"); list.textContent = "Lädt …";
    document.getElementById("baSheet").hidden = false; baSuche.value = "";
    var offenKey = parkSchluessel();
    geparkt().then(function(park){
      var freiSnap = park["frei"];
      sbc.from("baustellen_auftraege").select("id,nummer,auftraggeber,adresse,beschreibung,created_at").eq("status", "offen").order("auftraggeber").limit(500).then(function(r){
        list.textContent = "";
        if(r.error){ var e = document.createElement("div"); e.className = "send-result err"; e.textContent = "Aufträge nicht erreichbar – kein Netz?"; list.appendChild(e); return; }
        var daten = r.data || [];
        baSuche.hidden = daten.length < 6;
        daten.forEach(function(b){
          var extra = [];
          if(b.adresse){ var ad = document.createElement("span"); ad.className = "d"; ad.textContent = b.adresse; extra.push(ad); }
          if(b.beschreibung){ var tx = document.createElement("div"); tx.className = "sa-text"; tx.textContent = b.beschreibung; extra.push(tx); }
          if(b.adresse){ var links = document.createElement("div"); links.className = "sa-links"; var mb = document.createElement("button"); mb.type = "button"; mb.textContent = "Route"; mb.addEventListener("click", function(){ aussenOeffnen("https://www.google.com/maps/search/?api=1&query=" + encodeURIComponent(b.adresse)); }); links.appendChild(mb); extra.push(links); }
          var key = "ba:" + b.id, istOffen = offenKey === key, istAngefangen = !!park[key];
          if(istOffen || istAngefangen){
            var hinweis = document.createElement("div"); hinweis.className = "sa-angefangen";
            hinweis.textContent = istOffen ? "✎ Gerade im Formular geöffnet" : "✎ Angefangener Nachweis gespeichert (" + new Date(park[key].gespeichert).toLocaleString("de-AT", { day:"2-digit", month:"2-digit", hour:"2-digit", minute:"2-digit" }) + ")";
            extra.push(hinweis);
          }
          var nb = document.createElement("button"); nb.type = "button"; nb.className = istAngefangen || istOffen ? "primary-btn" : "secondary-btn";
          nb.textContent = istOffen ? "Zum Formular" : istAngefangen ? "Weiterschreiben" : "Arbeitsnachweis dazu schreiben";
          nb.addEventListener("click", function(){ baustelleUebernehmen(b); });
          extra.push(nb);
          var it = eintrag((b.nummer ? b.nummer + " · " : "") + b.auftraggeber, null, "offen", "Offen", extra);
          it.setAttribute("data-suche", [b.nummer, b.auftraggeber, b.adresse, b.beschreibung].join(" ").toLowerCase());
          list.appendChild(it);
        });
        if(!list.children.length){ var l = document.createElement("div"); l.className = "my-leer"; l.textContent = "Keine offenen Baustellen-Aufträge. Das Büro legt sie im Portal an."; list.appendChild(l); }
        if(offenKey !== "frei" || freiSnap){
          var fb = document.createElement("div"); fb.className = "my-item";
          var ft = document.createElement("div"); ft.className = "row";
          var ftt = document.createElement("span"); ftt.className = "t"; ftt.textContent = "Nachweis ohne Auftrag"; ft.appendChild(ftt); fb.appendChild(ft);
          if(freiSnap){ var fh = document.createElement("div"); fh.className = "sa-angefangen"; fh.textContent = "✎ Angefangen: " + (freiSnap.titel || "(ohne Auftraggeber)"); fb.appendChild(fh); }
          var fbtn = document.createElement("button"); fbtn.type = "button"; fbtn.className = "secondary-btn";
          fbtn.textContent = freiSnap ? "Weiterschreiben" : "Neuen freien Nachweis beginnen";
          fbtn.addEventListener("click", freiOeffnen); fb.appendChild(fbtn);
          list.appendChild(fb);
        }
      });
    });
  }
  document.getElementById("baClose").addEventListener("click", function(){ document.getElementById("baSheet").hidden = true; farbeVomNachweis(); });


  /* Roter Zähler bei „Meine Nachweise“, wenn das Büro etwas zur Korrektur zurückgeschickt hat */
  function korrekturZahl(){
    if(!sbc || !account.user) return;
    sbc.from("nachweise").select("id", { count:"exact", head:true }).eq("erstellt_von", account.user.id).in("status", ["korrektur", "scan"]).then(function(r){
      if(r.error) return;
      var b = document.getElementById("myListBtn");
      b.innerHTML = "Meine<br>Nachweise";
      if(r.count){ var z = document.createElement("span"); z.className = "zahl rot"; z.textContent = String(r.count); z.setAttribute("aria-label", r.count + " zur Korrektur oder Prüfung"); b.appendChild(z); }
    });
  }


  /* ---------- App-Update: neueste Version auf GitHub prüfen und laden ---------- */
  var APP_VERSION = "__APP_VERSION__", APP_KANAL = "__APP_KANAL__";
  var ausPlay = APP_KANAL === "play";
  var APK_URL = "https://github.com/klinglerrichard-jpg/Arbeitsnachweis/releases/latest/download/Arbeitsnachweis.apk";
  var istApk = false; try{ istApk = !!AND && APP_VERSION.indexOf("__") !== 0; }catch(e){}
  var neueVersion = null;
  function versionNeuer(a, b){
    var x = String(a).split(".").map(Number), y = String(b).split(".").map(Number);
    for(var i = 0; i < Math.max(x.length, y.length); i++){ var d = (x[i] || 0) - (y[i] || 0); if(d) return d > 0; }
    return false;
  }
  function updateAnzeigen(){
    var st = document.getElementById("updStatus"), btn = document.getElementById("updBtn"), bar = document.getElementById("updBarBtn");
    document.getElementById("updVersion").textContent = istApk ? APP_VERSION : "Browser-Version (immer aktuell)";
    if(!istApk){ btn.hidden = true; bar.hidden = true; st.textContent = "Neue Versionen laden automatisch beim Öffnen."; return; }
    if(ausPlay){ bar.hidden = true; st.textContent = "Updates kommen automatisch über den Google Play Store."; st.className = "upd-status"; btn.textContent = "Im Play Store öffnen"; btn.className = "secondary-btn"; return; }
    if(neueVersion){
      st.textContent = "Neue Version " + neueVersion + " verfügbar."; st.className = "upd-status neu";
      btn.textContent = "Jetzt auf " + neueVersion + " aktualisieren"; btn.className = "primary-btn";
      bar.hidden = false; bar.textContent = "Update " + neueVersion;
    } else {
      st.className = "upd-status"; btn.textContent = "Auf Updates prüfen"; btn.className = "secondary-btn"; bar.hidden = true;
    }
  }
  function updatePruefen(manuell){
    if(!istApk || ausPlay){ updateAnzeigen(); return; }
    if(!manuell){ var zuletzt = +(lsGet("arbeitsnachweis-update-geprueft") || 0); if(Date.now() - zuletzt < 6 * 3600e3 && !lsGet("arbeitsnachweis-update-neu")){ updateAnzeigen(); return; } }
    var st = document.getElementById("updStatus"); if(manuell){ st.textContent = "Prüfe …"; st.className = "upd-status"; }
    fetch("https://api.github.com/repos/klinglerrichard-jpg/Arbeitsnachweis/releases/latest", { headers:{ "Accept":"application/vnd.github+json" } })
      .then(function(r){ if(!r.ok) throw new Error("HTTP " + r.status); return r.json(); })
      .then(function(rel){
        lsSet("arbeitsnachweis-update-geprueft", String(Date.now()));
        var v = String(rel.tag_name || "").replace(/^app-v/i, "");
        neueVersion = (v && versionNeuer(v, APP_VERSION)) ? v : null;
        lsSet("arbeitsnachweis-update-neu", neueVersion);
        updateAnzeigen();
        if(manuell && !neueVersion){ st.textContent = "Die App ist aktuell."; }
      }, function(){
        if(manuell){ st.textContent = "Prüfen nicht möglich – kein Netz?"; st.className = "upd-status"; }
      });
  }
  function updateLaden(){
    aussenOeffnen(APK_URL);
    toast("Download startet – danach die Datei öffnen und „Aktualisieren“ tippen", false);
  }
  document.getElementById("updBtn").addEventListener("click", function(){
    if(ausPlay){ aussenOeffnen("https://play.google.com/store/apps/details?id=at.klinglerteam.arbeit"); return; }
    if(neueVersion) updateLaden(); else updatePruefen(true);
  });
  document.getElementById("updBarBtn").addEventListener("click", function(){
    document.getElementById("acctInfo").textContent = (account.profile && account.profile.name ? account.profile.name + " · " : "") + (account.user ? account.user.email : "");
    document.getElementById("acctSheet").hidden = false;
  });
  (function(){ var n = lsGet("arbeitsnachweis-update-neu"); if(!ausPlay && n && versionNeuer(n, APP_VERSION)) neueVersion = n; updateAnzeigen(); })();

  /* ---------- Konto ---------- */
  document.getElementById("acctBtn").addEventListener("click", function(){
    document.getElementById("acctInfo").textContent = (account.profile && account.profile.name ? account.profile.name + " · " : "") + (account.user ? account.user.email : "");
    document.getElementById("acctSheet").hidden = false;
  });
  document.getElementById("acctClose").addEventListener("click", function(){ document.getElementById("acctSheet").hidden = true; });
  document.getElementById("acctPwSave").addEventListener("click", function(){
    var a = val("acctPw1"), b = val("acctPw2");
    if(a.length < 8){ toast("Das Passwort braucht mindestens 8 Zeichen.", true); return; }
    if(a !== b){ toast("Die beiden Passwörter stimmen nicht überein.", true); return; }
    sbc.auth.updateUser({ password:a }).then(function(r){
      if(r.error){ toast(/different|same/i.test(r.error.message) ? "Das neue Passwort muss sich vom alten unterscheiden." : "Ändern nicht möglich: " + r.error.message, true); return; }
      document.getElementById("acctPw1").value = ""; document.getElementById("acctPw2").value = "";
      toast("Passwort geändert");
    });
  });
  document.getElementById("acctLogout").addEventListener("click", function(){
    var btn = this;
    obAll().then(function(list){
      if(list.length && btn.getAttribute("data-armed") !== "1"){
        btn.setAttribute("data-armed", "1");
        btn.textContent = list.length + " Nachweis(e) noch nicht gesendet – trotzdem abmelden?";
        return;
      }
      account.user = null;   // selbst abgemeldet: kein Hinweis „Anmeldung abgelaufen“
      sbc.auth.signOut({ scope:"local" }).then(function(){ location.reload(); });   // nur dieses Gerät
    });
  });

  /* ---------- Anmeldung ---------- */
  function zeigeAnmeldung(an, msg, ok){
    document.getElementById("authScreen").hidden = !an;
    var m = document.getElementById("authMsg");
    m.hidden = !msg; m.textContent = msg || ""; m.className = "auth-msg" + (ok ? " ok" : "");
  }
  function angemeldet(user){
    account.user = user;
    return sbc.from("profiles").select("id,name,rolle,aktiv").eq("id", user.id).maybeSingle().then(function(r){
      if(!account.user) return;   // Anmeldung inzwischen abgelaufen
      if(r.error){ // ohne Netz: Anmeldung vom letzten Mal weiterverwenden
        try{ account.profile = JSON.parse(lsGet("arbeitsnachweis-profil") || "null"); }catch(e){}
      } else {
        account.profile = r.data;
        lsSet("arbeitsnachweis-profil", JSON.stringify(r.data));
        if(!r.data || !r.data.aktiv){
          account.user = null; sbc.auth.signOut({ scope:"local" });
          zeigeAnmeldung(true, "Ihr Konto ist noch nicht freigeschaltet. Bitte im Büro melden.");
          return;
        }
      }
      document.getElementById("acctWho").textContent = account.profile && account.profile.name ? account.profile.name : user.email;
      document.getElementById("acctBar").hidden = false;
      zeigeAnmeldung(false);
      zeigeAusgang(); ausgangSenden(); auftragsZahl(); korrekturZahl(); updatePruefen(false);
      meinenNamenEintragen(); namenLaden();
    });
  }
  document.getElementById("authScreen").addEventListener("submit", function(ev){
    ev.preventDefault();
    var b = document.getElementById("authBtn"); b.disabled = true;
    sbc.auth.signInWithPassword({ email: val("authEmail").trim(), password: val("authPw") }).then(function(r){
      b.disabled = false;
      if(r.error){
        zeigeAnmeldung(true, /invalid/i.test(r.error.message) ? "E-Mail oder Passwort stimmt nicht." : (/fetch|network/i.test(r.error.message) ? "Keine Verbindung. Für die erste Anmeldung braucht das Handy Internet." : r.error.message));
        return;
      }
      document.getElementById("authPw").value = "";
      angemeldet(r.data.user);
    });
  });
  (function(){
    var logo = document.querySelector(".logo-box img");
    if(logo) document.getElementById("authLogo").src = logo.src;
    zeigeKorrektur(); zeigeAuftrag();
    if(!sbc){ return; }
    // Anmeldung am Server beendet oder abgelaufen: neu anmelden lassen, sonst bleiben alle Listen ohne Meldung leer
    sbc.auth.onAuthStateChange(function(ev){
      if(ev !== "SIGNED_OUT" || !account.user) return;
      account.user = null;
      ["baSheet", "saSheet"].forEach(function(id){ var s = document.getElementById(id); if(s) s.hidden = true; });
      zeigeAnmeldung(true, "Die Anmeldung ist abgelaufen. Bitte neu anmelden – Ihre Eingaben und nicht gesendete Nachweise bleiben gespeichert.");
    });
    sbc.auth.getSession().then(function(r){
      var s = r && r.data && r.data.session;
      if(s && s.user) angemeldet(s.user); else zeigeAnmeldung(true);
    }, function(){ zeigeAnmeldung(true); });
    window.addEventListener("online", function(){ ausgangSenden(); });
    document.addEventListener("visibilitychange", function(){ if(!document.hidden){ ausgangSenden(); korrekturZahl(); auftragsZahl(); } });
    setInterval(function(){ ausgangSenden(); korrekturZahl(); }, 90000);
  })();


/* ---------- Barcode-Scanner für die Auftragsnummer (Foto → Erkennung, auch in der APK ohne Kamera-Freigabe) ---------- */
(function(){
  var feld = document.getElementById("auftragsnr"); if(!feld) return;
  var hülle = document.createElement("div"); hülle.className = "scan-huelle"; feld.parentNode.insertBefore(hülle, feld); hülle.appendChild(feld);
  var knopf = document.createElement("button"); knopf.type = "button"; knopf.className = "scan-btn"; knopf.id = "scanBtn"; knopf.title = "Barcode scannen"; knopf.setAttribute("aria-label", "Barcode scannen");
  knopf.innerHTML = '<svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"><path d="M3 7V4h3M21 7V4h-3M3 17v3h3M21 17v3h-3M7 8v8M10 8v8M13 8v8M17 8v8"/></svg>';
  hülle.appendChild(knopf);
  var datei = document.createElement("input"); datei.type = "file"; datei.accept = "image/*"; datei.setAttribute("capture", "environment"); datei.hidden = true; datei.id = "scanFile"; hülle.appendChild(datei);
  function gesperrt(){ return feld.readOnly; }
  setInterval(function(){ knopf.hidden = gesperrt(); }, 800);
  knopf.addEventListener("click", function(){ if(gesperrt()) return; datei.value = ""; datei.click(); });
  function bildLaden(f){ return new Promise(function(ok, fehl){ var url = URL.createObjectURL(f), img = new Image(); img.onload = function(){ ok(img); }; img.onerror = fehl; img.src = url; }); }
  function leinwand(img, max, drehen){
    var s = Math.min(1, max / Math.max(img.naturalWidth, img.naturalHeight)), w = Math.round(img.naturalWidth * s), h = Math.round(img.naturalHeight * s);
    var c = document.createElement("canvas"); c.width = drehen ? h : w; c.height = drehen ? w : h; var x = c.getContext("2d");
    if(drehen){ x.translate(h, 0); x.rotate(Math.PI / 2); } x.drawImage(img, 0, 0, w, h); return c;
  }
  function zxing(c){
    var Z = window.ZXing; if(!Z) return null;
    var hints = new Map(); hints.set(Z.DecodeHintType.TRY_HARDER, true);
    hints.set(Z.DecodeHintType.POSSIBLE_FORMATS, [Z.BarcodeFormat.CODE_128, Z.BarcodeFormat.CODE_39, Z.BarcodeFormat.EAN_13, Z.BarcodeFormat.EAN_8, Z.BarcodeFormat.ITF, Z.BarcodeFormat.UPC_A, Z.BarcodeFormat.CODABAR, Z.BarcodeFormat.QR_CODE, Z.BarcodeFormat.DATA_MATRIX]);
    var r = new Z.MultiFormatReader(); r.setHints(hints);
    var lum = new Z.HTMLCanvasElementLuminanceSource(c);
    try{ return r.decode(new Z.BinaryBitmap(new Z.HybridBinarizer(lum))).getText(); }catch(e){}
    try{ return r.decode(new Z.BinaryBitmap(new Z.GlobalHistogramBinarizer(lum))).getText(); }catch(e){}
    return null;
  }
  async function erkennen(img){
    if("BarcodeDetector" in window){
      try{ var bd = new BarcodeDetector(), t = await bd.detect(img); if(t && t.length) return t[0].rawValue; }catch(e){}
    }
    var versuche = [[1600,false],[1000,false],[1600,true],[2400,false],[700,false]];
    for(var i = 0; i < versuche.length; i++){ var txt = zxing(leinwand(img, versuche[i][0], versuche[i][1])); if(txt) return txt; await new Promise(function(r){ setTimeout(r, 0); }); }
    return null;
  }
  datei.addEventListener("change", async function(){
    var f = datei.files && datei.files[0]; if(!f) return;
    knopf.disabled = true; knopf.classList.add("laeuft"); toast("Barcode wird gelesen …");
    try{
      var txt = await erkennen(await bildLaden(f));
      if(txt){ feld.value = String(txt).trim(); feld.dispatchEvent(new Event("input", { bubbles:true })); feld.dispatchEvent(new Event("change", { bubbles:true })); toast("Auftragsnummer erkannt: " + feld.value); }
      else toast("Kein Barcode erkannt – bitte näher und gerade fotografieren oder Nummer eintippen.");
    }catch(e){ toast("Barcode konnte nicht gelesen werden."); }
    knopf.disabled = false; knopf.classList.remove("laeuft");
  });
})();

/* ===== v5.26 Oberfläche: Kopfzeile, Regie bei Zeiten, Datum-Hinweis, Häkchen, Vorschläge, Weiter-Knöpfe ===== */
(function(){
  function $i(id){ return document.getElementById(id); }
  function mk(tag, cls, txt){ var e = document.createElement(tag); if(cls) e.className = cls; if(txt != null) e.textContent = txt; return e; }
  function heuteIso(){ var d = new Date(); return d.getFullYear() + "-" + String(d.getMonth()+1).padStart(2,"0") + "-" + String(d.getDate()).padStart(2,"0"); }
  function zahl(t){ var m = String(t || "").replace(",", ".").match(/-?\d+(\.\d+)?/); return m ? parseFloat(m[0]) : 0; }
  function fmt(h){ return (Math.round(h * 100) / 100).toLocaleString("de-AT", { minimumFractionDigits:1, maximumFractionDigits:2 }); }
  var aktuell = "auftrag";

  /* 1) Kopfzeile ohne Namen, Leiste „Regiestunden“ unten weg */
  document.body.classList.add("ui526");

  /* 2) Regie in den Reiter Zeiten verschieben */
  var zeitScr = document.querySelector('[data-screen="zeiten"]'), regieScr = document.querySelector('[data-screen="regie"]');
  var regieTab = document.querySelector('.tab[data-target="regie"]');
  var regieBox = mk("div", "regie-box"), regieKnopf = mk("button", "regie-knopf"); regieKnopf.type = "button";
  var regieInhalt = mk("div", "regie-inhalt"); regieInhalt.hidden = true;
  if(zeitScr && regieScr){
    Array.prototype.slice.call(regieScr.children).forEach(function(c){ if(!c.classList.contains("screen-title")) regieInhalt.appendChild(c); });
    regieBox.appendChild(regieKnopf); regieBox.appendChild(regieInhalt); zeitScr.appendChild(regieBox);
    /* Werkstatt bleibt immer sichtbar (nicht unter dem Regie-Knopf) */
    var wsL = document.getElementById("wsList"), wsB = document.getElementById("addWsRow");
    if(wsL && regieInhalt.contains(wsL)){ var wsBox = mk("div", "ws-box"); wsBox.appendChild(wsL); if(wsB) wsBox.appendChild(wsB); zeitScr.appendChild(wsBox); }
    if(regieTab) regieTab.hidden = true;
    regieKnopf.addEventListener("click", function(){ regieInhalt.hidden = !regieInhalt.hidden; regieAnzeigen(); if(!regieInhalt.hidden) regieBox.scrollIntoView({ behavior:"smooth", block:"start" }); });
  }
  function regieSumme(){ var s = 0; document.querySelectorAll('#regieList [id^="r"][id$="std"]').forEach(function(f){ s += zahl(f.value); }); return s; }
  function regieGefuelltIrgendwo(){ var g = regieSumme() > 0 || !!(($i("beschreibung") || {}).value || "").trim(); return g; }
  function regieAnzeigen(){
    var s = regieSumme(), g = regieGefuelltIrgendwo();
    if(g && regieInhalt.hidden && regieBox.dataset.auto !== "1"){ regieInhalt.hidden = false; regieBox.dataset.auto = "1"; }
    regieKnopf.textContent = regieInhalt.hidden ? (g ? "Regiestunden: " + fmt(s) + " Std. – anzeigen ▾" : "＋ Regiestunden eintragen") : "Regiestunden" + (s > 0 ? ": " + fmt(s) + " Std." : "") + " – ausblenden ▴";
    regieKnopf.classList.toggle("hat", g);
  }

  /* 3) Geschoss / Raum einklappbar */
  var gFeld = $i("geschoss"), gGrid = gFeld ? gFeld.closest(".grid2") : null, gKnopf = mk("button", "mehr-knopf", "＋ Geschoss / Raum angeben"); gKnopf.type = "button";
  if(gGrid){ gGrid.parentNode.insertBefore(gKnopf, gGrid); gKnopf.addEventListener("click", function(){ gGrid.hidden = false; gKnopf.hidden = true; gFeld.focus(); }); }
  function geschossAnzeigen(){ if(!gGrid) return; var voll = !!(gFeld.value.trim() || ($i("raum") || {}).value.trim()); if(voll){ gGrid.hidden = false; gKnopf.hidden = true; } else if(document.activeElement !== gFeld && document.activeElement !== $i("raum")){ gGrid.hidden = true; gKnopf.hidden = false; } }

  /* 4) Datum-Hinweis, wenn nicht heute */
  var dFeld = $i("datum"), dHin = mk("div", "datum-hinweis"); dHin.hidden = true;
  var dTxt = mk("span"), dBtn = mk("button", null, "Heute eintragen"); dBtn.type = "button"; dHin.appendChild(dTxt); dHin.appendChild(dBtn);
  if(dFeld){ var dGrid = dFeld.closest(".grid2") || dFeld.closest(".field"); dGrid.parentNode.insertBefore(dHin, dGrid.nextSibling); }
  dBtn.addEventListener("click", function(){ dFeld.value = heuteIso(); dFeld.dispatchEvent(new Event("input", { bubbles:true })); dFeld.dispatchEvent(new Event("change", { bubbles:true })); datumPruefen(); });
  function datumPruefen(){
    if(!dFeld) return; var v = dFeld.value, h = heuteIso();
    if(!v || v === h){ dHin.hidden = true; return; }
    var p = v.split("-"), wt = new Date(+p[0], p[1]-1, +p[2]).toLocaleDateString("de-AT", { weekday:"long" });
    dTxt.textContent = "Datum ist nicht heute (" + wt + ", " + p[2] + "." + p[1] + "." + p[0] + ") – stimmt das?"; dHin.hidden = false;
  }

  /* 6) Auftraggeber-Vorschläge: offene Aufträge + eigene frühere Kunden */
  var aFeld = $i("auftraggeber"), vorschl = mk("div", "vorschlaege"); vorschl.hidden = true;
  var vDaten = null, vLaedt = false;
  if(aFeld){ var huelle = mk("div", "vorschlag-huelle"); aFeld.parentNode.insertBefore(huelle, aFeld); huelle.appendChild(aFeld); huelle.appendChild(vorschl); }
  function vLaden(){
    if(vDaten || vLaedt || !sbc || !account.user) return; vLaedt = true;
    Promise.all([
      sbc.from("serviceauftraege").select("id,nummer,kunde,adresse,status,monteur_id").in("status", ["offen","in_bearbeitung"]).limit(300),
      sbc.from("nachweise").select("auftraggeber,baustelle,datum").eq("erstellt_von", account.user.id).order("datum", { ascending:false }).limit(300),
      sbc.from("baustellen_auftraege").select("id,nummer,auftraggeber,adresse").eq("status", "offen").limit(500)
    ]).then(function(res){
      vLaedt = false; var sa = (res[0] && res[0].data) || [], nw = (res[1] && res[1].data) || [], ba = (res[2] && !res[2].error && res[2].data) || [], ges = {}, kunden = [];
      nw.forEach(function(n){ var k = (n.auftraggeber || "").trim(); if(!k || k.length < 2) return; var key = k.toLowerCase(); if(ges[key]) return; ges[key] = 1; kunden.push({ kunde:k, adresse:(n.baustelle || "").split(" · ")[0] }); });
      vDaten = { sa:sa, ba:ba, kunden:kunden }; vZeigen();
    }, function(){ vLaedt = false; });
  }
  var nFeld = $i("auftragsnr"), vorschl2 = mk("div", "vorschlaege"); vorschl2.hidden = true;
  if(nFeld && nFeld.parentNode) nFeld.parentNode.appendChild(vorschl2);
  function vZeigen(){
    var feld = document.activeElement === nFeld ? nFeld : aFeld, box = feld === nFeld ? vorschl2 : vorschl;
    (box === vorschl ? vorschl2 : vorschl).hidden = true;
    if(!vDaten || document.activeElement !== feld){ vorschl.hidden = true; vorschl2.hidden = true; return; }
    var q = feld.value.trim().toLowerCase(), treffer = [], m = aktSa() || aktBa() ? "" : wahlModus;
    if(feld === nFeld && !q && !m){ box.hidden = true; return; }
    if(m !== "sa") vDaten.ba.forEach(function(b){ if(!q || (b.auftraggeber + " " + (b.nummer || "") + " " + (b.adresse || "")).toLowerCase().indexOf(q) >= 0) treffer.push({ ba:b }); });
    if(m !== "ba") vDaten.sa.forEach(function(a){ if(!q || (a.kunde + " " + a.nummer + " " + (a.adresse || "")).toLowerCase().indexOf(q) >= 0) treffer.push({ sa:a }); });
    if(!m && feld === aFeld) vDaten.kunden.forEach(function(k){ if(q && k.kunde.toLowerCase() === q) return; if(!q || k.kunde.toLowerCase().indexOf(q) >= 0) treffer.push({ k:k }); });
    if(m === "sa"){ var uid = account.user && account.user.id; treffer.sort(function(x, y){ return (x.sa.monteur_id === uid ? 0 : 1) - (y.sa.monteur_id === uid ? 0 : 1); }); }
    treffer = treffer.slice(0, 8); box.replaceChildren();
    if(m){   // ganze Liste bewusst öffnen (Route, Anrufen, Fotos, „Begonnen“)
      var alle = mk("button", "vorschlag alle-liste", m === "sa" ? "Alle Serviceaufträge anzeigen …" : "Alle Baustellen-Aufträge anzeigen …"); alle.type = "button";
      alle.addEventListener("mousedown", function(e){ e.preventDefault(); });
      alle.addEventListener("click", function(){ box.hidden = true; feld.blur(); if(m === "sa") saListeOeffnen(); else baListeOeffnen(); });
      if(!treffer.length){ box.appendChild(mk("div", "vorschlag-leer", q ? "Kein passender Auftrag." : "Tippen zum Suchen.")); box.appendChild(alle); box.hidden = false; return; }
    }
    if(!treffer.length){ box.hidden = true; return; }
    treffer.forEach(function(t){
      var b = mk("button", "vorschlag" + (t.sa ? " sa" : t.ba ? " ba" : "")); b.type = "button";
      b.appendChild(mk("b", null, t.sa ? t.sa.kunde : t.ba ? t.ba.auftraggeber : t.k.kunde));
      var u = t.sa ? "Serviceauftrag " + t.sa.nummer + (t.sa.adresse ? " · " + t.sa.adresse : "") : t.ba ? (t.ba.nummer ? "Auftrag " + t.ba.nummer : "Baustellen-Auftrag") + (t.ba.adresse ? " · " + t.ba.adresse : "") : (t.k.adresse || "früherer Kunde");
      b.appendChild(mk("small", null, u));
      b.addEventListener("mousedown", function(e){ e.preventDefault(); });
      b.addEventListener("click", function(){
        box.hidden = true;
        if(t.sa){ feld.blur(); auftragUebernehmen(t.sa); return; }
        if(t.ba){ feld.blur(); baustelleUebernehmen(t.ba); return; }
        aFeld.value = t.k.kunde; aFeld.dispatchEvent(new Event("input", { bubbles:true }));
        var ad = $i("adresse"); if(ad && !ad.value.trim() && t.k.adresse){ ad.value = t.k.adresse; ad.dispatchEvent(new Event("input", { bubbles:true })); }
        aFeld.blur();
      });
      box.appendChild(b);
    });
    if(alle) box.appendChild(alle);
    box.hidden = false;
  }
  if(nFeld){
    nFeld.setAttribute("autocomplete", "off");
    nFeld.addEventListener("focus", function(){ vLaden(); vZeigen(); });
    nFeld.addEventListener("input", vZeigen);
    nFeld.addEventListener("blur", function(){ setTimeout(function(){ vorschl2.hidden = true; }, 150); });
  }
  if(aFeld){
    aFeld.setAttribute("autocomplete", "off");
    aFeld.addEventListener("focus", function(){ vLaden(); vZeigen(); });
    aFeld.addEventListener("input", vZeigen);
    aFeld.addEventListener("blur", function(){ setTimeout(function(){ vorschl.hidden = true; }, 150); });
  }

  /* 7) „Formular zurücksetzen“ ins Menü ⋯ */
  var bar = $i("acctBar"), reset = $i("resetBtn");
  var menuBtn = mk("button", "menu-btn", "⋯"); menuBtn.type = "button"; menuBtn.id = "menuBtn"; menuBtn.setAttribute("aria-label", "Weitere Funktionen");
  var menuSheet = mk("div", "sheet-backdrop"); menuSheet.id = "menuSheet"; menuSheet.hidden = true;
  var ms = mk("div", "sheet"); ms.setAttribute("role", "dialog"); menuSheet.appendChild(ms);
  ms.appendChild(mk("div", "sheet-title", "Formular"));
  ms.appendChild(mk("div", "sheet-sub", "Löscht alle Eingaben dieses Nachweises auf dem Handy. Gesendete Nachweise bleiben erhalten."));
  var menuZu = mk("button", "ghost-btn", "Schließen"); menuZu.type = "button";
  if(bar && reset){
    reset.classList.add("reset-im-menue"); ms.appendChild(reset); ms.appendChild(menuZu);
    document.querySelector(".phone").appendChild(menuSheet);
    var updB = $i("updBarBtn"); bar.insertBefore(menuBtn, updB && updB.parentNode === bar ? updB : null);
    menuBtn.addEventListener("click", function(){ menuSheet.hidden = false; });
    menuZu.addEventListener("click", function(){ menuSheet.hidden = true; });
    menuSheet.addEventListener("click", function(e){ if(e.target === menuSheet) menuSheet.hidden = true; });
    reset.addEventListener("click", function(){ setTimeout(function(){ if(reset.getAttribute("data-armed") !== "1"){ menuSheet.hidden = true; } }, 50); });
  }

  /* Zulage als Haken im Reiter Abwesend */
  var zul = $i("zulage"), zulKarte = zul ? zul.closest("label") : null, abwScr = document.querySelector('[data-screen="sonstiges"]');
  if(zulKarte && abwScr){
    var zk = mk("label", "abw-check zulage-karte"); zk.setAttribute("for", "zulage");
    var zt = mk("span"); zt.appendChild(mk("b", null, "Zulage")); zt.appendChild(mk("small", null, "Haken setzen, wenn für diesen Tag eine Zulage zusteht"));
    zk.appendChild(zul); zk.appendChild(zt); abwScr.appendChild(zk);
  }
  /* 8) Weiter-Knöpfe */
  function sichtbareTabs(){ return Array.prototype.slice.call(document.querySelectorAll(".tabbar .tab")).filter(function(t){ return !t.hidden; }); }
  ["auftrag", "zeiten", "sonstiges"].forEach(function(name){
    var scr = document.querySelector('[data-screen="' + name + '"]'); if(!scr) return;
    var b = mk("button", "weiter-btn"); b.type = "button"; b.setAttribute("data-weiter", name);
    b.addEventListener("click", function(){ var ts = sichtbareTabs(), i = ts.findIndex(function(t){ return t.getAttribute("data-target") === name; }); if(i >= 0 && ts[i+1]) showScreen(ts[i+1].getAttribute("data-target")); });
    if(name === "auftrag"){
      var zeile = mk("div", "weiter-zeile"), ab = mk("button", "abbr-btn", "Abbrechen"); ab.type = "button";
      ab.addEventListener("click", function(){ nachweisAbbrechen(ab); });
      zeile.appendChild(ab); zeile.appendChild(b); scr.appendChild(zeile); return;
    }
    scr.appendChild(b);
  });
  function weiterBeschriften(){
    var ts = sichtbareTabs();
    document.querySelectorAll(".weiter-btn").forEach(function(b){ var i = ts.findIndex(function(t){ return t.getAttribute("data-target") === b.getAttribute("data-weiter"); }); var n = ts[i+1]; b.hidden = !n; if(n) b.textContent = "Weiter zu " + n.querySelector(".lbl").textContent + " →"; });
  }

  /* 9) Häkchen / roter Punkt an den Reitern */
  function tabMark(name, zustand){
    var t = document.querySelector('.tab[data-target="' + name + '"]'); if(!t) return;
    var m = t.querySelector(".tab-mark"); if(!m){ m = mk("span", "tab-mark"); t.appendChild(m); }
    m.className = "tab-mark" + (zustand ? " " + zustand : ""); m.textContent = zustand === "ok" ? "✓" : zustand === "fehlt" ? "!" : "";
  }
  function zeitSumme(){ var s = 0; document.querySelectorAll('[id^="z"][id$="total"]').forEach(function(e){ s += zahl(e.textContent); }); return s; }
  function abwGesetzt(){ var scr = document.querySelector('[data-screen="sonstiges"]'); if(!scr) return false; var j = false; scr.querySelectorAll('input[type="checkbox"]').forEach(function(c){ if(c.checked && c.id !== "zulage") j = true; }); scr.querySelectorAll('input[type="number"],input[type="time"]').forEach(function(f){ if(zahl(f.value) > 0 || (f.type === "time" && f.value)) j = true; }); return j; }
  function status(){
    var auf = ["auftraggeber", "adresse", "auftragsnr", "leistung"].some(function(id){ var e = $i(id); return e && e.value.trim(); });
    var zeit = zeitSumme() > 0 || regieSumme() > 0, abw = abwGesetzt(), sig = !!(($i("sigName") || {}).value || "").trim();
    tabMark("auftrag", auf ? "ok" : "");
    tabMark("zeiten", zeit ? "ok" : (abw ? "" : (auf ? "fehlt" : "")));
    tabMark("sonstiges", abw || (($i("zulage") || {}).checked) ? "ok" : "");
    tabMark("unterschrift", sig ? "ok" : "");
    regieAnzeigen(); datumPruefen(); geschossAnzeigen(); weiterBeschriften();
  }
  var tmr = null; function bald(){ clearTimeout(tmr); tmr = setTimeout(status, 120); }
  document.addEventListener("input", bald, true); document.addEventListener("change", bald, true); document.addEventListener("click", bald, true);

  /* showScreen erweitern: alte Ziele „regie“ landen bei Zeiten */
  var showBasis = showScreen;
  showScreen = function(name){
    if(name === "regie"){ name = "zeiten"; regieInhalt.hidden = false; }
    aktuell = name; showBasis(name); status();
    if(name === "zeiten" && !regieInhalt.hidden && arguments[0] === "regie") setTimeout(function(){ regieBox.scrollIntoView({ block:"start" }); }, 30);
  };
  var rdBasis = restoreDraft; restoreDraft = function(){ var r = rdBasis.apply(this, arguments); regieBox.dataset.auto = ""; regieInhalt.hidden = true; setTimeout(status, 0); return r; };
  setTimeout(status, 0); setTimeout(status, 800);

  /* 10) Kopfzeile: oben „Meine Nachweise“ + „Meine Stunden“, Leiste: Auftrag/Baustelle, Serviceauftrag/Reparatur, Konto, ⋯ */
  var stdT = $i("stdTopBtn"), myB = $i("myListBtn");
  if(stdT && myB){
    var kopfKn = mk("div", "kopf-knoepfe"); stdT.parentNode.insertBefore(kopfKn, stdT);
    myB.classList.add("kopf-btn"); stdT.className = "kopf-btn"; stdT.innerHTML = "Meine<br>Stunden";
    kopfKn.appendChild(myB); kopfKn.appendChild(stdT);
    var leiste = $i("acctBar"), kopfSync = function(){ myB.hidden = !!(leiste && leiste.hidden); };
    if(leiste && window.MutationObserver){ new MutationObserver(kopfSync).observe(leiste, { attributes:true, attributeFilter:["hidden"] }); } kopfSync();
  }
})();
