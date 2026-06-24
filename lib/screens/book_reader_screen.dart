import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:syncfusion_flutter_pdfviewer/pdfviewer.dart';

import '../models/book_model.dart';

const _appleBg = Color(0xFFF5F5F7);
const _appleInk = Color(0xFF18181B);
const _appleMuted = Color(0xFF71717A);
const _appleSoft = Color(0xFFE5E5EA);
const _appleHairline = Color(0x4D3F3F46);
const _appleGlass = Color(0xCCFFFFFF);

class BookReaderScreen extends StatefulWidget {
  final BookModel book;
  const BookReaderScreen({super.key, required this.book});

  @override
  State<BookReaderScreen> createState() => _BookReaderScreenState();
}

class _BookReaderScreenState extends State<BookReaderScreen> {
  static const _apiKey = 'AIzaSyCW47NeIUSMg9Tzp3DI3zFSvqtoCOxblek';

  final PdfViewerController _pdfController = PdfViewerController();
  double _progress = 0;
  int _downloadedKB = 0;
  int _totalKB = 0;
  bool _downloading = false;
  bool _isFromCache = false;
  String? _error;
  Uint8List? _pdfBytes;
  int _currentPage = 1;
  int _totalPages = 0;

  @override
  void initState() {
    super.initState();
    _loadPdf();
  }

  @override
  void dispose() {
    _pdfController.dispose();
    super.dispose();
  }

  Future<File> _getCacheFile() async {
    final dir = await getApplicationDocumentsDirectory();
    final cacheDir = Directory('${dir.path}/books');
    if (!await cacheDir.exists()) await cacheDir.create(recursive: true);
    return File('${cacheDir.path}/${widget.book.id}.pdf');
  }

  bool _isValidPdf(Uint8List bytes) {
    if (bytes.length < 4) return false;
    return bytes[0] == 0x25 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x44 &&
        bytes[3] == 0x46;
  }

  Future<void> _loadPdf() async {
    setState(() {
      _downloading = true;
      _error = null;
      _pdfBytes = null;
      _totalPages = 0;
      _currentPage = 1;
    });

    try {
      final cacheFile = await _getCacheFile();
      if (await cacheFile.exists()) {
        final bytes = await cacheFile.readAsBytes();
        if (_isValidPdf(bytes)) {
          setState(() {
            _pdfBytes = bytes;
            _isFromCache = true;
            _downloading = false;
          });
          return;
        }
        await cacheFile.delete();
      }
      await _downloadPdf(cacheFile);
    } catch (e) {
      setState(() {
        _error = e.toString();
        _downloading = false;
      });
    }
  }

  Future<void> _downloadPdf(File cacheFile) async {
    setState(() {
      _isFromCache = false;
      _downloadedKB = 0;
      _totalKB = 0;
    });

    final url =
        'https://www.googleapis.com/drive/v3/files/${widget.book.id}'
        '?alt=media&key=$_apiKey&acknowledgeAbuse=true';
    final response = await http.Client().send(
      http.Request('GET', Uri.parse(url)),
    );

    if (response.statusCode == 403) {
      throw Exception(
        'Access denied (403). Share the file as "Anyone with the link".',
      );
    }
    if (response.statusCode != 200) {
      final body = await response.stream.bytesToString();
      throw Exception('HTTP ${response.statusCode}: $body');
    }

    final total = response.contentLength ?? 0;
    final chunks = <List<int>>[];
    int received = 0;

    await response.stream.forEach((chunk) {
      chunks.add(chunk);
      received += chunk.length;
      setState(() {
        _downloadedKB = received ~/ 1024;
        _totalKB = total ~/ 1024;
        _progress = total > 0 ? received / total : 0;
      });
    });

    final bytes = Uint8List.fromList(chunks.expand((c) => c).toList());
    if (!_isValidPdf(bytes)) {
      final preview = String.fromCharCodes(bytes.take(300));
      throw Exception('Not a valid PDF.\nResponse: $preview');
    }
    await cacheFile.writeAsBytes(bytes);
    setState(() {
      _pdfBytes = bytes;
      _downloading = false;
    });
  }

