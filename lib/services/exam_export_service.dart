import 'dart:convert';
import 'dart:io';
import 'package:archive/archive.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import '../models/exam_model.dart';

class ExamExportService {
  static final ExamExportService _instance = ExamExportService._internal();
  factory ExamExportService() => _instance;
  ExamExportService._internal();

  String _khmerNum(int n) {
    const kh = '០១២៣៤៥៦៧៨៩';
    return n.toString().split('').map((d) => kh[int.parse(d)]).join();
  }

  static const _khmerAlpha = ['ក', 'ខ', 'គ', 'ឃ', 'ង', 'ច'];

  static const _regularFontPaths = [
    '/system/fonts/NotoSansKhmer-Regular.ttf',
    '/system/fonts/NotoSansKhmer.ttf',
    '/system/fonts/KhmerOS.ttf',
    '/system/fonts/Khmer.ttf',
  ];

  static const _boldFontPaths = [
    '/system/fonts/NotoSansKhmer-Bold.ttf',
    '/system/fonts/NotoSansKhmer-SemiBold.ttf',
    '/system/fonts/KhmerOS-bold.ttf',
  ];

  Future<pw.Font?> _tryFont(List<String> paths) async {
    for (final p in paths) {
      try {
        final f = File(p);
        if (await f.exists()) {
          final bytes = await f.readAsBytes();
          return pw.Font.ttf(bytes.buffer.asByteData());
        }
      } catch (_) {}
    }
    return null;
  }

