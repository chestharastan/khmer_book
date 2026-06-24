import 'dart:math';
import 'dart:ui';
import 'package:flutter/material.dart';
import '../models/book_model.dart';
import '../models/exam_model.dart';
import '../services/drive_save_service.dart';
import '../services/exam_export_service.dart';
import '../services/gemini_service.dart';
import '../services/google_drive_service.dart';

enum _ExamState { idle, fetchingLessons, selectingLessons, loading }

enum _QSection { mcq, fill, match, sa }

const _brown = Color(0xFF18181B);
const _gold = Color(0xFFA1A1AA);
const _bg = Color(0xFFF5F5F7);
const _surface = Color(0xF2FFFFFF);
const _textDark = Color(0xFF18181B);
const _textMid = Color(0xFF71717A);
const _line = Color(0xFFE5E5EA);
const _hairline = Color(0x4D3F3F46);

class AiExamScreen extends StatefulWidget {
  final bool isKhmer;
  final VoidCallback onToggleLanguage;
  const AiExamScreen({
    super.key,
    required this.isKhmer,
    required this.onToggleLanguage,
  });

  @override
  State<AiExamScreen> createState() => _AiExamScreenState();
}

class _AiExamScreenState extends State<AiExamScreen> {
  final _gemini = GeminiService();
  final _saver = DriveSaveService();
  final _driveService = GoogleDriveService();

  List<BookModel> _books = [];
  BookModel? _selectedBook;
  _ExamState _state = _ExamState.idle;
  String _loadingMsg = '';
  String? _error;
  List<ExamModel> _savedExams = [];

  int _mcqCount = 2;
  int _fillCount = 2;
  int _matchCount = 2;
  int _saCount = 2;

  final List<_QSection> _sectionOrder = [
    _QSection.mcq,
    _QSection.fill,
    _QSection.match,
    _QSection.sa,
  ];

  List<String> _availableLessons = [];
  final Set<int> _selectedLessonIndices = {};

  @override
  void initState() {
    super.initState();
    _loadBooks();
    _loadSavedExams();
  }

  Future<void> _loadSavedExams() async {
    try {
      final exams = await _saver.loadSavedExams();
      if (mounted) setState(() => _savedExams = exams);
    } catch (_) {}
  }

  Future<void> _loadBooks() async {
    try {
      final lib = await _driveService.listBooks(
        folderId: GoogleDriveService.libraryFolderId,
      );
      final exam = await _driveService.listBooks(
        folderId: GoogleDriveService.examFolderId,
      );
      setState(() => _books = [...lib, ...exam]);
    } catch (_) {}
  }

  void _showSnack(String msg, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: error ? Colors.red.shade700 : Colors.green.shade700,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }

  bool get _hasQuestionSelection =>
      _mcqCount + _fillCount + _matchCount + _saCount > 0;

  // Step 1: send PDF to Gemini, get lesson list back
  Future<void> _fetchLessons() async {
    if (_selectedBook == null) {
      _showSnack(
        widget.isKhmer ? 'សូមជ្រើសរើសសៀវភៅ' : 'Please select a book',
        error: true,
      );
      return;
    }
    setState(() {
      _state = _ExamState.fetchingLessons;
      _loadingMsg = widget.isKhmer
          ? 'AI កំពុងស្វែងរកមេរៀន...'
          : 'AI is scanning lessons...';
      _error = null;
      _availableLessons = [];
      _selectedLessonIndices.clear();
    });
    try {
      final lessons = await _gemini.extractLessons(_selectedBook!.id);
      setState(() {
        _availableLessons = lessons;
        _selectedLessonIndices.addAll(List.generate(lessons.length, (i) => i));
        _state = _ExamState.selectingLessons;
      });
    } catch (e) {
      setState(() {
        _error = e.toString();
        _state = _ExamState.idle;
      });
      _showSnack(e.toString(), error: true);
    }
  }

