// Formatierung im Schweizer Stil: 1’234.50

String _two(int n) => n.toString().padLeft(2, '0');

/// Rappen -> "1’234.50". Mit [sign] wird bei positiven Beträgen ein + vorangestellt.
String chf(int rappen, {bool sign = false}) {
  final neg = rappen < 0;
  final abs = rappen.abs();
  final francs = (abs ~/ 100).toString();
  final buf = StringBuffer();
  for (var i = 0; i < francs.length; i++) {
    if (i > 0 && (francs.length - i) % 3 == 0) buf.write('’');
    buf.write(francs[i]);
  }
  final s = '$buf.${_two(abs % 100)}';
  if (neg) return '−$s';
  if (sign && rappen > 0) return '+$s';
  return s;
}

/// "12.50", "12,5", "1'200" -> Rappen. Null bei ungültiger Eingabe.
int? parseRappen(String input) {
  final t = input
      .trim()
      .replaceAll('’', '')
      .replaceAll("'", '')
      .replaceAll(' ', '')
      .replaceAll(',', '.');
  if (t.isEmpty) return null;
  final v = double.tryParse(t);
  if (v == null || v.isNaN || v.isInfinite) return null;
  return (v * 100).round();
}

/// Rappen -> Eingabetext ohne Tausendertrennzeichen, z. B. "1234.50".
String rappenToInput(int rappen) {
  final neg = rappen < 0;
  final abs = rappen.abs();
  return '${neg ? '-' : ''}${abs ~/ 100}.${_two(abs % 100)}';
}

String dayLabel(DateTime d) => '${_two(d.day)}.${_two(d.month)}.${d.year}';

const _weekdays = ['Montag', 'Dienstag', 'Mittwoch', 'Donnerstag', 'Freitag', 'Samstag', 'Sonntag'];
const _months = ['Januar', 'Februar', 'März', 'April', 'Mai', 'Juni', 'Juli', 'August', 'September', 'Oktober', 'November', 'Dezember'];

String longDayLabel(DateTime d) => '${_weekdays[d.weekday - 1]}, ${d.day}. ${_months[d.month - 1]} ${d.year}';

/// Datum im Format, das PocketBase für Datumsfelder erwartet (nur der Tag zählt).
String pbDate(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${_two(d.month)}-${_two(d.day)} 00:00:00.000Z';

/// PocketBase-Datum -> lokales Datum ohne Uhrzeit.
DateTime parsePbDate(String? s) {
  if (s == null || s.length < 10) return DateTime.now();
  final y = int.tryParse(s.substring(0, 4)) ?? 2000;
  final m = int.tryParse(s.substring(5, 7)) ?? 1;
  final d = int.tryParse(s.substring(8, 10)) ?? 1;
  return DateTime(y, m, d);
}

DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);
