import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2.45.4";

// Mitarbeiter anlegen, Passwort zurücksetzen, E-Mail ändern (nur Admins); Mitarbeiter löschen (Admins und Verwaltung).
const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const antwort = (status: number, body: unknown) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return antwort(405, { fehler: "Nur POST erlaubt" });

  const url = Deno.env.get("SUPABASE_URL")!;
  const service = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
  const admin = createClient(url, service, { auth: { persistSession: false, autoRefreshToken: false } });

  const token = (req.headers.get("Authorization") || "").replace(/^Bearer\s+/i, "");
  const { data: ich, error: e1 } = await admin.auth.getUser(token);
  if (e1 || !ich?.user) return antwort(401, { fehler: "Nicht angemeldet" });
  const { data: profil } = await admin.from("profiles").select("rolle, aktiv").eq("id", ich.user.id).maybeSingle();
  if (!profil || !profil.aktiv || !["admin", "verwaltung"].includes(profil.rolle)) return antwort(403, { fehler: "Nur Administratoren und Verwaltung dürfen das" });

  let body: Record<string, unknown> = {};
  try { body = await req.json(); } catch { return antwort(400, { fehler: "Ungültige Anfrage" }); }
  const aktion = String(body.aktion || "");
  if (aktion !== "loeschen" && profil.rolle !== "admin") return antwort(403, { fehler: "Nur Administratoren dürfen das" });
  const passwort = String(body.passwort || "");
  if (passwort && passwort.length < 8) return antwort(400, { fehler: "Das Passwort braucht mindestens 8 Zeichen" });

  const protokoll = (datensatz: string, was: string, nachher: unknown) =>
    admin.from("protokoll").insert({ tabelle: "profiles", datensatz, aktion: was, wer: ich.user.id, nachher });

  if (aktion === "anlegen") {
    const email = String(body.email || "").trim().toLowerCase();
    const name = String(body.name || "").trim();
    const rolle = String(body.rolle || "anwender");
    if (!/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(email)) return antwort(400, { fehler: "Bitte eine gültige E-Mail-Adresse eingeben" });
    if (!name) return antwort(400, { fehler: "Bitte den Namen eingeben" });
    if (!["anwender", "verwaltung", "admin"].includes(rolle)) return antwort(400, { fehler: "Unbekannte Rolle" });
    if (!passwort) return antwort(400, { fehler: "Bitte ein Startpasswort eingeben" });
    const { data, error } = await admin.auth.admin.createUser({ email, password: passwort, email_confirm: true, user_metadata: { name } });
    if (error) {
      const msg = /already|registered|exists/i.test(error.message) ? "Für diese E-Mail gibt es schon ein Konto" : error.message;
      return antwort(400, { fehler: msg });
    }
    const id = data.user!.id;
    const { error: e2 } = await admin.from("profiles").update({ name, rolle, aktiv: true }).eq("id", id);
    if (e2) return antwort(500, { fehler: e2.message });
    await protokoll(id, "ANLEGEN", { name, email, rolle });
    return antwort(200, { ok: true, id });
  }

  if (aktion === "passwort") {
    const id = String(body.id || "");
    if (!id || !passwort) return antwort(400, { fehler: "Mitarbeiter und neues Passwort angeben" });
    const { error } = await admin.auth.admin.updateUserById(id, { password: passwort });
    if (error) return antwort(400, { fehler: error.message });
    await protokoll(id, "PASSWORT_ZURUECKGESETZT", null);
    return antwort(200, { ok: true });
  }

  if (aktion === "email") {
    const id = String(body.id || "");
    const email = String(body.email || "").trim().toLowerCase();
    if (!id || !/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(email)) return antwort(400, { fehler: "Bitte eine gültige E-Mail-Adresse eingeben" });
    const { error } = await admin.auth.admin.updateUserById(id, { email, email_confirm: true });
    if (error) {
      const msg = /already|registered|exists/i.test(error.message) ? "Diese E-Mail wird schon von einem anderen Konto verwendet" : error.message;
      return antwort(400, { fehler: msg });
    }
    const { error: e3 } = await admin.from("profiles").update({ email }).eq("id", id);
    if (e3) return antwort(500, { fehler: e3.message });
    await protokoll(id, "EMAIL_GEAENDERT", { email });
    return antwort(200, { ok: true });
  }

  if (aktion === "loeschen") {
    const id = String(body.id || "");
    if (!id) return antwort(400, { fehler: "Mitarbeiter angeben" });
    if (id === ich.user.id) return antwort(400, { fehler: "Das eigene Konto kann nicht gelöscht werden" });
    const { data: ziel } = await admin.from("profiles").select("id, name, email, rolle, aktiv, personalnummer").eq("id", id).maybeSingle();
    if (!ziel) return antwort(404, { fehler: "Mitarbeiter nicht gefunden" });
    if (ziel.rolle === "admin" && profil.rolle !== "admin") return antwort(403, { fehler: "Administratoren kann nur ein Administrator löschen" });
    if (ziel.rolle === "admin") {
      const { count } = await admin.from("profiles").select("id", { count: "exact", head: true }).eq("rolle", "admin").eq("aktiv", true).neq("id", id);
      if (!count) return antwort(400, { fehler: "Der letzte aktive Administrator kann nicht gelöscht werden" });
    }
    // Gibt es Nachweise oder andere Einträge, die auf diesen Mitarbeiter verweisen?
    const zaehl = async (tabelle: string, spalte: string) => {
      const { count } = await admin.from(tabelle).select("*", { count: "exact", head: true }).eq(spalte, id);
      return count || 0;
    };
    const bezuege = (await Promise.all([
      zaehl("nachweise", "erstellt_von"), zaehl("nachweise", "bearbeitet_von"), zaehl("nachweise", "freigegeben_von"),
      zaehl("abwesenheiten", "mitarbeiter_id"), zaehl("nachweis_fassungen", "erstellt_von"),
      zaehl("serviceauftraege", "erstellt_von"), zaehl("serviceauftraege", "monteur_id"),
      zaehl("serviceauftrag_fotos", "hochgeladen_von"), zaehl("stunden_eintraege", "erstellt_von"),
    ])).reduce((a, b) => a + b, 0);

    if (!bezuege) {
      // Keine Daten vorhanden: Konto ganz entfernen (Profil wird mitgelöscht)
      const { error } = await admin.auth.admin.deleteUser(id);
      if (error) return antwort(400, { fehler: error.message });
      await protokoll(id, "GELOESCHT", { name: ziel.name, email: ziel.email, rolle: ziel.rolle });
      return antwort(200, { ok: true, art: "entfernt" });
    }

    // Es gibt Nachweise: Name bleibt für die Auswertungen erhalten, Anmeldung wird entfernt.
    // Kennzeichen „gelöscht“: aktiv = false und keine E-Mail im Profil.
    // Die Personalnummer wird frei, damit der Mitarbeiter neu angelegt werden kann.
    const ersatz = `geloescht-${id}@klinglerteam.invalid`;
    const { error: e4 } = await admin.auth.admin.updateUserById(id, { email: ersatz, email_confirm: true, ban_duration: "876000h", password: crypto.randomUUID() + "Aa1!" });
    if (e4) return antwort(400, { fehler: e4.message });
    const { error: e5 } = await admin.from("profiles").update({ aktiv: false, email: null, personalnummer: null }).eq("id", id);
    if (e5) return antwort(500, { fehler: e5.message });
    // offene Serviceaufträge wieder ohne Monteur, damit das Büro sie neu zuteilt
    const { data: offen } = await admin.from("serviceauftraege").update({ monteur_id: null }).eq("monteur_id", id).in("status", ["offen", "in_bearbeitung"]).select("id");
    await protokoll(id, "GELOESCHT_ARCHIVIERT", { name: ziel.name, email: ziel.email, rolle: ziel.rolle, personalnummer: ziel.personalnummer, auftraege_freigegeben: (offen || []).length });
    return antwort(200, { ok: true, art: "archiviert", auftraege: (offen || []).length });
  }

  return antwort(400, { fehler: "Unbekannte Aktion" });
});