  // Step 2: generate exam from selected lessons, then navigate to exam page
  Future<void> _generate() async {
    final selectedLessons = (_selectedLessonIndices.toList()..sort())
        .map((i) => _availableLessons[i])
        .toList();
    setState(() {
      _state = _ExamState.loading;
      _loadingMsg = widget.isKhmer
          ? 'AI កំពុងបង្កើតសំណួរ...'
          : 'AI is generating questions...';
    });
    try {
      final exam = await _gemini.generateExam(
        bookId: _selectedBook!.id,
        bookName: _selectedBook!.displayName,
        selectedLessons: selectedLessons,
        mcqCount: _mcqCount,
        fillBlankCount: _fillCount,
        matchingCount: _matchCount,
        shortAnswerCount: _saCount,
      );
      if (!mounted) return;
      // Auto-save silently — exam is preserved even if user never taps Save
      try {
        await _saver.saveExam(exam);
      } catch (_) {}
      if (!mounted) return;
      await _loadSavedExams();
      if (!mounted) return;
      setState(() => _state = _ExamState.selectingLessons);
      // ignore: use_build_context_synchronously
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => _ExamViewScreen(
            exam: exam,
            isKhmer: widget.isKhmer,
            sectionOrder: List.from(_sectionOrder),
          ),
        ),
      ).then((_) => _loadSavedExams());
    } catch (e) {
      setState(() {
        _error = e.toString();
        _state = _ExamState.selectingLessons;
      });
      _showSnack(e.toString(), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final km = widget.isKhmer;
    return Scaffold(
      backgroundColor: _bg,
      appBar: _buildAppBar(km),
      body: switch (_state) {
        _ExamState.loading || _ExamState.fetchingLessons => _buildLoading(km),
        _ExamState.selectingLessons => _buildLessonSelector(km),
        _ => _buildGenerator(km),
      },
    );
  }

  PreferredSizeWidget _buildAppBar(bool km) => AppBar(
    elevation: 0,
    backgroundColor: Colors.white.withValues(alpha: 0.72),
    surfaceTintColor: Colors.transparent,
    flexibleSpace: ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.62),
            border: const Border(
              bottom: BorderSide(color: _hairline, width: 0.5),
            ),
          ),
        ),
      ),
    ),
    foregroundColor: _textDark,
    title: Text(
      km ? 'AI ជំនួយការ' : 'AI Assistant',
      style: const TextStyle(
        fontWeight: FontWeight.normal,
        fontSize: 18,
        letterSpacing: -0.1,
      ),
    ),
    actions: [
      PopupMenuButton<String>(
        icon: const Icon(Icons.language, color: _textDark),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        onSelected: (v) {
          if (v == 'language') widget.onToggleLanguage();
        },
        itemBuilder: (_) => [
          PopupMenuItem(
            value: 'language',
            child: Row(
              children: [
                const Icon(Icons.translate, color: _brown, size: 20),
                const SizedBox(width: 10),
                Text(km ? 'Switch to English' : 'ភាសាខ្មែរ'),
              ],
            ),
          ),
        ],
      ),
    ],
  );

  Widget _buildLoading(bool km) => Center(
    child: _GlassPanel(
      margin: const EdgeInsets.symmetric(horizontal: 40),
      padding: const EdgeInsets.all(28),
      radius: 20,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const CircularProgressIndicator(color: _brown, strokeWidth: 3),
          const SizedBox(height: 20),
          const Icon(Icons.auto_awesome, color: _gold, size: 32),
          const SizedBox(height: 12),
          Text(
            _loadingMsg,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: _textDark,
              fontSize: 15,
              fontWeight: FontWeight.normal,
            ),
          ),
        ],
      ),
    ),
  );

  // ── Generator ──────────────────────────────────────────────────────────────

  Widget _buildGenerator(bool km) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 34),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Book selection
          _Card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _CardHeader(
                  icon: Icons.menu_book,
                  title: km ? 'ជ្រើសសៀវភៅ' : 'Select Book',
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 4, 18, 18),
                  child: _books.isEmpty
                      ? OutlinedButton.icon(
                          onPressed: _loadBooks,
                          icon: const Icon(Icons.refresh, size: 18),
                          label: Text(km ? 'ផ្ទុកសៀវភៅ' : 'Load books'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: _brown,
                            side: const BorderSide(color: _brown),
                          ),
                        )
                      : DropdownButtonFormField<BookModel>(
                          initialValue: _selectedBook,
                          hint: Text(
                            km ? 'ជ្រើសសៀវភៅ...' : 'Choose a book...',
                            style: const TextStyle(
                              color: _textMid,
                              fontSize: 14,
                            ),
                          ),
                          isExpanded: true,
                          decoration: _dropdownDeco(),
                          items: _books
                              .map(
                                (b) => DropdownMenuItem(
                                  value: b,
                                  child: Text(
                                    b.displayName,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 14),
                                  ),
                                ),
                              )
                              .toList(),
                          onChanged: (b) => setState(() => _selectedBook = b),
                        ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          _buildQuestionSelector(km),
          const SizedBox(height: 24),

          // Generate button
          SizedBox(
            height: 52,
            child: ElevatedButton.icon(
              onPressed: _selectedBook != null && _hasQuestionSelection
                  ? _fetchLessons
                  : null,
              icon: const Icon(Icons.auto_awesome, size: 20),
              label: Text(
                km ? 'ជ្រើសរើសមេរៀន' : 'Select Lessons',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.normal,
                  letterSpacing: 0.3,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: _brown,
                foregroundColor: Colors.white,
                disabledBackgroundColor: Colors.grey.shade300,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(13),
                ),
                elevation: 2,
              ),
            ),
          ),

          if (_error != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.red.shade50,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.red.shade200),
              ),
              child: Row(
                children: [
                  const Icon(Icons.error_outline, color: Colors.red, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _error!,
                      style: TextStyle(
                        color: Colors.red.shade700,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],

          // ── Saved exams ──────────────────────────────────────────────────────
          if (_savedExams.isNotEmpty) ...[
            const SizedBox(height: 24),
            _Card(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _CardHeader(
                    icon: Icons.history_edu_rounded,
                    title: km ? 'ប្រឡងដែលបានរក្សា' : 'Saved Exams',
                  ),
                  ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    itemCount: _savedExams.length,
                    separatorBuilder: (context, index) => const Divider(
                      height: 1,
                      indent: 16,
                      endIndent: 16,
                      color: _line,
                    ),
                    itemBuilder: (ctx, i) {
                      final exam = _savedExams[i];
                      final d = exam.createdAt;
                      final dateStr =
                          '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
                      final counts = [
                        if (exam.mcq.isNotEmpty) '${exam.mcq.length} MCQ',
                        if (exam.fillBlank.isNotEmpty)
                          '${exam.fillBlank.length} Fill',
                        if (exam.matching.isNotEmpty)
                          '${exam.matching.length} Match',
                        if (exam.shortAnswer.isNotEmpty)
                          '${exam.shortAnswer.length} SA',
                      ].join(' · ');
                      return ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 4,
                        ),
                        leading: Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: _brown.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(9),
                          ),
                          child: const Icon(
                            Icons.quiz_outlined,
                            color: _brown,
                            size: 20,
                          ),
                        ),
                        title: Text(
                          exam.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.normal,
                            color: _textDark,
                          ),
                        ),
                        subtitle: Text(
                          '$counts  ·  $dateStr',
                          style: const TextStyle(fontSize: 11, color: _textMid),
                        ),
                        trailing: const Icon(
                          Icons.arrow_forward_ios_rounded,
                          size: 13,
                          color: _textMid,
                        ),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => _ExamViewScreen(
                              exam: exam,
                              isKhmer: widget.isKhmer,
                              sectionOrder: List.from(_sectionOrder),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildQuestionSelector(bool km) {
    final rows = _sectionOrder.map((section) {
      return _QuestionSectionPreview(
        title: _sectionTitle(section, km),
        count: _countFor(section),
        km: km,
        onChanged: (value) => _setSectionCount(section, value),
      );
    }).toList();

    return _GlassPanel(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            km ? 'សំណួរ' : 'Questions',
            style: const TextStyle(
              color: _textDark,
              fontSize: 16,
              fontWeight: FontWeight.normal,
              letterSpacing: -0.1,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            km
                ? 'ជ្រើសចំនួនសំណួរដែលចង់បង្កើត'
                : 'Choose how many questions to generate',
            style: const TextStyle(color: _textMid, fontSize: 13),
          ),
          const SizedBox(height: 12),
          for (int i = 0; i < rows.length; i++) ...[
            rows[i],
            if (i < rows.length - 1)
              const Divider(height: 18, color: _line, thickness: 0.7),
          ],
        ],
      ),
    );
  }

  int _countFor(_QSection section) => switch (section) {
    _QSection.mcq => _mcqCount,
    _QSection.fill => _fillCount,
    _QSection.match => _matchCount,
    _QSection.sa => _saCount,
  };

  void _setSectionCount(_QSection section, int value) {
    final next = min(20, max(0, value));
    setState(() {
      switch (section) {
        case _QSection.mcq:
          _mcqCount = next;
        case _QSection.fill:
          _fillCount = next;
        case _QSection.match:
          _matchCount = next;
        case _QSection.sa:
          _saCount = next;
      }
    });
  }

  String _sectionTitle(_QSection section, bool km) => switch (section) {
    _QSection.mcq => km ? 'ជ្រើសរើស' : 'Multiple Choice',
    _QSection.fill => km ? 'បំពេញចន្លោះ' : 'Fill in Blank',
    _QSection.match => km ? 'ផ្គូផ្គង' : 'Matching',
    _QSection.sa => km ? 'ឆ្លើយសំណួរ' : 'Answer Question',
  };

  // ── Lesson selector ────────────────────────────────────────────────────────

  Widget _buildLessonSelector(bool km) {
    final allSelected =
        _selectedLessonIndices.length == _availableLessons.length;
    return Column(
      children: [
        // Header bar
        _FrostedBar(
          padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
          border: const Border(
            bottom: BorderSide(color: _hairline, width: 0.5),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      km ? 'ជ្រើសរើសមេរៀន' : 'Select Lessons',
                      style: const TextStyle(
                        fontWeight: FontWeight.normal,
                        fontSize: 16,
                        color: _textDark,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      km
                          ? 'AI បានរកឃើញ ${_availableLessons.length} មេរៀន — ជ្រើសតែដែលចង់ប្រឡង'
                          : 'AI found ${_availableLessons.length} lessons — pick what to include',
                      style: const TextStyle(fontSize: 12, color: _textMid),
                    ),
                  ],
                ),
              ),
              TextButton(
                onPressed: () => setState(() {
                  if (allSelected) {
                    _selectedLessonIndices.clear();
                  } else {
                    _selectedLessonIndices.addAll(
                      List.generate(_availableLessons.length, (i) => i),
                    );
                  }
                }),
                child: Text(
                  allSelected
                      ? (km ? 'លុបចោលទាំងអស់' : 'Deselect all')
                      : (km ? 'ជ្រើសទាំងអស់' : 'Select all'),
                  style: const TextStyle(color: _brown, fontSize: 13),
                ),
              ),
            ],
          ),
        ),

        // Lesson list
        Expanded(
          child: _availableLessons.isEmpty
              ? Center(
                  child: Text(
                    km ? 'មិនមានមេរៀន' : 'No lessons found',
                    style: const TextStyle(color: _textMid),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                  itemCount: _availableLessons.length,
                  itemBuilder: (ctx, i) {
                    final selected = _selectedLessonIndices.contains(i);
                    return GestureDetector(
                      onTap: () => setState(() {
                        if (selected) {
                          _selectedLessonIndices.remove(i);
                        } else {
                          _selectedLessonIndices.add(i);
                        }
                      }),
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        decoration: BoxDecoration(
                          color: selected
                              ? Colors.white.withValues(alpha: 0.92)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: selected ? _hairline : Colors.transparent,
                            width: 0.5,
                          ),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 12,
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 24,
                                height: 24,
                                decoration: BoxDecoration(
                                  color: selected ? _brown : Colors.transparent,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: selected
                                        ? _brown
                                        : const Color(0xFFA1A1AA),
                                    width: 1.5,
                                  ),
                                ),
                                child: selected
                                    ? const Icon(
                                        Icons.check,
                                        color: Colors.white,
                                        size: 15,
                                      )
                                    : null,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  _availableLessons[i],
                                  style: TextStyle(
                                    fontSize: 14,
                                    color: selected ? _textDark : _textMid,
                                    fontWeight: selected
                                        ? FontWeight.normal
                                        : FontWeight.normal,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ),

        // Bottom bar
        _FrostedBar(
          border: const Border(top: BorderSide(color: _hairline, width: 0.5)),
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
          child: Row(
            children: [
              _BarBtn(
                icon: Icons.arrow_back_rounded,
                label: km ? 'ថយក្រោយ' : 'Back',
                outlined: true,
                onPressed: () => setState(() => _state = _ExamState.idle),
              ),
              const SizedBox(width: 10),
              _BarBtn(
                icon: Icons.auto_awesome,
                label:
                    '${km ? 'បង្កើតប្រឡង' : 'Generate'} (${_selectedLessonIndices.length})',
                color: _brown,
                onPressed: _selectedLessonIndices.isEmpty ? null : _generate,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// ── Exam view screen (pushed via Navigator) ────────────────────────────────────

class _ExamViewScreen extends StatefulWidget {
  final ExamModel exam;
  final bool isKhmer;
  final List<_QSection> sectionOrder;
  const _ExamViewScreen({
    required this.exam,
    required this.isKhmer,
    required this.sectionOrder,
  });

  @override
  State<_ExamViewScreen> createState() => _ExamViewScreenState();
}

class _ExamViewScreenState extends State<_ExamViewScreen> {
  final Map<int, String> _mcqAnswers = {};
  final Map<int, List<TextEditingController>> _fillControllers = {};
  final Map<int, String?> _matchAnswers = {};
  final Map<int, TextEditingController> _saControllers = {};
  bool _submitted = false;
  late final List<String> _shuffled;

  @override
  void initState() {
    super.initState();
    final exam = widget.exam;
    for (int i = 0; i < exam.fillBlank.length; i++) {
      _fillControllers[i] = List.generate(
        exam.fillBlank[i].answers.length,
        (_) => TextEditingController(),
      );
    }
    for (int i = 0; i < exam.matching.length; i++) {
      _matchAnswers[i] = null;
    }
    for (int i = 0; i < exam.shortAnswer.length; i++) {
      _saControllers[i] = TextEditingController();
    }
    _shuffled = [...exam.matching.map((e) => e.right)]..shuffle(Random(42));
  }

  @override
  void dispose() {
    for (final ctrls in _fillControllers.values) {
      for (final c in ctrls) {
        c.dispose();
      }
    }
    for (final c in _saControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  int _calcScore() {
    final exam = widget.exam;
    int score = 0;
    for (int i = 0; i < exam.mcq.length; i++) {
      if (_mcqAnswers[i] == exam.mcq[i].answer) {
        score++;
      }
    }
    for (int i = 0; i < exam.fillBlank.length; i++) {
      final ctrls = _fillControllers[i] ?? [];
      final answers = exam.fillBlank[i].answers;
      bool ok = answers.isNotEmpty && ctrls.length >= answers.length;
      for (int j = 0; j < answers.length && ok; j++) {
        if (ctrls[j].text.trim().toLowerCase() != answers[j].toLowerCase()) {
          ok = false;
        }
      }
      if (ok) {
        score++;
      }
    }
    for (int i = 0; i < exam.matching.length; i++) {
      if (_matchAnswers[i] == exam.matching[i].right) score++;
    }
    return score;
  }

  int get _totalGradable =>
      widget.exam.mcq.length +
      widget.exam.fillBlank.length +
      widget.exam.matching.length;

  void _showExportSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) =>
          _ExportBottomSheet(exam: widget.exam, isKhmer: widget.isKhmer),
    );
  }

  @override
  Widget build(BuildContext context) {
    final km = widget.isKhmer;
    final exam = widget.exam;
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        elevation: 0,
        backgroundColor: Colors.white.withValues(alpha: 0.72),
        surfaceTintColor: Colors.transparent,
        flexibleSpace: ClipRect(
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
            child: Container(
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.62),
                border: const Border(
                  bottom: BorderSide(color: _hairline, width: 0.5),
                ),
              ),
            ),
          ),
        ),
        foregroundColor: _textDark,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          km ? 'ប្រឡង' : 'Exam',
          style: const TextStyle(fontWeight: FontWeight.normal, fontSize: 18),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.save_alt_rounded),
            tooltip: km ? 'រក្សាទុក' : 'Save',
            onPressed: _showExportSheet,
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _ExamPaperHeader(exam: exam, km: km),
                  const SizedBox(height: 18),

                  for (final section in widget.sectionOrder) ...[
                    if (section == _QSection.mcq && exam.mcq.isNotEmpty) ...[
                      _ExamSectionHeader(
                        points: exam.mcq.length * 2,
                        instruction: km
                            ? 'ចូរគូសសញ្ញា ✓ ចំពោះចម្លើយត្រឹមត្រូវ'
                            : 'Mark ✓ for the correct answer',
                        label: km ? 'ចម្លើយច្រើន (MCQ)' : 'Multiple Choice',
                        icon: Icons.check_box_outlined,
                      ),
                      ...exam.mcq.asMap().entries.map(
                        (e) => _McqTile(
                          index: e.key,
                          q: e.value,
                          selected: _mcqAnswers[e.key],
                          submitted: _submitted,
                          onChanged: _submitted
                              ? null
                              : (v) => setState(() => _mcqAnswers[e.key] = v),
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
                    if (section == _QSection.fill &&
                        exam.fillBlank.isNotEmpty) ...[
                      _ExamSectionHeader(
                        points: exam.fillBlank.length * 2,
                        instruction: km
                            ? 'ចូរបំពេញចន្លោះខាងក្រោម'
                            : 'Fill in the blanks below',
                        label: km ? 'បំពេញចន្លោះ' : 'Fill in the Blank',
                        icon: Icons.edit_note,
                      ),
                      ...exam.fillBlank.asMap().entries.map(
                        (e) => _FillBlankTile(
                          index: e.key,
                          q: e.value,
                          controllers: _fillControllers[e.key] ?? [],
                          submitted: _submitted,
                          km: km,
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
                    if (section == _QSection.match &&
                        exam.matching.isNotEmpty) ...[
                      _ExamSectionHeader(
                        points: exam.matching.length * 2,
                        instruction: km
                            ? 'ចូរផ្គូផ្គងជួរឆ្វេងជាមួយជួរស្ដាំ'
                            : 'Match the left column with the right',
                        label: km ? 'ផ្គូផ្គង' : 'Matching',
                        icon: Icons.compare_arrows,
                      ),
                      ...exam.matching.asMap().entries.map(
                        (e) => _MatchTile(
                          index: e.key,
                          pair: e.value,
                          options: _shuffled,
                          selected: _matchAnswers[e.key],
                          submitted: _submitted,
                          onChanged: _submitted
                              ? null
                              : (v) => setState(() => _matchAnswers[e.key] = v),
                          km: km,
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
                    if (section == _QSection.sa &&
                        exam.shortAnswer.isNotEmpty) ...[
                      _ExamSectionHeader(
                        points: exam.shortAnswer.length * 5,
                        instruction: km
                            ? 'សូមឆ្លើយសំណួរខាងក្រោម'
                            : 'Answer the following questions',
                        label: km ? 'ឆ្លើយសំណួរ' : 'Answer Question',
                        icon: Icons.short_text,
                      ),
                      ...exam.shortAnswer.asMap().entries.map(
                        (e) => _ShortAnswerTile(
                          index: e.key,
                          q: e.value,
                          controller:
                              _saControllers[e.key] ?? TextEditingController(),
                          submitted: _submitted,
                          km: km,
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
                  ],

                  if (_submitted) _buildScore(km),
                  const SizedBox(height: 90),
                ],
              ),
            ),
          ),
          _buildBottomBar(km),
        ],
      ),
    );
  }

  Widget _buildBottomBar(bool km) => _FrostedBar(
    border: const Border(top: BorderSide(color: _hairline, width: 0.5)),
    padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
    child: Row(
      children: [
        if (!_submitted) ...[
          _BarBtn(
            icon: Icons.check_rounded,
            label: km ? 'បញ្ជូន' : 'Submit',
            color: Colors.green.shade700,
            onPressed: () => setState(() => _submitted = true),
          ),
          const SizedBox(width: 8),
        ],
        _BarBtn(
          icon: Icons.save_alt_rounded,
          label: km ? 'រក្សាទុក' : 'Save',
          color: _brown,
          onPressed: _showExportSheet,
        ),
      ],
    ),
  );

  Widget _buildScore(bool km) {
    final score = _calcScore();
    final total = _totalGradable;
    final pct = total > 0 ? (score / total * 100).round() : 0;
    final color = pct >= 80
        ? Colors.green.shade700
        : pct >= 50
        ? Colors.orange.shade700
        : Colors.red.shade700;
    final bgColor = pct >= 80
        ? Colors.green.shade50
        : pct >= 50
        ? Colors.orange.shade50
        : Colors.red.shade50;
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.4)),
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: 0.1),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            pct >= 80 ? Icons.emoji_events : Icons.school,
            color: color,
            size: 36,
          ),
          const SizedBox(width: 14),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '$score / $total ($pct%)',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.normal,
                  color: color,
                ),
              ),
              Text(
                km
                    ? 'ពិន្ទុ (MCQ + បំពេញ + ផ្គូផ្គង)'
                    : 'Score (MCQ + Fill + Matching)',
                style: TextStyle(
                  color: color.withValues(alpha: 0.75),
                  fontSize: 13,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ── Helpers ────────────────────────────────────────────────────────────────────

InputDecoration _dropdownDeco() => InputDecoration(
  filled: true,
  fillColor: const Color(0xFFF8F8FA),
  border: OutlineInputBorder(
    borderRadius: BorderRadius.circular(10),
    borderSide: const BorderSide(color: _line),
  ),
  enabledBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(10),
    borderSide: const BorderSide(color: _line),
  ),
  focusedBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(10),
    borderSide: const BorderSide(color: _brown, width: 1.5),
  ),
  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
);

// ── Small shared widgets ───────────────────────────────────────────────────────

class _Card extends StatelessWidget {
  final Widget child;
  const _Card({required this.child});

  @override
  Widget build(BuildContext context) => _GlassPanel(child: child);
}

class _GlassPanel extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? margin;
  final EdgeInsetsGeometry? padding;
  final double radius;
  const _GlassPanel({
    required this.child,
    this.margin,
    this.padding,
    this.radius = 18,
  });

  @override
  Widget build(BuildContext context) => Container(
    margin: margin,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(radius),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.025),
          blurRadius: 16,
          offset: const Offset(0, 6),
        ),
      ],
    ),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            color: _surface,
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(color: _hairline, width: 0.5),
          ),
          child: child,
        ),
      ),
    ),
  );
}

