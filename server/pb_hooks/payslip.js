// Lohnabrechnung (Swissport-Layout) aus dem Text von «pdftotext -layout» auslesen.
// Beträge werden in Rappen zurückgegeben, Abzüge negativ.

const MONTHS = ["januar", "februar", "märz", "april", "mai", "juni", "juli", "august", "september", "oktober", "november", "dezember"];
const SUMMARY = ["brutto", "netto", "sozialabzüge", "bezüge/abzüge", "auszahlungsbetrag", "total"];

function toRappen(token) {
  // "7,084.00" -> 708400, "388.30-" -> -38830, "1'234.50" -> 123450
  let t = String(token).trim();
  let neg = false;
  if (t.endsWith("-")) { neg = true; t = t.slice(0, -1); }
  if (t.startsWith("-")) { neg = true; t = t.slice(1); }
  t = t.replace(/[,'’]/g, "");
  if (!/^\d+(\.\d{1,2})?$/.test(t)) return null;
  const v = Math.round(parseFloat(t) * 100);
  return neg ? -v : v;
}

function isNumberToken(t) {
  return /^-?[\d,'’]+(\.\d+)?-?$/.test(t) || t === "%";
}

function normLabel(s) {
  return String(s).toLowerCase().replace(/\s+/g, " ").trim();
}

function parse(text) {
  const lines = String(text).split(/\r?\n/);
  const result = { period: "", date: "", items: [], gross: 0, net: 0, payout: 0, check_ok: false };

  for (const raw of lines) {
    const l = raw.toLowerCase();
    const m = l.match(/lohnabrechnung\s+([a-zäöü]+)\s+(\d{4})/);
    if (m && MONTHS.indexOf(m[1]) >= 0) {
      result.period = `${m[2]}-${String(MONTHS.indexOf(m[1]) + 1).padStart(2, "0")}`;
    }
    const d = raw.match(/Datum:\s*(\d{1,2})\.(\d{1,2})\.(\d{4})/);
    if (d) result.date = `${d[3]}-${d[2].padStart(2, "0")}-${d[1].padStart(2, "0")}`;
  }

  let started = false;
  let section = "gross";
  for (const raw of lines) {
    const line = raw.trim();
    if (!line) continue;
    if (/^bezeichnung\b/i.test(line)) { started = true; continue; }
    if (!started || /^-{5,}/.test(line)) continue;

    let tokens = line.split(/\s+/);
    if (/^\d{4}$/.test(tokens[0]) && tokens.length > 1) tokens = tokens.slice(1); // Periodencode, z. B. 1026
    const nameParts = [];
    let i = 0;
    while (i < tokens.length && !isNumberToken(tokens[i])) nameParts.push(tokens[i++]);
    const numbers = tokens.slice(i).filter((t) => t !== "%");
    if (nameParts.length === 0 || numbers.length === 0) continue;
    const label = nameParts.join(" ");
    const last = numbers[numbers.length - 1];
    if (!/\d\.\d{2}-?$/.test(last) || line.indexOf("@") >= 0) continue; // nur echte Beträge, keine Fusszeilen
    const amount = toRappen(last);
    if (amount === null) continue;
    const key = normLabel(label);

    if (key === "brutto") { result.gross = amount; section = "deduction"; continue; }
    if (key === "netto") { result.net = amount; section = "other"; continue; }
    if (key.startsWith("auszahlungsbetrag")) { result.payout = amount; break; }
    if (SUMMARY.indexOf(key) >= 0) continue;
    result.items.push({ label: label, amount: amount, section: section });
  }

  const grossSum = result.items.filter((x) => x.section === "gross").reduce((s, x) => s + x.amount, 0);
  const total = result.items.reduce((s, x) => s + x.amount, 0);
  result.check_ok = result.items.length > 0 && grossSum === result.gross && total === result.payout;
  return result;
}

// Vorschlag einer Kategorie (Code aus der Master-Datei) anhand der Bezeichnung
function defaultCode(label, amount) {
  const l = normLabel(label);
  if (/13\.\s*monat|13\. ml/.test(l)) return "1.5";
  if (/fixum|grundlohn|monatslohn|stundenlohn/.test(l)) return "1.1";
  if (/de-?icing|enteis/.test(l)) return "1.4";
  if (/bonus|prämie|praemie|gratifikation/.test(l)) return "1.3";
  if (/ahv|alv|nichtberufsunfall|nbu|krankentaggeld|ktg|überobligatorisch|uvg/.test(l)) return "12.1";
  if (/^pk\b|pensionskasse|bvg/.test(l)) return "12.2";
  if (/parkplatz/.test(l)) return amount < 0 ? "5.7" : "1.2";
  if (/uaz|zulage|spesen|subvention|entschädigung/.test(l)) return "1.2";
  return amount < 0 ? "12.3" : "1.2";
}

module.exports = { parse, defaultCode, normLabel };
