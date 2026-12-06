import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:excel/excel.dart' as xl;
import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../calc.dart';
import '../format.dart';
import '../models.dart';
import '../state.dart';

const monthShort = ['Jan', 'Feb', 'Mär', 'Apr', 'Mai', 'Jun', 'Jul', 'Aug', 'Sep', 'Okt', 'Nov', 'Dez'];
const monthLong = ['Januar', 'Februar', 'März', 'April', 'Mai', 'Juni', 'Juli', 'August', 'September', 'Oktober', 'November', 'Dezember'];

/// Daten für einen Bericht: ein Monat ([month] gesetzt) oder ein ganzes Jahr.
class Report {
  final int year;
  final int? month;
  final bool onlyMine;
  late final List<Txn> txns;
  late final MonthTotals totals;
  late final List<MapEntry<String, int>> groups;
  late final List<MonthTotals> months; // 12 Monate des Jahres
  late final MonthTotals previous; // Vorjahr bzw. Vormonat

  Report(this.year, {this.month, this.onlyMine = false}) {
    bool scope(Txn t) => !onlyMine || isMine(t);
    txns = app.txns.where((t) => scope(t) && t.date.year == year && (month == null || t.date.month == month)).toList()
      ..sort((a, b) => a.date.compareTo(b.date));
    totals = totalsFor(txns);
    groups = expensesByGroup(txns);
    months = [for (var m = 1; m <= 12; m++) totalsFor(app.txns.where((t) => scope(t) && inMonth(t, year, m)))];
    if (month == null) {
      previous = totalsFor(app.txns.where((t) => scope(t) && t.date.year == year - 1));
    } else {
      final p = DateTime(year, month! - 1);
      previous = totalsFor(app.txns.where((t) => scope(t) && inMonth(t, p.year, p.month)));
    }
  }

  String get period => month == null ? '$year' : '${monthLong[month! - 1]} $year';
  String get fileStem => month == null ? 'myFinance_$year' : 'myFinance_${year}_${month.toString().padLeft(2, '0')}';
  String get householdName => (app.household?['name'] ?? 'Haushalt').toString();
}

String _kindLabel(String k) => switch (k) { 'income' => 'Einnahme', 'transfer' => 'Umbuchung', _ => 'Ausgabe' };

/// CHF ohne Sonderzeichen (für PDF-Standardschrift).
String chfPlain(int rappen) => chf(rappen).replaceAll('’', "'").replaceAll('−', '-');

double _chfValue(int rappen) => rappen / 100.0;

List<List<String>> _txnRows(Report r) => [
      for (final t in r.txns)
        [
          '${t.date.year}-${t.date.month.toString().padLeft(2, '0')}-${t.date.day.toString().padLeft(2, '0')}',
          _kindLabel(t.kind),
          app.account(t.accountId)?.label ?? '',
          app.account(t.toAccountId)?.label ?? '',
          app.category(t.categoryId)?.label ?? '',
          t.payee,
          t.note,
          (t.kind == 'expense' ? -t.amount / 100.0 : t.amount / 100.0).toStringAsFixed(2),
        ],
    ];

const _txnHeader = ['Datum', 'Art', 'Konto', 'Auf Konto', 'Kategorie', 'Händler/Empfänger', 'Notiz', 'Betrag CHF'];

// ---------------- CSV ----------------

List<int> buildCsv(Report r) {
  String cell(String s) => '"${s.replaceAll('"', '""')}"';
  final lines = [_txnHeader.map(cell).join(';'), for (final row in _txnRows(r)) row.map(cell).join(';')];
  // BOM, damit Excel die Umlaute richtig erkennt
  return [0xEF, 0xBB, 0xBF, ...utf8.encode(lines.join('\r\n'))];
}

// ---------------- Excel ----------------