class _FrostedBar extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Border? border;
  const _FrostedBar({required this.child, required this.padding, this.border});

  @override
  Widget build(BuildContext context) => ClipRect(
    child: BackdropFilter(
      filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
      child: Container(
        padding: padding,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.74),
          border: border,
        ),
        child: child,
      ),
    ),
  );
}

class _CardHeader extends StatelessWidget {
  final IconData icon;
  final String title;
  const _CardHeader({required this.icon, required this.title});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(18, 18, 18, 8),
    child: Row(
      children: [
        Icon(icon, color: _textMid, size: 17),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            title,
            style: const TextStyle(
              fontWeight: FontWeight.normal,
              fontSize: 16,
              color: _textDark,
              letterSpacing: -0.1,
            ),
          ),
        ),
      ],
    ),
  );
}

String _khmerNum(int value) {
  const digits = ['០', '១', '២', '៣', '៤', '៥', '៦', '៧', '៨', '៩'];
  return value
      .toString()
      .split('')
      .map((digit) => digits[int.parse(digit)])
      .join();
}

class _QuestionSectionPreview extends StatelessWidget {
  final String title;
  final int count;
  final bool km;
  final ValueChanged<int> onChanged;

  const _QuestionSectionPreview({
    required this.title,
    required this.count,
    required this.km,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final active = count > 0;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: active ? _textDark : _textMid,
                fontSize: 14,
                fontWeight: FontWeight.normal,
                letterSpacing: -0.05,
              ),
            ),
          ),
          const SizedBox(width: 14),
          _CountPicker(value: count, km: km, onChanged: onChanged),
        ],
      ),
    );
  }
}