  Future<void> _deleteCache() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Delete cached book?'),
        content: const Text('It will be downloaded again next time.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirm == true) {
      final cacheFile = await _getCacheFile();
      if (await cacheFile.exists()) await cacheFile.delete();
      _loadPdf();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _appleBg,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: _appleInk,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        flexibleSpace: const _FrostedAppBarSurface(),
        title: Text(
          widget.book.displayName,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontWeight: FontWeight.normal,
            letterSpacing: -0.1,
          ),
        ),
        actions: [
          if (_totalPages > 0) ...[
            IconButton(
              icon: const Icon(Icons.arrow_back_ios, size: 18),
              onPressed: _currentPage > 1
                  ? () => _pdfController.previousPage()
                  : null,
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: Text(
                '$_currentPage / $_totalPages',
                style: const TextStyle(
                  fontSize: 15,
                  color: _appleMuted,
                  fontWeight: FontWeight.normal,
                ),
              ),
            ),
            IconButton(
              icon: const Icon(Icons.arrow_forward_ios, size: 18),
              onPressed: _currentPage < _totalPages
                  ? () => _pdfController.nextPage()
                  : null,
            ),
          ],
          if (!_downloading && _pdfBytes != null)
            PopupMenuButton<String>(
              icon: const Icon(Icons.more_horiz),
              onSelected: (value) {
                if (value == 'delete') _deleteCache();
              },
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: 'delete',
                  enabled: _isFromCache,
                  child: const Row(
                    children: [
                      Icon(Icons.delete_outline, color: Colors.red),
                      SizedBox(width: 8),
                      Text('Delete cache'),
                    ],
                  ),
                ),
              ],
            ),
        ],
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_downloading) return _buildDownloadProgress();
    if (_error != null) return _buildError();
    if (_pdfBytes != null) {
      return Container(
        color: Colors.white,
        child: SfPdfViewer.memory(
          _pdfBytes!,
          key: ValueKey(widget.book.id),
          controller: _pdfController,
          pageLayoutMode: PdfPageLayoutMode.continuous,
          scrollDirection: PdfScrollDirection.vertical,
          canShowScrollHead: true,
          canShowScrollStatus: false,
          canShowPaginationDialog: false,
          onDocumentLoaded: (details) {
            setState(() => _totalPages = details.document.pages.count);
          },
          onDocumentLoadFailed: (details) {
            setState(() => _error = details.description);
          },
          onPageChanged: (details) {
            setState(() => _currentPage = details.newPageNumber);
          },
        ),
      );
    }
    return const SizedBox.shrink();
  }

  String _formatSize(int kb) {
    if (kb >= 1024) return '${(kb / 1024).toStringAsFixed(1)} MB';
    return '$kb KB';
  }

  Widget _buildDownloadProgress() {
    final hasTotal = _totalKB > 0;
    final isConnecting = _downloadedKB == 0;
    final percent = (_progress * 100).toInt();
    final statusText = isConnecting
        ? 'Connecting...'
        : hasTotal
        ? 'Downloading $percent%'
        : 'Downloading...';

    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: _GlassPanel(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.menu_book_rounded, size: 56, color: _appleInk),
              const SizedBox(height: 18),
              Text(
                widget.book.displayName,
                style: const TextStyle(
                  color: _appleInk,
                  fontSize: 16,
                  fontWeight: FontWeight.normal,
                  letterSpacing: -0.1,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 26),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: hasTotal ? _progress : null,
                  minHeight: 4,
                  backgroundColor: _appleSoft,
                  valueColor: const AlwaysStoppedAnimation<Color>(_appleInk),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Text(
                        _downloadedKB > 0 ? _formatSize(_downloadedKB) : '',
                        style: const TextStyle(
                          color: _appleInk,
                          fontSize: 13,
                          fontWeight: FontWeight.normal,
                        ),
                      ),
                      if (hasTotal) ...[
                        const Text(
                          ' / ',
                          style: TextStyle(color: _appleMuted, fontSize: 13),
                        ),
                        Text(
                          _formatSize(_totalKB),
                          style: const TextStyle(
                            color: _appleMuted,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ],
                  ),
                  Text(
                    statusText,
                    style: const TextStyle(
                      color: _appleMuted,
                      fontSize: 13,
                      fontWeight: FontWeight.normal,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: _GlassPanel(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, color: Colors.red, size: 44),
              const SizedBox(height: 16),
              Text(
                _error!,
                style: const TextStyle(color: _appleMuted),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              ElevatedButton(onPressed: _loadPdf, child: const Text('Retry')),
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

class _GlassPanel extends StatelessWidget {
  final Widget child;

  const _GlassPanel({required this.child});

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 420),
      child: Container(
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
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                color: _appleGlass,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: _appleHairline, width: 0.5),
              ),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}
