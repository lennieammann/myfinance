/// <reference path="../pb_data/types.d.ts" />

// ---------- Prüfregeln für Buchungen und Daueraufträge ----------
onRecordValidate((e) => require(`${__hooks}/lib.js`).validateBooking(e), "transactions", "recurring");

// ---------- Haushalt einrichten (einmalig nach dem ersten Login) ----------
routerAdd("POST", "/api/myfinance/setup", (e) => {
  const seed = require(`${__hooks}/seed.js`);
  const auth = e.auth;
  const body = e.requestInfo().body || {};

  const existing = e.app.findRecordsByFilter("households", "members.id ?= {:uid}", "", 1, 0, { uid: auth.id });
  if (existing.length > 0) {
    return e.json(409, { message: "Für dieses Konto gibt es bereits einen Haushalt.", household: existing[0].id });
  }

  const selfName = body.selfName || auth.getString("name") || "Ich";
  const partnerName = body.partnerName || "Partnerin";
  const openingDate = (body.openingDate || "2027-01-01") + " 00:00:00.000Z";
  let householdId = "";

  e.app.runInTransaction((txApp) => {
    const hh = new Record(txApp.findCollectionByNameOrId("households"));
    hh.set("name", body.householdName || "Haushalt");
    hh.set("members", [auth.id]);
    hh.set("base_currency", "CHF");
    const shares = {};
    shares[selfName] = 54.5; // Einkommensanteil gemäss Master-Datei
    shares[partnerName] = 45.5;
    hh.set("shares", shares);
    const profiles = {};
    profiles[selfName] = { net: 0, count: 12, month13: 12 };
    profiles[partnerName] = { net: 0, count: 12, month13: 12 };
    hh.set("profiles", profiles);
    hh.set("share_basis", "manual");
    txApp.save(hh);
    householdId = hh.id;

    const catCol = txApp.findCollectionByNameOrId("categories");
    let sort = 0;
    for (const group of seed.categories) {
      const parent = new Record(catCol);
      parent.set("household", hh.id);
      parent.set("code", group.code);
      parent.set("name", group.name);
      parent.set("kind", group.kind);
      parent.set("sort", sort++);
      txApp.save(parent);
      for (const [code, name, costType] of group.children) {
        const c = new Record(catCol);
        c.set("household", hh.id);
        c.set("code", code);
        c.set("name", name);
        c.set("kind", group.kind);
        c.set("cost_type", costType);
        c.set("parent", parent.id);
        c.set("sort", sort++);
        txApp.save(c);
      }
    }

    const accCol = txApp.findCollectionByNameOrId("accounts");
    sort = 0;
    for (const a of seed.accounts) {
      const r = new Record(accCol);
      r.set("household", hh.id);
      r.set("name", a.name);
      r.set("type", a.type);
      r.set("bank", a.bank);
      r.set("purpose", a.purpose);
      r.set("currency", a.currency || "CHF");
      r.set("opening_balance", 0);
      r.set("opening_date", openingDate);
      r.set("sort", sort++);
      if (a.owner === "self") { r.set("owner", auth.id); r.set("owner_name", selfName); }
      else if (a.owner === "partner") { r.set("owner_name", partnerName); }
      else { r.set("owner_name", "Gemeinsam"); }
      txApp.save(r);
    }
  });

  return e.json(200, { household: householdId });
}, $apis.requireAuth());