class _CountPicker extends StatelessWidget {
  final int value;
  final bool km;
  final ValueChanged<int> onChanged;
  const _CountPicker({
    required this.value,
    required this.km,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) => PopupMenuButton<int>(
    tooltip: '',
    elevation: 0,
    color: Colors.white.withValues(alpha: 0.94),
    surfaceTintColor: Colors.transparent,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(18),
      side: const BorderSide(color: _hairline, width: 0.5),
    ),
    constraints: const BoxConstraints(minWidth: 96, maxHeight: 320),
    onSelected: onChanged,
    itemBuilder: (_) => List.generate(21, (i) {
      final selected = value == i;
      return PopupMenuItem<int>(
        value: i,
        height: 36,
        child: Row(
          children: [
            Expanded(
              child: Text(
                km ? _khmerNum(i) : '$i',
                style: TextStyle(
                  color: selected ? _textDark : _textMid,
                  fontSize: 14,
                  fontWeight: FontWeight.normal,
                  letterSpacing: -0.1,
                ),
              ),
            ),
            if (selected)
              const Icon(Icons.check_rounded, color: _brown, size: 17),
          ],
        ),
      );
    }),
    child: Container(
      height: 34,
      padding: const EdgeInsets.symmetric(horizontal: 11),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.68),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _hairline, width: 0.5),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 26,
            child: Text(
              km ? _khmerNum(value) : '$value',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: _textDark,
                fontSize: 15,
                fontWeight: FontWeight.normal,
                letterSpacing: -0.1,
              ),
            ),
          ),
          const SizedBox(width: 2),
          const Icon(
            Icons.keyboard_arrow_down_rounded,
            color: Color(0xFF8E8E93),
            size: 18,
          ),
        ],
      ),
    ),
  );
}

