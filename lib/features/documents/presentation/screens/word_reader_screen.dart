import 'dart:async';
import 'dart:io';

import 'package:docx_file_viewer/docx_file_viewer.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_theme.dart';
import '../../domain/entities/document_item.dart';
import '../providers/document_providers.dart';
import '../widgets/share_sheet_bottom_sheet.dart';

enum _ReaderPaperTheme {
  paper('Light', Color(0xFFFFFFFF), Color(0xFF0F172A), Color(0xFFF1F5F9)),
  sepia('Sepia', Color(0xFFF6EFE0), Color(0xFF3E2E1E), Color(0xFFEBDDC3)),
  night('Dark', Color(0xFF121824), Color(0xFFE2E8F0), Color(0xFF1E293B));

  const _ReaderPaperTheme(
    this.label,
    this.background,
    this.foreground,
    this.surfaceAccent,
  );

  final String label;
  final Color background;
  final Color foreground;
  final Color surfaceAccent;
}

class WordReaderScreen extends ConsumerStatefulWidget {
  const WordReaderScreen({
    super.key,
    required this.document,
  });

  final DocumentItem document;

  @override
  ConsumerState<WordReaderScreen> createState() => _WordReaderScreenState();
}

class _WordReaderScreenState extends ConsumerState<WordReaderScreen> {
  final DocxSearchController _docxSearchController = DocxSearchController();
  final TextEditingController _searchInputController = TextEditingController();

  bool _chromeVisible = true;
  bool _searchVisible = false;
  bool _renderAsDocx = false;
  bool _isCheckingFormat = true;
  double _textScale = 1.05;
  _ReaderPaperTheme _paperTheme = _ReaderPaperTheme.paper;
  Timer? _autoHideTimer;

  LegacyWordContent? _legacyContent;
  String? _loadError;
  String _legacySearchQuery = '';
  int _legacyMatchIndex = 0;