// ---------- Kontostände ----------
routerAdd("GET", "/api/myfinance/balances", (e) => {
  const auth = e.auth;
  const hh = e.app.findRecordsByFilter("households", "members.id ?= {:uid}", "", 1, 0, { uid: auth.id });
  if (hh.length === 0) return e.json(404, { message: "Noch kein Haushalt eingerichtet." });
  const householdId = hh[0].id;

  const accounts = e.app.findRecordsByFilter(
    "accounts",
    "household = {:hh} && (private = false || owner = {:uid})",
    "sort", 0, 0, { hh: householdId, uid: auth.id },
  );

  const rows = arrayOf(new DynamicModel({ account: "", delta: 0 }));
  e.app.db().newQuery(`
    SELECT account, SUM(CASE kind WHEN 'income' THEN amount ELSE -amount END) AS delta
      FROM transactions WHERE household = {:hh} GROUP BY account
    UNION ALL
    SELECT to_account AS account, SUM(amount) AS delta
      FROM transactions WHERE household = {:hh} AND kind = 'transfer' GROUP BY to_account
  `).bind({ hh: householdId }).all(rows);

  const delta = {};
  for (const r of rows) delta[r.account] = (delta[r.account] || 0) + r.delta;

  return e.json(200, accounts.map((a) => ({
    id: a.id,
    name: a.getString("name"),
    owner_name: a.getString("owner_name"),
    currency: a.getString("currency"),
    balance: a.getInt("opening_balance") + (delta[a.id] || 0),
  })));
}, $apis.requireAuth());

// ---------- Daueraufträge ausführen ----------
// Täglich um 04:15 Uhr (Zeitzone des Servers: Europe/Zurich)
cronAdd("myfinance-recurring", "15 4 * * *", () => {
  const n = require(`${__hooks}/lib.js`).runRecurring($app);
  if (n > 0) $app.logger().info("myFinance: Daueraufträge ausgeführt", "buchungen", n);
});

// Manuell auslösen (nur Admin), z. B. zum Testen
routerAdd("POST", "/api/myfinance/run-recurring", (e) => {
  const body = e.requestInfo().body || {};
  const n = require(`${__hooks}/lib.js`).runRecurring(e.app, body.until);
  return e.json(200, { created: n });
}, $apis.requireSuperuserAuth());

// ---------- Web-App immer frisch laden ----------
// Ohne diesen Header zeigt der Browser nach einem Update oft noch die alte Version.
routerUse((e) => {
  const path = e.request.url.path;
  if (!path.startsWith("/api/") && !path.startsWith("/_/")) {
    e.response.header().set("Cache-Control", "no-cache");
  }
  return e.next();
});

// ---------- Mitglied hinzufügen (z. B. Ilenia) ----------
routerAdd("POST", "/api/myfinance/add-member", (e) => {
  const auth = e.auth;
  const body = e.requestInfo().body || {};
  const hhs = e.app.findRecordsByFilter("households", "members.id ?= {:uid}", "", 1, 0, { uid: auth.id });
  if (hhs.length === 0) return e.json(404, { message: "Noch kein Haushalt eingerichtet." });
  const hh = hhs[0];

  let user;
  try {
    user = e.app.findAuthRecordByEmail("users", String(body.email || "").trim());
  } catch (_) {
    return e.json(404, { message: "Kein Benutzer mit dieser E-Mail. Bitte zuerst im Admin-Dashboard anlegen." });
  }
  const members = hh.getStringSlice("members");
  if (!members.includes(user.id)) members.push(user.id);
  const ownerName = String(body.ownerName || user.getString("name") || "").trim();

  let assigned = 0;
  e.app.runInTransaction((txApp) => {
    hh.set("members", members);
    txApp.save(hh);
    if (ownerName) {
      const accs = txApp.findRecordsByFilter("accounts", "household = {:hh} && owner = '' && owner_name = {:on}", "", 0, 0, { hh: hh.id, on: ownerName });
      for (const a of accs) {
        a.set("owner", user.id);
        txApp.save(a);
        assigned++;
      }
    }
  });
  return e.json(200, { member: user.id, accounts: assigned });
}, $apis.requireAuth());