// ── Exam paper components ──────────────────────────────────────────────────────

class _ExamPaperHeader extends StatelessWidget {
  final ExamModel exam;
  final bool km;
  const _ExamPaperHeader({required this.exam, required this.km});

  @override
  Widget build(BuildContext context) => _GlassPanel(
    padding: const EdgeInsets.all(20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          km ? 'ប្រឡងឆមាស' : 'Semester Exam',
          style: const TextStyle(
            color: _textMid,
            fontSize: 12,
            fontWeight: FontWeight.normal,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          exam.title,
          style: const TextStyle(
            color: _textDark,
            fontSize: 20,
            fontWeight: FontWeight.normal,
            letterSpacing: -0.2,
          ),
        ),
        const SizedBox(height: 16),
        Container(height: 0.7, color: _line),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: _MetaItem(
                icon: Icons.book_outlined,
                label: km ? 'មុខវិជ្ជា' : 'Subject',
                value: exam.bookName,
              ),
            ),
            Container(height: 30, width: 0.7, color: _line),
            Expanded(
              child: _MetaItem(
                icon: Icons.timer_outlined,
                label: km ? 'រយៈពេល' : 'Duration',
                value: km ? '៦០ នាទី' : '60 min',
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Text(
          km
              ? 'ឆ្លើយសំណួរទាំងអស់ – ហាមប្រើជំនួយ'
              : 'Answer all questions - no assistance allowed',
          style: const TextStyle(
            color: _textMid,
            fontSize: 12,
            fontStyle: FontStyle.italic,
          ),
        ),
      ],
    ),
  );
}

