// Gemeinsame Hilfsfunktionen für die myFinance-Hooks.

function dayString(value) {
  // PocketBase-Datum "2027-01-25 00:00:00.000Z" -> "2027-01-25"
  return String(value || "").slice(0, 10);
}

function todayZurich() {
  // en-CA liefert das Format YYYY-MM-DD
  return new Date().toLocaleDateString("en-CA", { timeZone: "Europe/Zurich" });
}

function addInterval(day, interval) {
  const y = Number(day.slice(0, 4));
  const m = Number(day.slice(5, 7));
  const d = Number(day.slice(8, 10));
  const months = interval === "yearly" ? 12 : interval === "quarterly" ? 3 : 1;
  const total = (m - 1) + months;
  const ny = y + Math.floor(total / 12);
  const nm = (total % 12) + 1;
  const last = new Date(Date.UTC(ny, nm, 0)).getUTCDate(); // letzter Tag im Zielmonat
  const nd = Math.min(d, last);
  return `${ny}-${String(nm).padStart(2, "0")}-${String(nd).padStart(2, "0")}`;
}

// Führt alle fälligen Daueraufträge aus und gibt die Anzahl erzeugter Buchungen zurück.
function runRecurring(app, untilDay) {
  const until = untilDay || todayZurich();
  const due = app.findRecordsByFilter(
    "recurring",
    "active = true && next_date <= {:until}",
    "next_date",
    0,
    0,
    { until: until + " 23:59:59.999Z" },
  );
  const txCol = app.findCollectionByNameOrId("transactions");
  let created = 0;

  for (const rec of due) {
    app.runInTransaction((txApp) => {
      let next = dayString(rec.getString("next_date"));
      const end = dayString(rec.getString("end_date"));
      let guard = 0;
      while (next && next <= until && (!end || next <= end) && guard < 36) {
        const t = new Record(txCol);
        t.set("household", rec.getString("household"));
        t.set("kind", rec.getString("kind"));
        t.set("date", next + " 00:00:00.000Z");
        t.set("amount", rec.getInt("amount"));
        t.set("account", rec.getString("account"));
        t.set("to_account", rec.getString("to_account"));
        t.set("category", rec.getString("category"));
        t.set("payee", rec.getString("payee"));
        t.set("note", rec.getString("note") || rec.getString("name"));
        t.set("payment_method", rec.getString("payment_method"));
        t.set("private", rec.getBool("private"));
        t.set("recurring", rec.id);
        t.set("client_id", `rec-${rec.id}-${next}`); // verhindert doppelte Ausführung
        t.set("created_by", rec.getString("created_by"));
        txApp.save(t);
        created++;
        next = addInterval(next, rec.getString("interval"));
        guard++;
      }
      rec.set("next_date", next + " 00:00:00.000Z");
      if (end && next > end) rec.set("active", false);
      txApp.save(rec);
    });
  }
  return created;
}

// Prüfregeln für Buchungen und Daueraufträge
function validateBooking(e) {
  const r = e.record;
  const kind = r.getString("kind");
  const acc = r.getString("account");
  const to = r.getString("to_account");
  const hh = r.getString("household");

  if (kind === "transfer") {
    if (!to) throw new BadRequestError("Bei einer Umbuchung fehlt das Zielkonto.");
    if (to === acc) throw new BadRequestError("Quell- und Zielkonto müssen verschieden sein.");
  } else if (to) {
    throw new BadRequestError("Ein Zielkonto gibt es nur bei Umbuchungen.");
  }
  for (const id of [acc, to]) {
    if (!id) continue;
    const a = e.app.findRecordById("accounts", id);
    if (a.getString("household") !== hh) throw new BadRequestError("Das Konto gehört nicht zu diesem Haushalt.");
  }
  const cat = r.getString("category");
  if (cat) {
    const c = e.app.findRecordById("categories", cat);
    if (c.getString("household") !== hh) throw new BadRequestError("Die Kategorie gehört nicht zu diesem Haushalt.");
  }
  e.next();
}

module.exports = { dayString, todayZurich, addInterval, runRecurring, validateBooking };