List<int> buildXlsx(Report r) {
  final book = xl.Excel.createExcel();
  final defaultSheet = book.getDefaultSheet() ?? 'Sheet1';

  final sum = book['Übersicht'];
  sum.appendRow([xl.TextCellValue('myFinance – ${r.householdName}')]);
  sum.appendRow([xl.TextCellValue('Zeitraum'), xl.TextCellValue(r.period)]);
  sum.appendRow([]);
  sum.appendRow([xl.TextCellValue('Einnahmen'), xl.DoubleCellValue(_chfValue(r.totals.income))]);
  sum.appendRow([xl.TextCellValue('Ausgaben'), xl.DoubleCellValue(_chfValue(r.totals.expense))]);
  sum.appendRow([xl.TextCellValue('Gespart'), xl.DoubleCellValue(_chfValue(r.totals.saving))]);
  sum.appendRow([xl.TextCellValue('Übrig'), xl.DoubleCellValue(_chfValue(r.totals.rest))]);
  sum.appendRow([xl.TextCellValue('Sparquote %'), xl.IntCellValue(r.totals.savingRate ?? 0)]);
  sum.appendRow([]);
  sum.appendRow([xl.TextCellValue('Ausgaben nach Kategorie'), xl.TextCellValue('CHF')]);
  for (final g in r.groups) {
    sum.appendRow([xl.TextCellValue(g.key), xl.DoubleCellValue(_chfValue(g.value))]);
  }

  final months = book['Monate ${r.year}'];
  months.appendRow([for (final h in ['Monat', 'Einnahmen', 'Ausgaben', 'Gespart', 'Übrig']) xl.TextCellValue(h)]);
  for (var i = 0; i < 12; i++) {
    final m = r.months[i];
    months.appendRow([
      xl.TextCellValue(monthLong[i]),
      xl.DoubleCellValue(_chfValue(m.income)),
      xl.DoubleCellValue(_chfValue(m.expense)),
      xl.DoubleCellValue(_chfValue(m.saving)),
      xl.DoubleCellValue(_chfValue(m.rest)),
    ]);
  }

  final tx = book['Buchungen'];
  tx.appendRow([for (final h in _txnHeader) xl.TextCellValue(h)]);
  for (final t in r.txns) {
    tx.appendRow([
      xl.DateCellValue(year: t.date.year, month: t.date.month, day: t.date.day),
      xl.TextCellValue(_kindLabel(t.kind)),
      xl.TextCellValue(app.account(t.accountId)?.label ?? ''),
      xl.TextCellValue(app.account(t.toAccountId)?.label ?? ''),
      xl.TextCellValue(app.category(t.categoryId)?.label ?? ''),
      xl.TextCellValue(t.payee),
      xl.TextCellValue(t.note),
      xl.DoubleCellValue(t.kind == 'expense' ? -t.amount / 100.0 : t.amount / 100.0),
    ]);
  }

  final acc = book['Konten'];
  acc.appendRow([for (final h in ['Besitzer', 'Konto', 'Bank', 'Saldo']) xl.TextCellValue(h)]);
  for (final a in app.accounts) {
    acc.appendRow([
      xl.TextCellValue(a.ownerName),
      xl.TextCellValue(a.name),
      xl.TextCellValue(a.bank),
      xl.DoubleCellValue(_chfValue(app.balances[a.id] ?? 0)),
    ]);
  }

  book.setDefaultSheet('Übersicht');
  if (defaultSheet != 'Übersicht') book.delete(defaultSheet);
  return book.encode() ?? <int>[];
}

// ---------------- PDF ----------------