class _MetaItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  const _MetaItem({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Icon(icon, color: _textMid, size: 17),
      const SizedBox(height: 4),
      Text(label, style: const TextStyle(color: _textMid, fontSize: 10)),
      const SizedBox(height: 2),
      Text(
        value,
        style: const TextStyle(
          color: _textDark,
          fontSize: 12,
          fontWeight: FontWeight.normal,
        ),
        textAlign: TextAlign.center,
        overflow: TextOverflow.ellipsis,
      ),
    ],
  );
}

class _ExamSectionHeader extends StatelessWidget {
  final int points;
  final String instruction;
  final String label;
  final IconData icon;
  const _ExamSectionHeader({
    required this.points,
    required this.instruction,
    required this.label,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 10, bottom: 10),
    child: Row(
      children: [
        Icon(icon, color: _textMid, size: 18),
        const SizedBox(width: 9),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontWeight: FontWeight.normal,
                  fontSize: 15,
                  color: _textDark,
                  letterSpacing: -0.1,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                instruction,
                style: const TextStyle(fontSize: 12, color: _textMid),
              ),
            ],
          ),
        ),
        Text(
          '$points pt',
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.normal,
            color: _textMid,
          ),
        ),
      ],
    ),
  );
}

class _BarBtn extends StatelessWidget {
  final IconData? icon;
  final String label;
  final bool outlined;
  final Color? color;
  final VoidCallback? onPressed;
  const _BarBtn({
    this.icon,
    required this.label,
    this.outlined = false,
    this.color,
    this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final c = color ?? _brown;
    return Expanded(
      child: SizedBox(
        height: 44,
        child: outlined
            ? OutlinedButton.icon(
                onPressed: onPressed,
                icon: Icon(icon, size: 17),
                label: Text(
                  label,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.normal,
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: _brown,
                  side: const BorderSide(color: _brown),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              )
            : ElevatedButton(
                onPressed: onPressed,
                style: ElevatedButton.styleFrom(
                  backgroundColor: onPressed == null ? Colors.grey.shade300 : c,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  elevation: 0,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (icon != null) ...[
                      Icon(icon, size: 17),
                      const SizedBox(width: 5),
                    ],
                    Text(
                      label,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.normal,
                      ),
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}

// ── Question tiles ─────────────────────────────────────────────────────────────

class _QuestionIndex extends StatelessWidget {
  final int index;
  const _QuestionIndex({required this.index});

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 28,
    child: Text(
      '${index + 1}.',
      style: const TextStyle(
        color: _textMid,
        fontSize: 14,
        fontWeight: FontWeight.normal,
      ),
    ),
  );
}

class _McqTile extends StatelessWidget {
  final int index;
  final McqQuestion q;
  final String? selected;
  final bool submitted;
  final ValueChanged<String>? onChanged;
  const _McqTile({
    required this.index,
    required this.q,
    required this.selected,
    required this.submitted,
    this.onChanged,
  });

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 10),
    decoration: BoxDecoration(
      color: _surface,
      borderRadius: BorderRadius.circular(12),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.02),
          blurRadius: 14,
          offset: const Offset(0, 5),
        ),
      ],
    ),
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _QuestionIndex(index: index),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  q.question,
                  style: const TextStyle(
                    fontWeight: FontWeight.normal,
                    fontSize: 14,
                    color: _textDark,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ...q.options.map((opt) {
            final letter = opt.isNotEmpty ? opt[0] : '';
            final isSelected = selected == letter;
            final isCorrect = submitted && letter == q.answer;
            final isWrong = submitted && isSelected && letter != q.answer;
            final borderColor = isCorrect
                ? Colors.green
                : isWrong
                ? Colors.red
                : isSelected
                ? _brown
                : _line;
            final bgColor = isCorrect
                ? Colors.green.shade50
                : isWrong
                ? Colors.red.shade50
                : isSelected
                ? _brown.withValues(alpha: 0.06)
                : const Color(0xFFF8F8FA);
            return GestureDetector(
              onTap: onChanged != null ? () => onChanged!(letter) : null,
              child: Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: bgColor,
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(
                    color: borderColor,
                    width: isSelected || submitted ? 1.5 : 1,
                  ),
                ),
                child: Row(
                  children: [
                    SizedBox(
                      width: 24,
                      height: 24,
                      child: Icon(
                        isSelected
                            ? Icons.check_box_rounded
                            : Icons.check_box_outline_blank_rounded,
                        color: isSelected
                            ? (isWrong
                                  ? Colors.red
                                  : isCorrect
                                  ? Colors.green
                                  : _brown)
                            : const Color(0xFF52525B),
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        opt,
                        style: TextStyle(
                          fontSize: 13,
                          color: isCorrect
                              ? Colors.green.shade800
                              : isWrong
                              ? Colors.red.shade800
                              : _textDark,
                        ),
                      ),
                    ),
                    if (isCorrect)
                      const Icon(
                        Icons.check_circle,
                        color: Colors.green,
                        size: 17,
                      ),
                    if (isWrong)
                      const Icon(Icons.cancel, color: Colors.red, size: 17),
                  ],
                ),
              ),
            );
          }),
        ],
      ),
    ),
  );
}

