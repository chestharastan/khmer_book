import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/book_model.dart';
import '../services/google_drive_service.dart';
import 'ai_exam_screen.dart';
import 'book_reader_screen.dart';

const _appleBg = Color(0xFFF5F5F7);
const _appleInk = Color(0xFF18181B);
const _appleMuted = Color(0xFF71717A);
const _appleSoft = Color(0xFFE5E5EA);
const _appleHairline = Color(0x4D3F3F46);
const _appleGlass = Color(0xCCFFFFFF);

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _selectedIndex = 0;
  bool _isKhmer = false;

  static const _langKey = 'is_khmer';

  @override
  void initState() {
    super.initState();
    _loadLanguage();
  }

  Future<void> _loadLanguage() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() => _isKhmer = prefs.getBool(_langKey) ?? false);
  }

  Future<void> _toggleLanguage() async {
    final prefs = await SharedPreferences.getInstance();
    final next = !_isKhmer;
    await prefs.setBool(_langKey, next);
    setState(() => _isKhmer = next);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _appleBg,
      body: IndexedStack(
        index: _selectedIndex,
        children: [
          _LibraryTab(isKhmer: _isKhmer, onToggleLanguage: _toggleLanguage),
          _ExamTab(isKhmer: _isKhmer, onToggleLanguage: _toggleLanguage),
          AiExamScreen(isKhmer: _isKhmer, onToggleLanguage: _toggleLanguage),
        ],
      ),
      bottomNavigationBar: ClipRect(
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: NavigationBar(
            backgroundColor: Colors.white.withValues(alpha: 0.78),
            indicatorColor: _appleInk,
            shadowColor: Colors.transparent,
            surfaceTintColor: Colors.transparent,
            selectedIndex: _selectedIndex,
            onDestinationSelected: (i) => setState(() => _selectedIndex = i),
            destinations: [
              NavigationDestination(
                icon: const Icon(Icons.menu_book_outlined, color: _appleMuted),
                selectedIcon: const Icon(Icons.menu_book, color: Colors.white),
                label: _isKhmer ? 'បណ្ណាល័យ' : 'Library',
              ),
              NavigationDestination(
                icon: const Icon(Icons.quiz_outlined, color: _appleMuted),
                selectedIcon: const Icon(Icons.quiz, color: Colors.white),
                label: _isKhmer ? 'ប្រឡង' : 'Exam',
              ),
              NavigationDestination(
                icon: const Icon(Icons.smart_toy_outlined, color: _appleMuted),
                selectedIcon: const Icon(Icons.smart_toy, color: Colors.white),
                label: _isKhmer ? 'AI ជំនួយការ' : 'AI Assistant',
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FrostedAppBarSurface extends StatelessWidget {
  const _FrostedAppBarSurface();

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.72),
            border: const Border(
              bottom: BorderSide(color: _appleHairline, width: 0.5),
            ),
          ),
        ),
      ),
    );
  }
}

// ── Shared PDF grid tab ──────────────────────────────────────────────────────

class _PdfGridTab extends StatefulWidget {
  final bool isKhmer;
  final VoidCallback onToggleLanguage;
  final String folderId;
  final String titleEn;
  final String titleKm;

  const _PdfGridTab({
    required this.isKhmer,
    required this.onToggleLanguage,
    required this.folderId,
    required this.titleEn,
    required this.titleKm,
  });

  @override
  State<_PdfGridTab> createState() => _PdfGridTabState();
}

