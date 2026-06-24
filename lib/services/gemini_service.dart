import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:google_generative_ai/google_generative_ai.dart';
import 'package:path_provider/path_provider.dart';
import '../models/exam_model.dart';

class GeminiService {
  static final GeminiService _instance = GeminiService._internal();
  factory GeminiService() => _instance;
  GeminiService._internal();

  static const _apiKeys = [
    'AIzaSyA82cLSZigxFe2eQu7y1gZLlXVGE8pHFhU',
  ];

  final Map<int, DateTime> _exhaustedUntil = {};
  int _currentIndex = 0;

  bool _isExhausted(int index) {
    final until = _exhaustedUntil[index];
    if (until == null) return false;
    if (DateTime.now().isAfter(until)) { _exhaustedUntil.remove(index); return false; }
    return true;
  }

  void _markExhausted(int index) {
    final now = DateTime.now().toUtc();
    _exhaustedUntil[index] = DateTime.utc(now.year, now.month, now.day + 1);
  }

  bool _isRateLimit(Object error) {
    final msg = error.toString().toLowerCase();
    return msg.contains('429') ||
        msg.contains('resource has been exhausted') ||
        msg.contains('quota exceeded') ||
        msg.contains('rate_limit_exceeded');
  }

  int _findAvailableKey() {
    for (int i = 0; i < _apiKeys.length; i++) {
      final idx = (_currentIndex + i) % _apiKeys.length;
      if (!_isExhausted(idx)) return idx;
    }
    return -1;
  }

  GenerativeModel _model(int idx) => GenerativeModel(
    model: 'gemini-2.5-flash',
    apiKey: _apiKeys[idx],
    generationConfig: GenerationConfig(responseMimeType: 'application/json'),
  );

  // Reads raw PDF bytes from local cache — works for both text and image PDFs
  Future<Uint8List> _readPdfBytes(String bookId) async {
    final dir = await getApplicationDocumentsDirectory();
    final file = File('${dir.path}/books/$bookId.pdf');
    if (!await file.exists()) {
      throw Exception('សៀវភៅមិនទាន់ទាញយក។ សូមបើកសៀវភៅនេះម្ដងសិន។');
    }
    return file.readAsBytes();
  }

  // Builds a multimodal Content: PDF bytes (vision) + text prompt
  Content _pdfContent(Uint8List pdfBytes, String prompt) => Content.multi([
    DataPart('application/pdf', pdfBytes),
    TextPart(prompt),
  ]);

  // ── Step 1: Send PDF → Gemini reads pages visually → returns lesson list ──

  Future<List<String>> extractLessons(String bookId) async {
    final bytes = await _readPdfBytes(bookId);
    final idx = _findAvailableKey();
    if (idx == -1) throw Exception('សោ API អស់ប្រើ។ សូមព្យាយាមម្ដងទៀតថ្ងៃស្អែក។');

    const prompt = '''
អ្នកជាជំនួយការអប់រំ។ សូមមើលឯកសារ PDF នេះ ហើយស្រង់ចេញបញ្ជីមេរៀន ជំពូក ឬប្រធានបទចំបងៗទាំងអស់ដែលមាននៅក្នុងសៀវភៅ។

ការណែនាំ:
- ស្រង់ចំណងជើងមេរៀន / ជំពូក / ប្រធានបទ
- ប្រើភាសាខ្មែរ ឬភាសាដើមនៃសៀវភៅ
- ត្រឡប់មកជា JSON Array ប៉ុណ្ណោះ — គ្មាន markdown គ្មានអក្សរបន្ថែម
- ឧទាហរណ៍: ["មេរៀនទី១: ចំណងជើង", "មេរៀនទី២: ចំណងជើង"]
''';

    try {
      final response = await _model(idx).generateContent([_pdfContent(bytes, prompt)]);
      final raw = response.text ?? '[]';
      final cleaned = raw.replaceAll(RegExp(r'```json|```'), '').trim();
      final list = jsonDecode(cleaned) as List;
      return list.map((e) => e.toString()).toList();
    } catch (e) {
      if (_isRateLimit(e)) {
        _markExhausted(idx);
        throw Exception('សោ API អស់ប្រើ។ សូមព្យាយាមម្ដងទៀតថ្ងៃស្អែក។');
      }
      throw Exception('Gemini error: $e');
    }
  }

  // ── Step 2: Send PDF + selected lessons → Gemini generates exam in Khmer ──

  Future<ExamModel> generateExam({
    required String bookId,
    required String bookName,
    required List<String> selectedLessons,
    int mcqCount = 5,
    int fillBlankCount = 5,
    int matchingCount = 5,
    int shortAnswerCount = 5,
  }) async {
    final bytes = await _readPdfBytes(bookId);

    final lessonScope = selectedLessons.isNotEmpty
        ? 'ផ្អែកលើមេរៀនទាំងនេះតែប៉ុណ្ណោះ:\n${selectedLessons.map((l) => '- $l').join('\n')}'
        : 'ផ្អែកលើខ្លឹមសារទាំងអស់នៅក្នុងសៀវភៅ';

    final prompt = '''
អ្នកជាអ្នកបង្កើតប្រឡងសម្រាប់ការអប់រំ។ សូមមើល PDF នេះ។ $lessonScope

បង្កើតសំណួរប្រឡង **ជាភាសាខ្មែរ** ចំនួន:
- $mcqCount សំណួរជ្រើសរើសច្រើន (ជម្រើស ក ខ គ ឃ)
- $fillBlankCount សំណួរបំពេញចន្លោះ (ប្រើ ___ សម្រាប់ចន្លោះ)
- $matchingCount គូផ្គូផ្គង
- $shortAnswerCount សំណួរចំលើយខ្លី

ត្រឡប់មកជា JSON ត្រឹមត្រូវ — គ្មាន markdown គ្មានអក្សរបន្ថែម:
{
  "title": "ប្រឡង: [ប្រធានបទជាភាសាខ្មែរ]",
  "mcq": [
    {"question": "សំណួរ?", "options": ["ក. ...", "ខ. ...", "គ. ...", "ឃ. ..."], "answer": "ក"}
  ],
  "fill_blank": [
    {"question": "ប្រយោគ ___ ចន្លោះ។", "answers": ["ចម្លើយ"]}
  ],
  "matching": {
    "pairs": [{"left": "ជួរឆ្វេង", "right": "ជួរស្ដាំ"}]
  },
  "short_answer": [
    {"question": "សំណួរ?", "sample_answer": "ចម្លើយគំរូ"}
  ]
}
''';

    for (int attempt = 0; attempt < _apiKeys.length; attempt++) {
      final idx = _findAvailableKey();
      if (idx == -1) throw Exception('សោ API អស់ប្រើ។ សូមព្យាយាមម្ដងទៀតថ្ងៃស្អែក។');
      _currentIndex = idx;
      try {
        final response = await _model(idx).generateContent([_pdfContent(bytes, prompt)]);
        final raw = response.text ?? '';
        final cleaned = raw.replaceAll(RegExp(r'```json|```'), '').trim();
        final json = jsonDecode(cleaned) as Map<String, dynamic>;
        return ExamModel.fromJson(json, bookName);
      } catch (e) {
        if (_isRateLimit(e)) {
          _markExhausted(idx);
          _currentIndex = (idx + 1) % _apiKeys.length;
        } else {
          throw Exception('Gemini error (key ${idx + 1}): $e');
        }
      }
    }
    throw Exception('API key exhausted. Try again tomorrow.');
  }
}