class _FillBlankTile extends StatelessWidget {
  final int index;
  final FillBlankQuestion q;
  final List<TextEditingController> controllers;
  final bool submitted;
  final bool km;
  const _FillBlankTile({
    required this.index,
    required this.q,
    required this.controllers,
    required this.submitted,
    required this.km,
  });

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 10),
    decoration: BoxDecoration(
      color: _surface,
      borderRadius: BorderRadius.circular(12),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.02),
          blurRadius: 14,
          offset: const Offset(0, 5),
        ),
      ],
    ),
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _QuestionIndex(index: index),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  q.question,
                  style: const TextStyle(
                    fontWeight: FontWeight.normal,
                    fontSize: 14,
                    color: _textDark,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ...List.generate(controllers.length, (i) {
            final correct =
                submitted &&
                i < q.answers.length &&
                controllers[i].text.trim().toLowerCase() ==
                    q.answers[i].toLowerCase();
            final wrong = submitted && i < q.answers.length && !correct;
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: controllers[i],
                    enabled: !submitted,
                    style: const TextStyle(fontSize: 14),
                    decoration: InputDecoration(
                      hintText: km
                          ? 'ចម្លើយ ${i + 1}  ……………………………'
                          : 'Answer ${i + 1}  ……………………………',
                      hintStyle: const TextStyle(
                        color: Color(0xFFA1A1AA),
                        fontSize: 13,
                      ),
                      filled: true,
                      fillColor: submitted
                          ? (correct
                                ? Colors.green.shade50
                                : Colors.red.shade50)
                          : const Color(0xFFF8F8FA),
                      border: UnderlineInputBorder(
                        borderSide: BorderSide(
                          color: _brown.withValues(alpha: 0.3),
                        ),
                      ),
                      enabledBorder: UnderlineInputBorder(
                        borderSide: BorderSide(
                          color: _brown.withValues(alpha: 0.3),
                          width: 1.5,
                        ),
                      ),
                      focusedBorder: const UnderlineInputBorder(
                        borderSide: BorderSide(color: _brown, width: 2),
                      ),
                      disabledBorder: UnderlineInputBorder(
                        borderSide: BorderSide(
                          color: submitted
                              ? (correct ? Colors.green : Colors.red)
                              : Colors.grey.shade300,
                          width: 1.5,
                        ),
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      suffixIcon: submitted
                          ? Icon(
                              correct ? Icons.check_circle : Icons.cancel,
                              color: correct ? Colors.green : Colors.red,
                              size: 20,
                            )
                          : null,
                    ),
                  ),
                  if (submitted && wrong)
                    Padding(
                      padding: const EdgeInsets.only(top: 4, left: 12),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.lightbulb_outline,
                            color: Colors.green,
                            size: 14,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            q.answers[i],
                            style: const TextStyle(
                              color: Colors.green,
                              fontSize: 12,
                              fontWeight: FontWeight.normal,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            );
          }),
        ],
      ),
    ),
  );
}

class _MatchTile extends StatelessWidget {
  final int index;
  final MatchingPair pair;
  final List<String> options;
  final String? selected;
  final bool submitted;
  final ValueChanged<String?>? onChanged;
  final bool km;
  const _MatchTile({
    required this.index,
    required this.pair,
    required this.options,
    required this.selected,
    required this.submitted,
    this.onChanged,
    required this.km,
  });