class _PdfGridTabState extends State<_PdfGridTab> {
  final _drive = GoogleDriveService();
  List<BookModel> _books = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadBooks();
  }

  Future<void> _loadBooks() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final books = await _drive.listBooks(folderId: widget.folderId);
      setState(() {
        _books = books;
        _loading = false;
      });
    } catch (e) {
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  void _openBook(BookModel book) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => BookReaderScreen(book: book)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final km = widget.isKhmer;
    return Scaffold(
      backgroundColor: _appleBg,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: _appleInk,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        flexibleSpace: const _FrostedAppBarSurface(),
        title: Text(
          km ? widget.titleKm : widget.titleEn,
          style: const TextStyle(
            fontWeight: FontWeight.normal,
            letterSpacing: -0.1,
          ),
        ),
        actions: [
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_horiz, color: _appleInk),
            onSelected: (value) {
              if (value == 'refresh') _loadBooks();
              if (value == 'language') widget.onToggleLanguage();
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'refresh',
                child: Row(
                  children: [
                    const Icon(Icons.refresh, color: _appleInk),
                    const SizedBox(width: 8),
                    Text(km ? 'ផ្ទុកឡើងវិញ' : 'Refresh'),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'language',
                child: Row(
                  children: [
                    const Icon(Icons.language, color: _appleInk),
                    const SizedBox(width: 8),
                    Text(km ? 'Switch to English' : 'ភាសាខ្មែរ'),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      body: _buildBody(km),
    );
  }

  Widget _buildBody(bool km) {
    if (_loading) {
      return const Center(
        child: CircularProgressIndicator(color: _appleInk, strokeWidth: 3),
      );
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.error_outline, size: 48, color: Colors.red),
              const SizedBox(height: 16),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.red),
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: _loadBooks,
                child: Text(km ? 'ព្យាយាមម្តងទៀត' : 'Retry'),
              ),
            ],
          ),
        ),
      );
    }
    if (_books.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.folder_open, size: 64, color: _appleMuted),
            const SizedBox(height: 16),
            Text(
              km ? 'រកមិនឃើញសៀវភៅ PDF' : 'No PDF files found',
              style: const TextStyle(color: _appleMuted),
            ),
          ],
        ),
      );
    }
    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        childAspectRatio: 0.68,
        crossAxisSpacing: 20,
        mainAxisSpacing: 22,
      ),
      itemCount: _books.length,
      itemBuilder: (_, i) =>
          _BookCard(book: _books[i], onTap: () => _openBook(_books[i])),
    );
  }
}

// ── Library tab ──────────────────────────────────────────────────────────────

class _LibraryTab extends StatelessWidget {
  final bool isKhmer;
  final VoidCallback onToggleLanguage;
  const _LibraryTab({required this.isKhmer, required this.onToggleLanguage});

  @override
  Widget build(BuildContext context) {
    return _PdfGridTab(
      isKhmer: isKhmer,
      onToggleLanguage: onToggleLanguage,
      folderId: GoogleDriveService.libraryFolderId,
      titleEn: 'Khmer Book Library',
      titleKm: 'បណ្ណាល័យសៀវភៅខ្មែរ',
    );
  }
}

// ── Exam tab ─────────────────────────────────────────────────────────────────

class _ExamTab extends StatelessWidget {
  final bool isKhmer;
  final VoidCallback onToggleLanguage;
  const _ExamTab({required this.isKhmer, required this.onToggleLanguage});

  @override
  Widget build(BuildContext context) {
    return _PdfGridTab(
      isKhmer: isKhmer,
      onToggleLanguage: onToggleLanguage,
      folderId: GoogleDriveService.examFolderId,
      titleEn: 'Exam Papers',
      titleKm: 'សៀវភៅប្រឡង',
    );
  }
}

// ── Book card ─────────────────────────────────────────────────────────────────

class _BookCard extends StatelessWidget {
  final BookModel book;
  final VoidCallback onTap;

  const _BookCard({required this.book, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: _GlassCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: book.thumbnailLink != null
                  ? Image.network(
                      book.thumbnailLink!,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => _placeholder(),
                    )
                  : _placeholder(),
            ),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.86),
                border: const Border(
                  top: BorderSide(color: _appleHairline, width: 0.5),
                ),
              ),
              child: Text(
                book.displayName,
                style: const TextStyle(
                  fontWeight: FontWeight.normal,
                  fontSize: 13,
                  color: _appleInk,
                  letterSpacing: -0.05,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _placeholder() {
    return Container(
      color: _appleSoft,
      child: const Icon(Icons.menu_book_rounded, size: 64, color: _appleMuted),
    );
  }
}

class _GlassCard extends StatelessWidget {
  final Widget child;

  const _GlassCard({required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.025),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: Container(
            decoration: BoxDecoration(
              color: _appleGlass,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: _appleHairline, width: 0.5),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}