  Future<Directory> _saveDir() async {
    try {
      final ext = await getExternalStorageDirectory();
      if (ext != null) {
        final dir = Directory('${ext.path}/KhmerExams');
        if (!await dir.exists()) await dir.create(recursive: true);
        return dir;
      }
    } catch (_) {}
    final app = await getApplicationDocumentsDirectory();
    final dir = Directory('${app.path}/KhmerExams');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  String _safeName(ExamModel exam) =>
      exam.title.replaceAll(RegExp(r'[^a-zA-Z0-9_\-]'), '_');

  // ── DOCX ────────────────────────────────────────────────────────────────────

  Future<String> saveAsDocx(ExamModel exam) async {
    final archive = Archive();

    void add(String name, String xml) {
      final bytes = utf8.encode(xml);
      archive.addFile(ArchiveFile(name, bytes.length, bytes));
    }

    add('[Content_Types].xml', _contentTypes());
    add('_rels/.rels', _rootRels());
    add('word/_rels/document.xml.rels', _docRels());
    add('word/document.xml', _buildDocXml(exam));

    final zip = ZipEncoder().encode(archive);
    if (zip == null) throw Exception('Failed to encode DOCX archive');

    final dir = await _saveDir();
    final path = '${dir.path}/${_safeName(exam)}_${DateTime.now().millisecondsSinceEpoch}.docx';
    await File(path).writeAsBytes(zip);
    return path;
  }

  String _contentTypes() =>
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
      '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
      '<Default Extension="xml" ContentType="application/xml"/>'
      '<Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>'
      '</Types>';

  String _rootRels() =>
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>'
      '</Relationships>';

  String _docRels() =>
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"/>';

  String _esc(String s) => s
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;');

  // Centered paragraph
  String _cp(String t, {int sz = 24, bool b = true}) {
    final bold = b ? '<w:b/><w:bCs/>' : '';
    return '<w:p>'
        '<w:pPr><w:jc w:val="center"/></w:pPr>'
        '<w:r><w:rPr>$bold<w:sz w:val="$sz"/><w:szCs w:val="$sz"/></w:rPr>'
        '<w:t>${_esc(t)}</w:t></w:r>'
        '</w:p>\n';
  }

  // Left paragraph with optional indent and bold
  String _lp(String t, {int sz = 20, bool b = false, int? indent}) {
    final bold = b ? '<w:b/><w:bCs/>' : '';
    final ind = indent != null ? '<w:ind w:left="$indent"/>' : '';
    return '<w:p>'
        '<w:pPr>$ind</w:pPr>'
        '<w:r><w:rPr>$bold<w:sz w:val="$sz"/><w:szCs w:val="$sz"/></w:rPr>'
        '<w:t xml:space="preserve">${_esc(t)}</w:t></w:r>'
        '</w:p>\n';
  }

  String get _br => '<w:p/>\n';

  String _buildDocXml(ExamModel exam) {
    final buf = StringBuffer();
    buf.write('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
        '<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">\n'
        '<w:body>\n');

    // ── Header ──
    buf.write(_cp('ប្រឡងឆមាស', sz: 28));
    buf.write(_cp(exam.title, sz: 24));
    buf.write(_cp('មុខវិជ្ជា: ${exam.bookName}     រយៈពេល: ៦០ នាទី', sz: 20, b: false));
    buf.write(_br);

    // ── MCQ ──
    if (exam.mcq.isNotEmpty) {
      buf.write(_lp(
        '(${_khmerNum(exam.mcq.length * 2)} ពិន្ទុ) ចូរគូសសញ្ញា ✓ ចំពោះចម្លើយត្រឹមត្រូវ:',
        b: true,
      ));
      for (int i = 0; i < exam.mcq.length; i++) {
        final q = exam.mcq[i];
        buf.write(_lp('${_khmerNum(i + 1)}. ${q.question}', indent: 360));
        final opts = q.options.map((o) => '☐ $o').join('        ');
        buf.write(_lp(opts, indent: 720));
      }
      buf.write(_br);
    }

    // ── Fill blank ──
    if (exam.fillBlank.isNotEmpty) {
      buf.write(_lp(
        '(${_khmerNum(exam.fillBlank.length * 2)} ពិន្ទុ) ចូរបំពេញចន្លោះ:',
        b: true,
      ));
      for (int i = 0; i < exam.fillBlank.length; i++) {
        final text = exam.fillBlank[i].question.replaceAll('___', '………………');
        buf.write(_lp('${_khmerNum(i + 1)}. $text', indent: 360));
      }
      buf.write(_br);
    }

    // ── Matching ──
    if (exam.matching.isNotEmpty) {
      buf.write(_lp(
        '(${_khmerNum(exam.matching.length * 2)} ពិន្ទុ) ចូរផ្គូផ្គងជួរ ក ជាមួយជួរ ខ:',
        b: true,
      ));
      buf.write(_lp('ជួរ ក                                         ជួរ ខ', b: true, indent: 360));
      for (int i = 0; i < exam.matching.length; i++) {
        final pair = exam.matching[i];
        final alpha = i < _khmerAlpha.length ? _khmerAlpha[i] : '${i + 1}';
        buf.write(_lp(
          '${_khmerNum(i + 1)}. ${pair.left}               $alpha. ${pair.right}',
          indent: 360,
        ));
      }
      buf.write(_br);
    }

    // ── Short answer ──
    if (exam.shortAnswer.isNotEmpty) {
      buf.write(_lp(
        '(${_khmerNum(exam.shortAnswer.length * 5)} ពិន្ទុ) ចូរឆ្លើយសំណួរខាងក្រោម:',
        b: true,
      ));
      for (int i = 0; i < exam.shortAnswer.length; i++) {
        buf.write(_lp('${_khmerNum(i + 1)}. ${exam.shortAnswer[i].question}', indent: 360));
        buf.write(_lp('……………………………………………………………………………………………………………………………………………', indent: 720));
        buf.write(_lp('……………………………………………………………………………………………………………………………………………', indent: 720));
      }
    }

    // Section properties must be last element in body
    buf.write('<w:sectPr>'
        '<w:pgSz w:w="11907" w:h="16839"/>'
        '<w:pgMar w:top="1134" w:right="851" w:bottom="1134" w:left="1134"/>'
        '</w:sectPr>\n'
        '</w:body>\n'
        '</w:document>');
    return buf.toString();
  }

  // ── PDF ─────────────────────────────────────────────────────────────────────

  Future<String> saveAsPdf(ExamModel exam) async {
    final regular = await _tryFont(_regularFontPaths);
    final bold = await _tryFont(_boldFontPaths) ?? regular;

    pw.TextStyle ts(double size, {bool b = false}) => pw.TextStyle(
          font: b ? bold : regular,
          fontSize: size,
        );

    final doc = pw.Document();

    doc.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(42, 42, 42, 42),
      build: (ctx) {
        final w = <pw.Widget>[];

        // Header
        w.add(pw.Center(child: pw.Text('ប្រឡងឆមាស', style: ts(20, b: true))));
        w.add(pw.SizedBox(height: 4));
        w.add(pw.Center(child: pw.Text(exam.title, style: ts(15, b: true))));
        w.add(pw.SizedBox(height: 4));
        w.add(pw.Center(
            child: pw.Text('មុខវិជ្ជា: ${exam.bookName}     រយៈពេល: ៦០ នាទី',
                style: ts(11))));
        w.add(pw.Divider(height: 16, thickness: 0.8));
        w.add(pw.SizedBox(height: 6));

        // MCQ
        if (exam.mcq.isNotEmpty) {
          w.add(pw.Text(
            '(${_khmerNum(exam.mcq.length * 2)} ពិន្ទុ) ចូរគូសសញ្ញា ✓ ចំពោះចម្លើយត្រឹមត្រូវ:',
            style: ts(11, b: true),
          ));
          w.add(pw.SizedBox(height: 6));
          for (int i = 0; i < exam.mcq.length; i++) {
            final q = exam.mcq[i];
            w.add(pw.Padding(
              padding: const pw.EdgeInsets.only(left: 14, bottom: 3),
              child: pw.Text('${_khmerNum(i + 1)}. ${q.question}', style: ts(11)),
            ));
            final opts = q.options.map((o) => '☐  $o').join('   ');
            w.add(pw.Padding(
              padding: const pw.EdgeInsets.only(left: 28, bottom: 7),
              child: pw.Text(opts, style: ts(10)),
            ));
          }
          w.add(pw.SizedBox(height: 10));
        }

        // Fill blank
        if (exam.fillBlank.isNotEmpty) {
          w.add(pw.Text(
            '(${_khmerNum(exam.fillBlank.length * 2)} ពិន្ទុ) ចូរបំពេញចន្លោះ:',
            style: ts(11, b: true),
          ));
          w.add(pw.SizedBox(height: 6));
          for (int i = 0; i < exam.fillBlank.length; i++) {
            final text = exam.fillBlank[i].question.replaceAll('___', '………………');
            w.add(pw.Padding(
              padding: const pw.EdgeInsets.only(left: 14, bottom: 7),
              child: pw.Text('${_khmerNum(i + 1)}. $text', style: ts(11)),
            ));
          }
          w.add(pw.SizedBox(height: 10));
        }

        // Matching
        if (exam.matching.isNotEmpty) {
          w.add(pw.Text(
            '(${_khmerNum(exam.matching.length * 2)} ពិន្ទុ) ចូរផ្គូផ្គងជួរ ក ជាមួយជួរ ខ:',
            style: ts(11, b: true),
          ));
          w.add(pw.SizedBox(height: 6));
          for (int i = 0; i < exam.matching.length; i++) {
            final pair = exam.matching[i];
            final alpha = i < _khmerAlpha.length ? _khmerAlpha[i] : '${i + 1}';
            w.add(pw.Padding(
              padding: const pw.EdgeInsets.only(left: 14, bottom: 6),
              child: pw.Row(children: [
                pw.Expanded(
                    child: pw.Text('${_khmerNum(i + 1)}. ${pair.left}', style: ts(11))),
                pw.Expanded(child: pw.Text('$alpha. ${pair.right}', style: ts(11))),
              ]),
            ));
          }
          w.add(pw.SizedBox(height: 10));
        }

        // Short answer
        if (exam.shortAnswer.isNotEmpty) {
          w.add(pw.Text(
            '(${_khmerNum(exam.shortAnswer.length * 5)} ពិន្ទុ) ចូរឆ្លើយសំណួរខាងក្រោម:',
            style: ts(11, b: true),
          ));
          w.add(pw.SizedBox(height: 6));
          for (int i = 0; i < exam.shortAnswer.length; i++) {
            w.add(pw.Padding(
              padding: const pw.EdgeInsets.only(left: 14, bottom: 3),
              child: pw.Text('${_khmerNum(i + 1)}. ${exam.shortAnswer[i].question}',
                  style: ts(11)),
            ));
            w.add(pw.Padding(
              padding: const pw.EdgeInsets.only(left: 28, bottom: 2),
              child: pw.Text('…………………………………………………………………………………………………………………', style: ts(10)),
            ));
            w.add(pw.Padding(
              padding: const pw.EdgeInsets.only(left: 28, bottom: 8),
              child: pw.Text('…………………………………………………………………………………………………………………', style: ts(10)),
            ));
          }
        }

        return w;
      },
    ));

    final dir = await _saveDir();
    final path = '${dir.path}/${_safeName(exam)}_${DateTime.now().millisecondsSinceEpoch}.pdf';
    await File(path).writeAsBytes(await doc.save());
    return path;
  }
}