  @override
  Widget build(BuildContext context) {
    final correct = submitted && selected == pair.right;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: submitted
            ? (correct ? Colors.green.shade50 : Colors.red.shade50)
            : _surface,
        borderRadius: BorderRadius.circular(12),
        border: submitted
            ? Border.all(
                color: correct ? Colors.green.shade300 : Colors.red.shade300,
              )
            : null,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            _QuestionIndex(index: index),
            const SizedBox(width: 4),
            Expanded(
              child: Text(
                pair.left,
                style: const TextStyle(
                  fontWeight: FontWeight.normal,
                  fontSize: 13,
                  color: _textDark,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: DropdownButtonFormField<String>(
                initialValue: selected,
                hint: Text(
                  km ? 'ជ្រើស...' : 'Match...',
                  style: const TextStyle(fontSize: 12, color: _textMid),
                ),
                decoration: InputDecoration(
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 9,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: const BorderSide(color: _line),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: const BorderSide(color: _line),
                  ),
                  filled: true,
                  fillColor: const Color(0xFFF8F8FA),
                ),
                items: options
                    .map(
                      (o) => DropdownMenuItem(
                        value: o,
                        child: Text(
                          o,
                          style: const TextStyle(fontSize: 12),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    )
                    .toList(),
                onChanged: onChanged,
              ),
            ),
            if (submitted) ...[
              const SizedBox(width: 6),
              Icon(
                correct ? Icons.check_circle : Icons.cancel,
                color: correct ? Colors.green : Colors.red,
                size: 20,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ── Export bottom sheet ────────────────────────────────────────────────────────

class _ExportBottomSheet extends StatefulWidget {
  final ExamModel exam;
  final bool isKhmer;
  const _ExportBottomSheet({required this.exam, required this.isKhmer});

  @override
  State<_ExportBottomSheet> createState() => _ExportBottomSheetState();
}

class _ExportBottomSheetState extends State<_ExportBottomSheet> {
  final _exporter = ExamExportService();
  bool _saving = false;
  String? _savedPath;
  String? _error;

  Future<void> _export(bool asDocx) async {
    setState(() {
      _saving = true;
      _savedPath = null;
      _error = null;
    });
    try {
      final path = asDocx
          ? await _exporter.saveAsDocx(widget.exam)
          : await _exporter.saveAsPdf(widget.exam);
      setState(() {
        _saving = false;
        _savedPath = path;
      });
    } catch (e) {
      setState(() {
        _saving = false;
        _error = e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final km = widget.isKhmer;
    return Container(
      decoration: const BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      padding: EdgeInsets.fromLTRB(
        20,
        16,
        20,
        MediaQuery.of(context).viewInsets.bottom + 28,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 40,
            height: 4,
            margin: const EdgeInsets.only(bottom: 16),
            decoration: BoxDecoration(
              color: Colors.grey.shade300,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Text(
            km ? 'រក្សាទុកជា...' : 'Save as...',
            style: const TextStyle(
              fontWeight: FontWeight.normal,
              fontSize: 17,
              color: _textDark,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            km ? 'ជ្រើសប្រភេទឯកសារ' : 'Choose a file format',
            style: const TextStyle(fontSize: 13, color: _textMid),
          ),
          const SizedBox(height: 20),

          if (_saving) ...[
            const CircularProgressIndicator(color: _brown, strokeWidth: 3),
            const SizedBox(height: 14),
            Text(
              km ? 'កំពុងរក្សាទុក...' : 'Saving...',
              style: const TextStyle(color: _textMid, fontSize: 14),
            ),
            const SizedBox(height: 16),
          ] else if (_savedPath != null) ...[
            const Icon(
              Icons.check_circle_rounded,
              color: Colors.green,
              size: 52,
            ),
            const SizedBox(height: 10),
            Text(
              km ? 'រក្សាទុករួច!' : 'Saved!',
              style: const TextStyle(
                fontWeight: FontWeight.normal,
                fontSize: 16,
                color: Colors.green,
              ),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.green.shade50,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.green.shade200),
              ),
              child: Text(
                _savedPath!,
                style: TextStyle(fontSize: 11, color: Colors.green.shade800),
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: 14),
            TextButton.icon(
              onPressed: () => setState(() {
                _savedPath = null;
              }),
              icon: const Icon(Icons.refresh, size: 16),
              label: Text(
                km ? 'រក្សាទុកម្ដងទៀត' : 'Save again',
                style: const TextStyle(fontSize: 13),
              ),
              style: TextButton.styleFrom(foregroundColor: _brown),
            ),
          ] else ...[
            if (_error != null) ...[
              Container(
                padding: const EdgeInsets.all(12),
                margin: const EdgeInsets.only(bottom: 14),
                decoration: BoxDecoration(
                  color: Colors.red.shade50,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.red.shade200),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.error_outline,
                      color: Colors.red.shade700,
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _error!,
                        style: TextStyle(
                          color: Colors.red.shade700,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            Row(
              children: [
                Expanded(
                  child: _FormatBtn(
                    icon: Icons.description_outlined,
                    label: 'DOCX',
                    sublabel: 'Microsoft Word',
                    color: const Color(0xFF2B579A),
                    onTap: () => _export(true),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _FormatBtn(
                    icon: Icons.picture_as_pdf_outlined,
                    label: 'PDF',
                    sublabel: 'Adobe PDF',
                    color: Colors.red.shade700,
                    onTap: () => _export(false),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _FormatBtn extends StatelessWidget {
  final IconData icon;
  final String label;
  final String sublabel;
  final Color color;
  final VoidCallback onTap;
  const _FormatBtn({
    required this.icon,
    required this.label,
    required this.sublabel,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.symmetric(vertical: 20),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 38),
          const SizedBox(height: 8),
          Text(
            label,
            style: TextStyle(
              fontWeight: FontWeight.normal,
              fontSize: 16,
              color: color,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            sublabel,
            style: TextStyle(
              fontSize: 11,
              color: color.withValues(alpha: 0.65),
            ),
          ),
        ],
      ),
    ),
  );
}

// ── Short answer tile ─────────────────────────────────────────────────────────

class _ShortAnswerTile extends StatelessWidget {
  final int index;
  final ShortAnswerQuestion q;
  final TextEditingController controller;
  final bool submitted;
  final bool km;
  const _ShortAnswerTile({
    required this.index,
    required this.q,
    required this.controller,
    required this.submitted,
    required this.km,
  });

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 10),
    decoration: BoxDecoration(
      color: _surface,
      borderRadius: BorderRadius.circular(12),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.02),
          blurRadius: 14,
          offset: const Offset(0, 5),
        ),
      ],
    ),
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _QuestionIndex(index: index),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  q.question,
                  style: const TextStyle(
                    fontWeight: FontWeight.normal,
                    fontSize: 14,
                    color: _textDark,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            controller: controller,
            enabled: !submitted,
            maxLines: 4,
            style: const TextStyle(fontSize: 14, color: _textDark),
            decoration: InputDecoration(
              hintText: km ? 'សរសេរចម្លើយ...' : 'Write your answer here...',
              hintStyle: const TextStyle(
                color: Color(0xFFA1A1AA),
                fontSize: 13,
              ),
              filled: true,
              fillColor: const Color(0xFFF8F8FA),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(9),
                borderSide: const BorderSide(color: _line),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(9),
                borderSide: const BorderSide(color: _line),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(9),
                borderSide: const BorderSide(color: _brown, width: 1.5),
              ),
              disabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(9),
                borderSide: const BorderSide(color: _line),
              ),
              contentPadding: const EdgeInsets.all(12),
            ),
          ),
          if (submitted) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.green.shade50,
                borderRadius: BorderRadius.circular(9),
                border: Border.all(color: Colors.green.shade200),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.lightbulb, color: Colors.green, size: 16),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${km ? "ចម្លើយគំរូ" : "Sample answer"}: ${q.sampleAnswer}',
                      style: TextStyle(
                        color: Colors.green.shade800,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    ),
  );
}