Future<List<int>> buildPdf(Report r) async {
  final doc = pw.Document(title: 'myFinance ${r.period}');
  final green = PdfColor.fromHex('#1B6B5A');
  pw.Widget kpi(String label, int value) => pw.Container(
        width: 120,
        padding: const pw.EdgeInsets.all(8),
        decoration: pw.BoxDecoration(color: PdfColor.fromHex('#EEF5F3')),
        child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Text(label, style: const pw.TextStyle(fontSize: 9)),
          pw.Text(chfPlain(value), style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold)),
        ]),
      );
  final maxGroup = r.groups.isEmpty ? 1 : r.groups.first.value;

  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.all(36),
    build: (ctx) => [
      pw.Text('Finanzbericht ${r.period}', style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold, color: green)),
      pw.Text('${r.householdName}${r.onlyMine ? ' - nur eigene und gemeinsame Konten' : ''}', style: const pw.TextStyle(fontSize: 10)),
      pw.SizedBox(height: 16),
      pw.Wrap(spacing: 8, runSpacing: 8, children: [
        kpi('Einnahmen', r.totals.income),
        kpi('Ausgaben', r.totals.expense),
        kpi('Gespart', r.totals.saving),
        kpi('Übrig', r.totals.rest),
      ]),
      if (r.totals.savingRate != null) ...[
        pw.SizedBox(height: 6),
        pw.Text('Sparquote: ${r.totals.savingRate} %', style: const pw.TextStyle(fontSize: 10)),
      ],
      pw.SizedBox(height: 18),
      pw.Text('Ausgaben nach Kategorie', style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
      pw.SizedBox(height: 6),
      for (final g in r.groups)
        pw.Padding(
          padding: const pw.EdgeInsets.symmetric(vertical: 2),
          child: pw.Row(children: [
            pw.SizedBox(width: 160, child: pw.Text(g.key, style: const pw.TextStyle(fontSize: 9))),
            pw.Container(width: 220 * g.value / maxGroup, height: 8, color: green),
            pw.SizedBox(width: 6),
            pw.Text(chfPlain(g.value), style: const pw.TextStyle(fontSize: 9)),
          ]),
        ),
      if (r.month == null) ...[
        pw.SizedBox(height: 18),
        pw.Text('Monate', style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 6),
        pw.TableHelper.fromTextArray(
          headers: ['Monat', 'Einnahmen', 'Ausgaben', 'Gespart', 'Übrig'],
          data: [
            for (var i = 0; i < 12; i++)
              [monthLong[i], chfPlain(r.months[i].income), chfPlain(r.months[i].expense), chfPlain(r.months[i].saving), chfPlain(r.months[i].rest)],
          ],
          cellStyle: const pw.TextStyle(fontSize: 9),
          headerStyle: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold),
        ),
      ],
      pw.SizedBox(height: 18),
      pw.Text('Buchungen', style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
      pw.SizedBox(height: 6),
      pw.TableHelper.fromTextArray(
        headers: ['Datum', 'Konto', 'Kategorie', 'Händler', 'Betrag'],
        data: [
          for (final t in r.txns)
            [
              dayLabel(t.date),
              app.account(t.accountId)?.name ?? '',
              app.category(t.categoryId)?.name ?? (t.kind == 'transfer' ? 'Umbuchung' : ''),
              t.payee,
              chfPlain(t.kind == 'expense' ? -t.amount : t.amount),
            ],
        ],
        cellStyle: const pw.TextStyle(fontSize: 8),
        headerStyle: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold),
      ),
    ],
  ));
  return doc.save();
}

// ---------------- PowerPoint ----------------

String _esc(String s) => s.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;').replaceAll('"', '&quot;');

const _ns = 'xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" '
    'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" '
    'xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main"';

const _slideW = 12192000;
const _slideH = 6858000;

class _Slide {
  final _shapes = StringBuffer();
  int _id = 2;

  void box(int x, int y, int w, int h,
      {String text = '', int size = 1800, bool bold = false, String color = '1F2933', String? fill, String align = 'l', String anchor = 't'}) {
    final id = _id++;
    final f = fill == null ? '<a:noFill/>' : '<a:solidFill><a:srgbClr val="$fill"/></a:solidFill>';
    final body = StringBuffer();
    for (final line in text.split('\n')) {
      body.write('<a:p><a:pPr algn="$align"/><a:r><a:rPr lang="de-CH" sz="$size" b="${bold ? 1 : 0}" dirty="0">'
          '<a:solidFill><a:srgbClr val="$color"/></a:solidFill></a:rPr><a:t>${_esc(line)}</a:t></a:r></a:p>');
    }
    _shapes.write('<p:sp><p:nvSpPr><p:cNvPr id="$id" name="Form $id"/><p:cNvSpPr/><p:nvPr/></p:nvSpPr>'
        '<p:spPr><a:xfrm><a:off x="$x" y="$y"/><a:ext cx="${w < 1 ? 1 : w}" cy="${h < 1 ? 1 : h}"/></a:xfrm>'
        '<a:prstGeom prst="rect"><a:avLst/></a:prstGeom>$f<a:ln><a:noFill/></a:ln></p:spPr>'
        '<p:txBody><a:bodyPr wrap="square" lIns="91440" tIns="45720" rIns="91440" bIns="45720" anchor="$anchor"/>'
        '<a:lstStyle/>$body</p:txBody></p:sp>');
  }