// ---------- Rückstellungen aus der Master-Datei übernehmen ----------
routerAdd("POST", "/api/myfinance/seed-reserves", (e) => {
  const seed = require(`${__hooks}/seed.js`);
  const auth = e.auth;
  const hhs = e.app.findRecordsByFilter("households", "members.id ?= {:uid}", "", 1, 0, { uid: auth.id });
  if (hhs.length === 0) return e.json(404, { message: "Noch kein Haushalt eingerichtet." });
  const hhId = hhs[0].id;
  const existing = e.app.findRecordsByFilter("reserves", "household = {:hh}", "", 1, 0, { hh: hhId });
  if (existing.length > 0) return e.json(409, { message: "Es gibt bereits Rückstellungen." });

  const accounts = e.app.findRecordsByFilter("accounts", "household = {:hh}", "sort", 0, 0, { hh: hhId });
  function findAccount(owner, name) {
    for (const a of accounts) {
      if (a.getString("name") !== name) continue;
      const on = a.getString("owner_name");
      const own = a.getString("owner");
      if (owner === "shared" && on === "Gemeinsam") return a.id;
      if (owner === "self" && own === auth.id) return a.id;
      if (owner === "partner" && on !== "Gemeinsam" && own !== auth.id) return a.id;
    }
    return "";
  }

  const col = e.app.findCollectionByNameOrId("reserves");
  let created = 0;
  e.app.runInTransaction((txApp) => {
    let sort = 0;
    for (const r of seed.reserves) {
      const acc = findAccount(r.owner, r.account);
      if (!acc) continue;
      const rec = new Record(col);
      rec.set("household", hhId);
      rec.set("name", r.name);
      rec.set("account", acc);
      rec.set("amount_year", r.year);
      rec.set("due_month", r.due);
      rec.set("target", r.target || 0);
      rec.set("active", true);
      rec.set("sort", sort++);
      txApp.save(rec);
      created++;
    }
  });
  return e.json(200, { created: created });
}, $apis.requireAuth());

// ---------- Lohnabrechnung auslesen ----------
// Die App lädt das PDF zuerst in «payslips» hoch und ruft dann diesen Endpunkt auf.
routerAdd("POST", "/api/myfinance/parse-payslip/{id}", (e) => {
  const ps = require(`${__hooks}/payslip.js`);
  const auth = e.auth;
  const id = e.request.pathValue("id");
  let rec;
  try {
    rec = e.app.findRecordById("payslips", id);
  } catch (_) {
    return e.json(404, { message: "Lohnabrechnung nicht gefunden." });
  }
  if (rec.getString("created_by") !== auth.id) return e.json(403, { message: "Keine Berechtigung." });

  const col = e.app.findCollectionByNameOrId("payslips");
  const path = `${e.app.dataDir()}/storage/${col.id}/${rec.id}/${rec.getString("file")}`;
  let text = "";
  try {
    text = toString($os.cmd("pdftotext", "-layout", path, "-").output());
  } catch (err) {
    return e.json(500, { message: "PDF konnte nicht gelesen werden." });
  }
  const parsed = ps.parse(text);

  // Kategorien vorschlagen: zuerst gelernte Zuordnungen, sonst Stichworte
  const hh = e.app.findRecordById("households", rec.getString("household"));
  let rules = {};
  try { rules = JSON.parse(hh.getString("payslip_rules") || "{}") || {}; } catch (_) {}
  const cats = e.app.findRecordsByFilter("categories", "household = {:hh}", "", 0, 0, { hh: hh.id });
  const byCode = {};
  const ids = {};
  for (const c of cats) { byCode[c.getString("code")] = c.id; ids[c.id] = true; }
  for (const item of parsed.items) {
    const learned = rules[ps.normLabel(item.label)];
    item.known = !!learned;
    item.category = learned && ids[learned] ? learned : (byCode[ps.defaultCode(item.label, item.amount)] || "");
  }

  rec.set("period", parsed.period);
  rec.set("parsed", parsed);
  e.app.save(rec);
  return e.json(200, parsed);
}, $apis.requireAuth());

