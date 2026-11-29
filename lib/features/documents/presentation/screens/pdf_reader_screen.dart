import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../../../app/theme/app_theme.dart';
import '../../domain/entities/document_item.dart';
import '../widgets/share_sheet_bottom_sheet.dart';

class PdfReaderScreen extends StatefulWidget {
  const PdfReaderScreen({
    super.key,
    required this.document,
    @visibleForTesting this.viewerBuilder,
  });

  final DocumentItem document;
  final WidgetBuilder? viewerBuilder;

  @override
  State<PdfReaderScreen> createState() => _PdfReaderScreenState();
}

class _PdfReaderScreenState extends State<PdfReaderScreen> {
  late final PdfViewerController _controller;
  PdfTextSearcher? _textSearcher;
  final TextEditingController _searchInputController = TextEditingController();

  bool _chromeVisible = true;
  bool _searchVisible = false;
  int _currentPage = 1;
  int _totalPages = 0;
  Timer? _autoHideTimer;

  @override
  void initState() {
    super.initState();
    _controller = PdfViewerController();
    _scheduleAutoHide();
  }

  @override
  void dispose() {
    _autoHideTimer?.cancel();
    _textSearcher?.removeListener(_onSearchChanged);
    _textSearcher?.dispose();
    _searchInputController.dispose();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  void _onSearchChanged() {
    if (mounted) setState(() {});
  }

  void _applySystemUi() {
    if (_chromeVisible || _searchVisible) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    } else {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    }
  }

  void _scheduleAutoHide() {
    _autoHideTimer?.cancel();
    if (_searchVisible) return;
    _autoHideTimer = Timer(const Duration(seconds: 3), () {
      if (!mounted || _searchVisible) return;
      setState(() => _chromeVisible = false);
      _applySystemUi();
    });
  }

  void _toggleChrome() {
    if (_searchVisible) return;
    setState(() => _chromeVisible = !_chromeVisible);
    _applySystemUi();
    if (_chromeVisible) {
      _scheduleAutoHide();
    } else {
      _autoHideTimer?.cancel();
    }
  }

  void _openSearch() {
    if (_textSearcher == null) return;
    _autoHideTimer?.cancel();
    setState(() {
      _searchVisible = true;
      _chromeVisible = true;
    });
    _applySystemUi();
  }

  void _closeSearch() {
    _textSearcher?.resetTextSearch();
    _searchInputController.clear();
    setState(() => _searchVisible = false);
    _scheduleAutoHide();
  }