  void title(String t) => box(609600, 380000, _slideW - 1219200, 700000, text: t, size: 3000, bold: true);

  String xml() => '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><p:sld $_ns><p:cSld><p:spTree>'
      '<p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr>'
      '<p:grpSpPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="0" cy="0"/><a:chOff x="0" y="0"/><a:chExt cx="0" cy="0"/></a:xfrm></p:grpSpPr>'
      '$_shapes</p:spTree></p:cSld><p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr></p:sld>';
}

const _green = '1B6B5A';
const _red = 'C62828';
const _incomeGreen = '2E7D32';
const _light = 'EEF5F3';

List<_Slide> _reportSlides(Report r) {
  final slides = <_Slide>[];
  final isYear = r.month == null;

  // 1 Titel
  final s1 = _Slide()
    ..box(0, 0, _slideW, _slideH, fill: _green)
    ..box(914400, 2200000, _slideW - 1828800, 1400000,
        text: isYear ? 'Jahresrückblick ${r.year}' : 'Monatsbericht ${r.period}', size: 4400, bold: true, color: 'FFFFFF', anchor: 'b')
    ..box(914400, 3700000, _slideW - 1828800, 800000, text: '${r.householdName} · myFinance', size: 2000, color: 'D8EFE9');
  slides.add(s1);

  // 2 Kennzahlen
  final s2 = _Slide()..title(isYear ? 'Das Jahr in Zahlen' : 'Der Monat in Zahlen');
  final kpis = [
    ('Einnahmen', chf(r.totals.income), _incomeGreen),
    ('Ausgaben', chf(r.totals.expense), _red),
    ('Gespart', chf(r.totals.saving), _green),
    ('Sparquote', r.totals.savingRate == null ? '–' : '${r.totals.savingRate} %', '1F2933'),
  ];
  for (var i = 0; i < kpis.length; i++) {
    s2.box(609600 + i * 2800000, 1600000, 2600000, 1600000,
        text: '${kpis[i].$1}\n${kpis[i].$2}', size: 2400, bold: true, color: kpis[i].$3, fill: _light, align: 'ctr', anchor: 'ctr');
  }
  final prev = r.previous;
  final diff = r.totals.expense - prev.expense;
  s2.box(609600, 3600000, _slideW - 1219200, 1200000,
      text: '${isYear ? 'Vorjahr' : 'Vormonat'}: Einnahmen ${chf(prev.income)}, Ausgaben ${chf(prev.expense)}\n'
          'Ausgaben ${diff >= 0 ? 'höher' : 'tiefer'} um ${chf(diff.abs())}',
      size: 1600, color: '52606D');
  slides.add(s2);

  // 3 Monatsverlauf (nur Jahr)
  if (isYear) {
    final s3 = _Slide()..title('Einnahmen und Ausgaben pro Monat');
    final maxV = r.months.fold<int>(1, (m, t) => [m, t.income, t.expense].reduce((a, b) => a > b ? a : b));
    const chartH = 3800000;
    const baseY = 5600000;
    const colW = 880000;
    for (var i = 0; i < 12; i++) {
      final x = 750000 + i * colW;
      final hi = (chartH * r.months[i].income / maxV).round();
      final he = (chartH * r.months[i].expense / maxV).round();
      s3.box(x, baseY - hi, 340000, hi, fill: _incomeGreen);
      s3.box(x + 360000, baseY - he, 340000, he, fill: _red);
      s3.box(x - 60000, baseY + 60000, 820000, 400000, text: monthShort[i], size: 1200, align: 'ctr');
    }
    s3.box(609600, 6150000, 6000000, 400000, text: '■ Einnahmen   ■ Ausgaben', size: 1200, color: '52606D');
    slides.add(s3);
  }

  // 4 Kategorien
  final s4 = _Slide()..title('Ausgaben nach Kategorie');
  final top = r.groups.take(8).toList();
  final maxG = top.isEmpty ? 1 : top.first.value;
  for (var i = 0; i < top.length; i++) {
    final y = 1350000 + i * 620000;
    final w = (5800000 * top[i].value / maxG).round();
    s4
      ..box(609600, y, 3000000, 500000, text: top[i].key, size: 1500, anchor: 'ctr')
      ..box(3700000, y + 90000, w, 320000, fill: _green)
      ..box(3700000 + w + 100000, y, 2200000, 500000, text: chf(top[i].value), size: 1500, bold: true, anchor: 'ctr');
  }
  if (top.isEmpty) s4.box(609600, 1500000, 8000000, 600000, text: 'Keine Ausgaben im Zeitraum.', size: 1800);
  slides.add(s4);

  // 5 Konten
  final s5 = _Slide()..title('Kontostände heute');
  final accs = app.activeAccounts.where((a) => a.currency == 'CHF').toList();
  final perCol = 9;
  for (var i = 0; i < accs.length && i < perCol * 2; i++) {
    final col = i ~/ perCol;
    final row = i % perCol;
    final a = accs[i];
    s5.box(609600 + col * 5600000, 1300000 + row * 540000, 5400000, 480000,
        text: '${a.ownerName}: ${a.name}  ·  ${chf(app.balances[a.id] ?? 0)}', size: 1300, anchor: 'ctr');
  }
  slides.add(s5);
  return slides;
}