// Gelernte Zuordnungen speichern: { "uaz-punkte": "<category id>", ... }
routerAdd("POST", "/api/myfinance/payslip-rules", (e) => {
  const auth = e.auth;
  const body = e.requestInfo().body || {};
  const hhs = e.app.findRecordsByFilter("households", "members.id ?= {:uid}", "", 1, 0, { uid: auth.id });
  if (hhs.length === 0) return e.json(404, { message: "Noch kein Haushalt eingerichtet." });
  const hh = hhs[0];
  let rules = {};
  try { rules = JSON.parse(hh.getString("payslip_rules") || "{}") || {}; } catch (_) {}
  const incoming = body.rules || {};
  for (const k of Object.keys(incoming)) rules[String(k).toLowerCase().trim()] = String(incoming[k]);
  hh.set("payslip_rules", rules);
  e.app.save(hh);
  return e.json(200, { count: Object.keys(rules).length });
}, $apis.requireAuth());

// ---------- Quittung oder Rechnung auslesen ----------
// Die App lädt die Datei in «documents» hoch und ruft dann diesen Endpunkt auf.
routerAdd("POST", "/api/myfinance/scan/{id}", (e) => {
  const scan = require(`${__hooks}/scan.js`);
  const auth = e.auth;
  const id = e.request.pathValue("id");
  let rec;
  try {
    rec = e.app.findRecordById("documents", id);
  } catch (_) {
    return e.json(404, { message: "Dokument nicht gefunden." });
  }
  if (rec.getString("created_by") !== auth.id) return e.json(403, { message: "Keine Berechtigung." });

  const col = e.app.findCollectionByNameOrId("documents");
  const path = `${e.app.dataDir()}/storage/${col.id}/${rec.id}/${rec.getString("file")}`;
  const isPdf = rec.getString("file").toLowerCase().endsWith(".pdf");
  const tmp = `${$os.tempDir()}/myfinance_scan_${rec.id}`;
  $os.mkdirAll(tmp, 0o755);

  function run(name, ...args) {
    try { return toString($os.cmd(name, ...args).output()); } catch (_) { return ""; }
  }

  let image = path;
  let text = "";
  if (isPdf) {
    text = run("pdftotext", "-layout", "-f", "1", "-l", "2", path, "-");
    run("pdftoppm", "-r", "200", "-png", "-f", "1", "-l", "1", "-singlefile", path, `${tmp}/page`);
    image = `${tmp}/page.png`;
  }

  // 1. QR-Rechnung?
  const qr = run("zbarimg", "--raw", "-q", "-Sbinary", image);
  let result = null;
  const spc = qr.indexOf("SPC");
  if (spc >= 0) result = scan.parseQrBill(qr.slice(spc).trim());

  // 2. Text (PDF-Text oder Texterkennung)
  if (text.trim().length < 20) text = run("tesseract", image, "-", "-l", "deu", "--psm", "4");
  if (result) {
    result.due_date = scan.findDueDate(text);
  } else {
    result = scan.parseReceipt(text);
    // Rechnung ohne QR-Code, aber mit Zahlungsfrist
    const due = scan.findDueDate(text);
    if (due) { result.kind = "invoice"; result.due_date = due; result.creditor = result.merchant; }
  }
  result.text_found = text.trim().length > 0;
  try { $os.removeAll(tmp); } catch (_) {}

  rec.set("kind", result.kind);
  rec.set("parsed", result);
  if (result.amount) rec.set("amount", result.amount);
  if (result.kind === "invoice") {
    rec.set("status", "open");
    rec.set("creditor", result.creditor || "");
    rec.set("iban", result.iban || "");
    rec.set("reference", result.reference || "");
    rec.set("message", result.message || "");
    if (result.due_date) rec.set("due_date", result.due_date + " 00:00:00.000Z");
  }
  e.app.save(rec);
  return e.json(200, result);
}, $apis.requireAuth());
