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