  Future<void> _openGoToPageDialog() async {
    if (_totalPages <= 1) return;
    _autoHideTimer?.cancel();
    final pageInput = TextEditingController(text: _currentPage.toString());
    final target = await showDialog<int>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Go to page'),
        content: TextField(
          controller: pageInput,
          keyboardType: TextInputType.number,
          autofocus: true,
          decoration: InputDecoration(
            hintText: '1 – $_totalPages',
            border: const OutlineInputBorder(),
          ),
          onSubmitted: (val) => Navigator.of(context).pop(int.tryParse(val)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(context).pop(int.tryParse(pageInput.text)),
            child: const Text('Go'),
          ),
        ],
      ),
    );
    pageInput.dispose();
    if (target != null && mounted && _controller.isReady) {
      await _controller.goToPage(
        pageNumber: target.clamp(1, _totalPages),
      );
    }
    _scheduleAutoHide();
  }

  Future<void> _openShareSheet() async {
    _autoHideTimer?.cancel();
    await showShareDocumentSheet(context, widget.document);
    if (mounted) _scheduleAutoHide();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fileExists = File(widget.document.path).existsSync();

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF0A0F1A) : const Color(0xFF1E293B),
      body: Stack(
        children: [
          if (!fileExists)
            _MissingPdfView(
              fileName: widget.document.name,
              onBack: () => Navigator.of(context).pop(),
            )
          else if (widget.viewerBuilder != null)
            Positioned.fill(child: widget.viewerBuilder!(context))
          else
            Positioned.fill(
              child: PdfViewer.file(
                widget.document.path,
                controller: _controller,
                params: PdfViewerParams(
                  backgroundColor:
                      isDark ? const Color(0xFF0A0F1A) : const Color(0xFF1E293B),
                  margin: 8,
                  pagePaintCallbacks: [
                    (canvas, pageRect, page) =>
                        _textSearcher?.pageTextMatchPaintCallback(
                      canvas,
                      pageRect,
                      page,
                    ),
                  ],
                  onViewerReady: (document, controller) {
                    if (!mounted) return;
                    if (_textSearcher == null && controller.isReady) {
                      _textSearcher = PdfTextSearcher(controller)
                        ..addListener(_onSearchChanged);
                    }
                    setState(() {
                      _totalPages = document.pages.length;
                      _currentPage = controller.pageNumber ?? 1;
                    });
                  },
                  onPageChanged: (pageNumber) {
                    if (!mounted || pageNumber == null) return;
                    setState(() => _currentPage = pageNumber);
                  },
                  onGeneralTap: (context, controller, details) {
                    if (details.type == PdfViewerGeneralTapType.tap) {
                      _toggleChrome();
                      return true;
                    }
                    return false;
                  },
                  loadingBannerBuilder: (context, bytesDownloaded, totalBytes) =>
                      const Center(
                    child: CircularProgressIndicator(color: Colors.white),
                  ),
                  errorBannerBuilder: (context, error, stackTrace, documentRef) =>
                      Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.picture_as_pdf_outlined,
                            color: Colors.white70,
                            size: 48,
                          ),
                          const SizedBox(height: 12),
                          const Text(
                            'Unable to render this PDF',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 17,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            error.toString(),
                            style: const TextStyle(color: Colors.white70),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 16),
                          FilledButton.icon(
                            onPressed: _openShareSheet,
                            icon: const Icon(Icons.share_rounded),
                            label: const Text('Share File'),
                          ),
                        ],
                      ),
                    ),
                  ),
                  viewerOverlayBuilder: (context, size, handleLinkTap) => [
                    PdfViewerScrollThumb(
                      controller: _controller,
                      orientation: ScrollbarOrientation.right,
                      thumbSize: const Size(44, 30),
                      thumbBuilder: (context, thumbSize, pageNumber, controller) =>
                          Container(
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.72),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          '${pageNumber ?? _currentPage}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

          // Translucent floating top bar
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: IgnorePointer(
              ignoring: !_chromeVisible && !_searchVisible,
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 220),
                opacity: (_chromeVisible || _searchVisible) ? 1 : 0,
                child: Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.black.withValues(alpha: 0.78),
                        Colors.black.withValues(alpha: 0.32),
                        Colors.transparent,
                      ],
                    ),
                  ),
                  child: SafeArea(
                    bottom: false,
                    child: _searchVisible
                        ? _buildSearchHeader()
                        : _buildTopHeader(),
                  ),
                ),
              ),
            ),
          ),

          // Translucent floating bottom pill bar
          if (fileExists && _totalPages > 0)
            Positioned(
              left: 16,
              right: 16,
              bottom: 0,
              child: IgnorePointer(
                ignoring: !_chromeVisible,
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 220),
                  opacity: _chromeVisible ? 1 : 0,
                  child: SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: AppTheme.navyPrimary.withValues(alpha: 0.9),
                            borderRadius: BorderRadius.circular(28),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.3),
                                blurRadius: 16,
                                offset: const Offset(0, 6),
                              ),
                            ],
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                icon: const Icon(
                                  Icons.zoom_out_rounded,
                                  color: Colors.white,
                                  size: 20,
                                ),
                                tooltip: 'Zoom out',
                                onPressed: () {
                                  if (_controller.isReady) {
                                    _controller.zoomDown();
                                  }
                                  _scheduleAutoHide();
                                },
                              ),
                              InkWell(
                                borderRadius: BorderRadius.circular(20),
                                onTap: _openGoToPageDialog,
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 8,
                                  ),
                                  child: Text(
                                    'Page $_currentPage / $_totalPages',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w600,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                              ),
                              IconButton(
                                icon: const Icon(
                                  Icons.zoom_in_rounded,
                                  color: Colors.white,
                                  size: 20,
                                ),
                                tooltip: 'Zoom in',
                                onPressed: () {
                                  if (_controller.isReady) {
                                    _controller.zoomUp();
                                  }
                                  _scheduleAutoHide();
                                },
                              ),
                              Container(
                                width: 1,
                                height: 20,
                                color: Colors.white24,
                                margin: const EdgeInsets.symmetric(horizontal: 4),
                              ),
                              TextButton.icon(
                                onPressed: _openShareSheet,
                                icon: const Icon(
                                  Icons.share_rounded,
                                  size: 18,
                                  color: Colors.white,
                                ),
                                label: const Text(
                                  'Share',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildTopHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 4, 8, 12),
      child: Row(
        children: [
          IconButton(
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
            tooltip: 'Back',
          ),
          Expanded(
            child: Text(
              widget.document.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (_textSearcher != null)
            IconButton(
              onPressed: _openSearch,
              icon: const Icon(Icons.search_rounded, color: Colors.white),
              tooltip: 'Search text',
            ),
          IconButton(
            onPressed: _openShareSheet,
            icon: const Icon(Icons.share_rounded, color: Colors.white),
            tooltip: 'Share PDF',
          ),
        ],
      ),
    );
  }

  Widget _buildSearchHeader() {
    final searcher = _textSearcher;
    final matches = searcher?.matches ?? const [];
    final currentIndex = searcher?.currentIndex;

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 8, 12),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: _searchInputController,
              autofocus: true,
              style: const TextStyle(color: Colors.white),
              decoration: InputDecoration(
                hintText: 'Search inside PDF...',
                hintStyle: const TextStyle(color: Colors.white60),
                filled: true,
                fillColor: Colors.white.withValues(alpha: 0.14),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                isDense: true,
              ),
              onChanged: (value) {
                searcher?.startTextSearch(
                  value,
                  caseInsensitive: true,
                  goToFirstMatch: true,
                );
              },
              onSubmitted: (value) {
                searcher?.startTextSearch(
                  value,
                  caseInsensitive: true,
                  goToFirstMatch: true,
                  searchImmediately: true,
                );
              },
            ),
          ),
          if (matches.isNotEmpty && currentIndex != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Text(
                '${currentIndex + 1}/${matches.length}',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          IconButton(
            onPressed:
                matches.isEmpty || searcher == null ? null : searcher.goToPrevMatch,
            icon: const Icon(Icons.keyboard_arrow_up_rounded, color: Colors.white),
          ),
          IconButton(
            onPressed:
                matches.isEmpty || searcher == null ? null : searcher.goToNextMatch,
            icon: const Icon(Icons.keyboard_arrow_down_rounded, color: Colors.white),
          ),
          IconButton(
            onPressed: _closeSearch,
            icon: const Icon(Icons.close_rounded, color: Colors.white),
          ),
        ],
      ),
    );
  }
}

class _MissingPdfView extends StatelessWidget {
  const _MissingPdfView({
    required this.fileName,
    required this.onBack,
  });

  final String fileName;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.find_in_page_outlined, size: 48, color: Colors.white70),
            const SizedBox(height: 12),
            Text(
              'File not found: $fileName',
              style: const TextStyle(color: Colors.white, fontSize: 16),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: onBack,
              child: const Text('Back to Library'),
            ),
          ],
        ),
      ),
    );
  }
}