Future<List<int>> buildPptx(Report r) async {
  final base = (await rootBundle.load('assets/pptx_base.pptx')).buffer.asUint8List();
  final archive = ZipDecoder().decodeBytes(base);
  final files = <String, List<int>>{};
  for (final f in archive.files) {
    if (!f.isFile) continue;
    files[f.name] = List<int>.from(f.content as List<int>);
  }

  final slides = _reportSlides(r);
  var contentTypes = utf8.decode(files['[Content_Types].xml']!);
  var presRels = utf8.decode(files['ppt/_rels/presentation.xml.rels']!);
  var pres = utf8.decode(files['ppt/presentation.xml']!);
  const slideRel = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slideLayout" '
      'Target="../slideLayouts/slideLayout7.xml"/></Relationships>';
  final ids = StringBuffer();
  for (var i = 1; i <= slides.length; i++) {
    files['ppt/slides/slide$i.xml'] = utf8.encode(slides[i - 1].xml());
    files['ppt/slides/_rels/slide$i.xml.rels'] = utf8.encode(slideRel);
    contentTypes = contentTypes.replaceFirst('</Types>',
        '<Override PartName="/ppt/slides/slide$i.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.slide+xml"/></Types>');
    presRels = presRels.replaceFirst('</Relationships>',
        '<Relationship Id="rIdS$i" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slide" Target="slides/slide$i.xml"/></Relationships>');
    ids.write('<p:sldId id="${255 + i}" r:id="rIdS$i"/>');
  }
  pres = pres.replaceFirst('</p:sldMasterIdLst>', '</p:sldMasterIdLst><p:sldIdLst>$ids</p:sldIdLst>');
  files['[Content_Types].xml'] = utf8.encode(contentTypes);
  files['ppt/_rels/presentation.xml.rels'] = utf8.encode(presRels);
  files['ppt/presentation.xml'] = utf8.encode(pres);

  final out = Archive();
  final ct = files.remove('[Content_Types].xml')!;
  out.addFile(ArchiveFile('[Content_Types].xml', ct.length, ct));
  files.forEach((name, data) => out.addFile(ArchiveFile(name, data.length, data)));
  final zipped = ZipEncoder().encode(out);
  return List<int>.from(zipped ?? <int>[]);
}