  @override
  void initState() {
    super.initState();
    _docxSearchController.addListener(_onDocxSearchUpdated);
    _prepareDocument();
    _scheduleAutoHide();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_isCheckingFormat &&
        Theme.of(context).brightness == Brightness.dark &&
        _paperTheme == _ReaderPaperTheme.paper) {
      _paperTheme = _ReaderPaperTheme.night;
    }
  }

  @override
  void dispose() {
    _autoHideTimer?.cancel();
    _docxSearchController.removeListener(_onDocxSearchUpdated);
    _docxSearchController.dispose();
    _searchInputController.dispose();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  void _onDocxSearchUpdated() {
    if (mounted && _searchVisible) {
      setState(() {});
    }
  }

  Future<void> _activateDocxFallback() async {
    if (!mounted) return;
    setState(() {
      _renderAsDocx = false;
      _isCheckingFormat = true;
      _loadError = null;
    });

    final result = await ref
        .read(extractLegacyWordUseCaseProvider)
        .call(widget.document.path, forceFallback: true);
    if (!mounted) return;

    result.fold(
      onSuccess: (content) {
        setState(() {
          _legacyContent = content;
          _isCheckingFormat = false;
        });
      },
      onFailure: (failure) {
        setState(() {
          _isCheckingFormat = false;
          _loadError = failure.message;
        });
      },
    );
  }

  Future<void> _prepareDocument() async {
    final file = File(widget.document.path);
    if (!file.existsSync()) {
      if (!mounted) return;
      setState(() {
        _isCheckingFormat = false;
        _loadError = 'This Word file could not be found on device storage.';
      });
      return;
    }

    // Check magic header synchronously so .docx and misnamed .doc (ZIP) open immediately.
    var isZip = false;
    try {
      final raf = file.openSync(mode: FileMode.read);
      try {
        final header = raf.readSync(4);
        isZip = header.length >= 4 &&
            header[0] == 0x50 &&
            header[1] == 0x4B &&
            header[2] == 0x03 &&
            header[3] == 0x04;
      } finally {
        raf.closeSync();
      }
    } catch (_) {
      isZip = widget.document.kind == DocumentKind.docx;
    }

    if (isZip || widget.document.kind == DocumentKind.docx) {
      _renderAsDocx = true;
      _isCheckingFormat = false;
      if (mounted) setState(() {});
      return;
    }

    // Legacy binary .doc or RTF via Kotlin LegacyDocExtractor
    final result = await ref
        .read(extractLegacyWordUseCaseProvider)
        .call(widget.document.path);
    if (!mounted) return;

    result.fold(
      onSuccess: (content) {
        if (content.format == 'docx') {
          setState(() {
            _renderAsDocx = true;
            _isCheckingFormat = false;
          });
        } else {
          setState(() {
            _renderAsDocx = false;
            _legacyContent = content;
            _isCheckingFormat = false;
          });
        }
      },
      onFailure: (failure) {
        setState(() {
          _isCheckingFormat = false;
          _loadError = failure.message;
        });
      },
    );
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
    _autoHideTimer?.cancel();
    setState(() {
      _searchVisible = true;
      _chromeVisible = true;
    });
    _applySystemUi();
  }

  void _closeSearch() {
    _searchInputController.clear();
    if (_renderAsDocx) {
      _docxSearchController.clear();
    }
    setState(() {
      _searchVisible = false;
      _legacySearchQuery = '';
      _legacyMatchIndex = 0;
    });
    _scheduleAutoHide();
  }

  void _runSearch(String query) {
    if (_renderAsDocx) {
      _docxSearchController.search(query);
    } else {
      setState(() {
        _legacySearchQuery = query.trim();
        _legacyMatchIndex = 0;
      });
    }
  }

  List<int> get _legacyMatchingParagraphIndices {
    final paragraphs = _legacyContent?.paragraphs ?? const [];
    final q = _legacySearchQuery.toLowerCase();
    if (q.isEmpty) return const [];
    final hits = <int>[];
    for (var i = 0; i < paragraphs.length; i++) {
      if (paragraphs[i].toLowerCase().contains(q)) {
        hits.add(i);
      }
    }
    return hits;
  }

  Future<void> _openShareSheet() async {
    _autoHideTimer?.cancel();
    await showShareDocumentSheet(context, widget.document);
    if (mounted) _scheduleAutoHide();
  }

  Future<void> _openAppearanceSheet() async {
    _autoHideTimer?.cancel();
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => StatefulBuilder(
        builder: (context, setModalState) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Reading Appearance',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
              const SizedBox(height: 16),
              Row(
                children: _ReaderPaperTheme.values.map((themeOption) {
                  final selected = _paperTheme == themeOption;
                  return Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () {
                          setModalState(() => _paperTheme = themeOption);
                          setState(() => _paperTheme = themeOption);
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          decoration: BoxDecoration(
                            color: themeOption.background,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: selected
                                  ? AppTheme.wordBlue
                                  : Colors.grey.withValues(alpha: 0.35),
                              width: selected ? 2.2 : 1,
                            ),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            themeOption.label,
                            style: TextStyle(
                              color: themeOption.foreground,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(growable: false),
              ),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Text size',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  Text(
                    '${(_textScale * 100).round()}%',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              Slider(
                value: _textScale,
                min: 0.85,
                max: 1.5,
                divisions: 13,
                onChanged: (val) {
                  setModalState(() => _textScale = val);
                  setState(() => _textScale = val);
                },
              ),
            ],
          ),
        ),
      ),
    );
    if (mounted) _scheduleAutoHide();
  }

  DocxViewTheme _buildDocxTheme() {
    final baseFont = 15.0 * _textScale;
    final fg = _paperTheme.foreground;
    final bg = _paperTheme.background;
    final surface = _paperTheme.surfaceAccent;
    final isNight = _paperTheme == _ReaderPaperTheme.night;

    return DocxViewTheme(
      backgroundColor: bg,
      defaultTextStyle: TextStyle(
        fontSize: baseFont,
        color: fg,
        height: 1.6,
      ),
      headingStyles: {
        1: TextStyle(
            fontSize: 26 * _textScale, fontWeight: FontWeight.w700, color: fg),
        2: TextStyle(
            fontSize: 22 * _textScale, fontWeight: FontWeight.w700, color: fg),
        3: TextStyle(
            fontSize: 19 * _textScale, fontWeight: FontWeight.w600, color: fg),
        4: TextStyle(
            fontSize: 17 * _textScale, fontWeight: FontWeight.w600, color: fg),
        5: TextStyle(
            fontSize: 15.5 * _textScale, fontWeight: FontWeight.w600, color: fg),
        6: TextStyle(
            fontSize: 14.5 * _textScale, fontWeight: FontWeight.w600, color: fg),
      },
      codeBlockBackground: surface,
      codeTextStyle: TextStyle(
        fontFamily: 'monospace',
        fontSize: 13 * _textScale,
        color: fg,
      ),
      blockquoteBackground: surface.withValues(alpha: 0.6),
      blockquoteBorderColor: AppTheme.wordBlue,
      tableBorderColor: fg.withValues(alpha: 0.22),
      tableHeaderBackground: surface,
      linkStyle: TextStyle(
        color: isNight ? const Color(0xFF60A5FA) : AppTheme.wordBlue,
        decoration: TextDecoration.underline,
      ),
      bulletColor: fg.withValues(alpha: 0.85),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _paperTheme.background,
      body: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: _toggleChrome,
              child: SafeArea(
                top: false,
                bottom: false,
                child: _buildBodyContent(),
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
                        Colors.black.withValues(alpha: 0.3),
                        Colors.transparent,
                      ],
                    ),
                  ),
                  child: SafeArea(
                    bottom: false,
                    child: _searchVisible
                        ? _buildSearchBar()
                        : _buildTopHeader(),
                  ),
                ),
              ),
            ),
          ),

          // Translucent floating bottom pill bar
          if (!_isCheckingFormat && _loadError == null)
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
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: AppTheme.navyPrimary.withValues(alpha: 0.92),
                            borderRadius: BorderRadius.circular(28),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.28),
                                blurRadius: 16,
                                offset: const Offset(0, 6),
                              ),
                            ],
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              TextButton.icon(
                                onPressed: _openAppearanceSheet,
                                icon: const Icon(
                                  Icons.text_fields_rounded,
                                  color: Colors.white,
                                  size: 18,
                                ),
                                label: const Text(
                                  'Aa',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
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
                                  color: Colors.white,
                                  size: 18,
                                ),
                                label: const Text(
                                  'Share File',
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

  Widget _buildBodyContent() {
    if (_isCheckingFormat) {
      return Center(
        child: CircularProgressIndicator(color: _paperTheme.foreground),
      );
    }

    if (_loadError != null) {
      return _WordFallbackMessage(
        title: 'Unable to open document',
        message: _loadError!,
        foreground: _paperTheme.foreground,
        onShareTap: _openShareSheet,
      );
    }

    if (_renderAsDocx) {
      return DocxView(
        key: ValueKey('${_paperTheme.name}-${_textScale.toStringAsFixed(2)}'),
        path: widget.document.path,
        searchController: _docxSearchController,
        config: DocxViewConfig(
          pageMode: DocxPageMode.continuous,
          enableSearch: true,
          enableZoom: true,
          enableSelection: true,
          minScale: 0.85,
          maxScale: 3.5,
          padding: const EdgeInsets.fromLTRB(20, 68, 20, 88),
          backgroundColor: _paperTheme.background,
          theme: _buildDocxTheme(),
          customFontFallbacks: const [
            'Noto Sans Bengali',
            'Noto Sans',
            'Roboto',
            'sans-serif',
          ],
        ),
        onError: (_) => _activateDocxFallback(),
      );
    }

    final legacy = _legacyContent;
    if (legacy == null) {
      return _WordFallbackMessage(
        title: 'Document could not be parsed',
        message: 'Try sharing or opening this file in another viewer.',
        foreground: _paperTheme.foreground,
        onShareTap: _openShareSheet,
      );
    }

    if (legacy.isEncrypted) {
      return _WordFallbackMessage(
        title: 'Password-protected Word file',
        message:
            'Encrypted legacy .doc files cannot be decrypted directly, but you can share the file as-is.',
        foreground: _paperTheme.foreground,
        onShareTap: _openShareSheet,
      );
    }

    if (legacy.paragraphs.isEmpty) {
      return _WordFallbackMessage(
        title: 'No readable text found',
        message:
            'This legacy .doc file appears empty or uses an unsupported embedded layout.',
        foreground: _paperTheme.foreground,
        onShareTap: _openShareSheet,
      );
    }

    final hits = _legacyMatchingParagraphIndices;
    final activeParagraph = hits.isNotEmpty && _legacyMatchIndex < hits.length
        ? hits[_legacyMatchIndex]
        : -1;

    return InteractiveViewer(
      minScale: 0.9,
      maxScale: 3.0,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(22, 72, 22, 92),
        itemCount: legacy.paragraphs.length,
        separatorBuilder: (_, _) => const SizedBox(height: 12),
        itemBuilder: (context, index) {
          final text = legacy.paragraphs[index];
          final isActiveHit = index == activeParagraph;
          return Container(
            padding: isActiveHit
                ? const EdgeInsets.symmetric(horizontal: 8, vertical: 4)
                : EdgeInsets.zero,
            decoration: isActiveHit
                ? BoxDecoration(
                    color: Colors.amber.withValues(alpha: 0.25),
                    borderRadius: BorderRadius.circular(8),
                  )
                : null,
            child: SelectableText(
              text,
              style: TextStyle(
                fontSize: 15.5 * _textScale,
                height: 1.62,
                color: _paperTheme.foreground,
              ),
            ),
          );
        },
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
          IconButton(
            onPressed: _openSearch,
            icon: const Icon(Icons.search_rounded, color: Colors.white),
            tooltip: 'Search document',
          ),
          IconButton(
            onPressed: _openAppearanceSheet,
            icon: const Icon(Icons.text_fields_rounded, color: Colors.white),
            tooltip: 'Appearance',
          ),
          IconButton(
            onPressed: _openShareSheet,
            icon: const Icon(Icons.share_rounded, color: Colors.white),
            tooltip: 'Share Word file',
          ),
        ],
      ),
    );
  }

  Widget _buildSearchBar() {
    final totalHits = _renderAsDocx
        ? _docxSearchController.matchCount
        : _legacyMatchingParagraphIndices.length;
    final currentHit = _renderAsDocx
        ? (_docxSearchController.currentMatchIndex >= 0
            ? _docxSearchController.currentMatchIndex + 1
            : 0)
        : (totalHits > 0 ? _legacyMatchIndex + 1 : 0);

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
                hintText: 'Search inside document...',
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
              onChanged: _runSearch,
              onSubmitted: _runSearch,
            ),
          ),
          if (totalHits > 0)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Text(
                '$currentHit/$totalHits',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          IconButton(
            onPressed: totalHits == 0
                ? null
                : () {
                    if (_renderAsDocx) {
                      _docxSearchController.previousMatch();
                    } else {
                      setState(() {
                        _legacyMatchIndex =
                            (_legacyMatchIndex - 1 + totalHits) % totalHits;
                      });
                    }
                  },
            icon: const Icon(Icons.keyboard_arrow_up_rounded, color: Colors.white),
          ),
          IconButton(
            onPressed: totalHits == 0
                ? null
                : () {
                    if (_renderAsDocx) {
                      _docxSearchController.nextMatch();
                    } else {
                      setState(() {
                        _legacyMatchIndex = (_legacyMatchIndex + 1) % totalHits;
                      });
                    }
                  },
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

class _WordFallbackMessage extends StatelessWidget {
  const _WordFallbackMessage({
    required this.title,
    required this.message,
    required this.foreground,
    required this.onShareTap,
  });

  final String title;
  final String message;
  final Color foreground;
  final VoidCallback onShareTap;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.description_outlined,
              size: 48,
              color: foreground.withValues(alpha: 0.6),
            ),
            const SizedBox(height: 14),
            Text(
              title,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: foreground,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              message,
              style: TextStyle(
                fontSize: 14,
                color: foreground.withValues(alpha: 0.72),
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: onShareTap,
              icon: const Icon(Icons.share_rounded),
              label: const Text('Share File'),
            ),
          ],
        ),
      ),
    );
  }
}
