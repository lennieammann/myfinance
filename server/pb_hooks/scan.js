// Quittungen und Rechnungen auslesen:
// - QR-Rechnung: exakte Daten aus dem Swiss-QR-Code (zbarimg)
// - Quittung: Texterkennung (tesseract) und Heuristiken für Total, Datum, Händler

const MERCHANTS = [
  "coop pronto", "coop", "migrolino", "migros", "denner", "aldi", "lidl", "volg", "spar", "manor", "ikea", "jumbo",
  "hornbach", "bauhaus", "obi", "interdiscount", "media markt", "mediamarkt", "fust", "galaxus", "digitec", "brack",
  "zalando", "h&m", "c&a", "ochsner", "dosenbach", "decathlon", "sportx", "intersport", "body shop", "müller", "dm",
  "fielmann", "apotheke", "amavita", "sunstore", "topcc", "avec", "k kiosk", "kiosk", "shell", "bp", "avia", "socar",
  "agrola", "tamoil", "eni", "ruedi rüssel", "mcdonald", "burger king", "starbucks", "subway", "holy cow", "sbb",
  "postauto", "die post", "post", "landi",
];

function rappen(s) {
  const t = String(s).replace(/[’'\s]/g, "").replace(",", ".");
  const v = parseFloat(t);
  return isNaN(v) ? null : Math.round(v * 100);
}

function isoDate(d, m, y) {
  let year = parseInt(y, 10);
  if (year < 100) year += 2000;
  const day = parseInt(d, 10), month = parseInt(m, 10);
  if (month < 1 || month > 12 || day < 1 || day > 31 || year < 2015 || year > 2100) return "";
  return `${year}-${String(month).padStart(2, "0")}-${String(day).padStart(2, "0")}`;
}

// ---------- QR-Rechnung (Swiss Payments Code) ----------
function parseQrBill(raw) {
  const l = String(raw).split(/\r?\n/);
  if (l[0] !== "SPC" || l.length < 29) return null;
  const amount = l[18] ? rappen(l[18]) : null;
  return {
    kind: "invoice",
    iban: (l[3] || "").replace(/\s/g, ""),
    creditor: l[5] || "",
    creditor_town: [l[8], l[9]].filter(Boolean).join(" "),
    amount: amount,
    currency: l[19] || "CHF",
    reference: l[28] || "",
    message: l[29] || "",
    bill_info: l[31] || "",
  };
}

// Fälligkeit aus dem Rechnungstext («zahlbar bis 31.03.2027», «fällig am …», «Zahlungsfrist …»)
function findDueDate(text) {
  const m = String(text).match(/(zahlbar\s+bis|f[äa]llig(?:\s+am)?|zahlungsfrist|f[äa]lligkeit|payable\s+by|due)[^\d]{0,20}(\d{1,2})[.\/](\d{1,2})[.\/](\d{2,4})/i);
  return m ? isoDate(m[2], m[3], m[4]) : "";
}

// ---------- Quittung ----------
function parseReceipt(text) {
  const lines = String(text).split(/\r?\n/).map((x) => x.trim()).filter(Boolean);
  const lower = lines.map((x) => x.toLowerCase());
  const amountRe = /(\d{1,5}[.,]\d{2})(?!\d)/g;

  // Total: Zeilen mit Stichwort, bevorzugt «total»
  let amount = null;
  const keys = [/\btotal\b/, /\bsumme\b|\bgesamt\b|zu bezahlen|\bbetrag\b|\bbar\b|\bkarte\b|zahlung/];
  for (const re of keys) {
    for (let i = 0; i < lines.length && amount === null; i++) {
      if (!re.test(lower[i]) || /mwst|mwst\.|ust|rabatt|rückgeld|ruckgeld|zurück/.test(lower[i])) continue;
      const found = lines[i].match(amountRe);
      if (found) amount = rappen(found[found.length - 1]);
    }
    if (amount !== null) break;
  }
  // Notlösung: grösster Betrag auf der Quittung
  if (amount === null) {
    let max = 0;
    for (const l of lines) for (const a of (l.match(amountRe) || [])) max = Math.max(max, rappen(a) || 0);
    if (max > 0) amount = max;
  }

  // Datum
  let date = "";
  for (const l of lines) {
    const m = l.match(/(\d{1,2})[.\/-](\d{1,2})[.\/-](\d{2,4})/);
    if (m) { date = isoDate(m[1], m[2], m[3]); if (date) break; }
  }

  // Händler: bekannte Namen, sonst erste Textzeile
  let merchant = "";
  const head = lower.slice(0, 8).join(" ");
  for (const name of MERCHANTS) {
    const re = new RegExp("(^|[^a-zäöü])" + name.replace(/[&]/g, "\\&") + "([^a-zäöü]|$)");
    if (re.test(head)) {
      merchant = name.split(" ").map((w) => w.charAt(0).toUpperCase() + w.slice(1)).join(" ");
      break;
    }
  }
  if (!merchant) {
    for (const l of lines.slice(0, 5)) {
      const letters = l.replace(/[^A-Za-zÄÖÜäöü ]/g, "").trim();
      if (letters.length >= 3) { merchant = letters.split(/\s+/).slice(0, 3).join(" "); break; }
    }
  }
  return { kind: "receipt", amount: amount, date: date, merchant: merchant };
}

module.exports = { parseQrBill, parseReceipt, findDueDate };
