import 'dart:async';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';
import '../models/exam.dart';
import '../models/student_submission.dart';
import '../services/desktop_scanner_service.dart';
import '../services/license_service.dart';
import '../services/locale_service.dart';
import '../services/omr_processor.dart';
import '../services/storage_service.dart';
import 'results_screen.dart';
import 'scan_review_screen.dart';
import 'subscription_screen.dart';

class _DesktopOmrPayload {
  final Uint8List imageBytes;
  final Exam exam;
  final bool choicesRightToLeft;

  const _DesktopOmrPayload(
    this.imageBytes,
    this.exam,
    this.choicesRightToLeft,
  );
}

OmrScanOutput _runDesktopOmrIsolate(_DesktopOmrPayload payload) {
  return OmrProcessor.processSheet(
    imageBytes: payload.imageBytes,
    exam: payload.exam,
    choicesRightToLeftOverride: payload.choicesRightToLeft,
  );
}

class _GradedSessionEntry {
  final String label;
  final double score;
  final double maxScore;
  final bool success;
  final String? error;

  const _GradedSessionEntry({
    required this.label,
    required this.score,
    required this.maxScore,
    this.success = true,
    this.error,
  });
}

class DesktopScannerScreen extends StatefulWidget {
  final Exam exam;
  final UserLicenseInfo? license;
  final ValueChanged<UserLicenseInfo>? onLicenseChanged;
  final VoidCallback? onSignedOut;

  const DesktopScannerScreen({
    super.key,
    required this.exam,
    this.license,
    this.onLicenseChanged,
    this.onSignedOut,
  });

  @override
  State<DesktopScannerScreen> createState() => _DesktopScannerScreenState();
}

class _DesktopScannerScreenState extends State<DesktopScannerScreen> {
  UserLicenseInfo? _currentLicense;
  late bool _choicesRightToLeft;
  List<ScannerDeviceInfo> _scanners = [];
  String? _selectedScannerId;
  bool _loadingScanners = false;

  bool _busy = false;
  String _statusMessage = '';
  int _progressCurrent = 0;
  int _progressTotal = 0;

  // Watch folder state (desktop only)
  String? _watchedFolderPath;
  StreamSubscription<String>? _folderSubscription;
  final List<String> _watchQueue = [];
  bool _processingWatchQueue = false;

  final List<_GradedSessionEntry> _sessionLog = [];

  bool get _canBatchGrade => _currentLicense?.canBatchGrade ?? false;

  @override
  void initState() {
    super.initState();
    _currentLicense = widget.license;
    _choicesRightToLeft = widget.exam.choicesRightToLeft;
    if (DesktopScannerService.isWindows) {
      _refreshScanners();
    }
  }

  Future<void> _openUpgradeForBatch() async {
    final activeLicense = _currentLicense ??
        const UserLicenseInfo(
          uid: '',
          email: '',
          displayName: '',
          state: LicenseState.activeTrial,
        );
    final updated = await Navigator.push<UserLicenseInfo>(
      context,
      MaterialPageRoute(
        builder: (_) => SubscriptionScreen(
          license: activeLicense,
          canDismiss: true,
          isBatchUpgradePrompt: true,
          onLicenseUpdated: (info) {
            if (mounted) setState(() => _currentLicense = info);
            widget.onLicenseChanged?.call(info);
          },
          onSignedOut: () => widget.onSignedOut?.call(),
        ),
      ),
    );
    if (updated != null && mounted) {
      setState(() => _currentLicense = updated);
      widget.onLicenseChanged?.call(updated);
    }
  }

  @override
  void dispose() {
    _stopWatchingFolder(silent: true);
    super.dispose();
  }

  Future<void> _refreshScanners() async {
    setState(() => _loadingScanners = true);
    final devices = await DesktopScannerService.listWindowsScanners();
    if (!mounted) return;
    setState(() {
      _scanners = devices;
      if (devices.isNotEmpty &&
          !devices.any((d) => d.id == _selectedScannerId)) {
        _selectedScannerId = devices.first.id;
      } else if (devices.isEmpty) {
        _selectedScannerId = null;
      }
      _loadingScanners = false;
    });
  }

  Future<void> _scanWithWindowsDialog() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _statusMessage = 'جارٍ فتح نافذة الماسح الضوئي...';
      _progressCurrent = 0;
      _progressTotal = 0;
    });

    try {
      final item = await DesktopScannerService.scanWithWindowsDialog();
      if (!mounted) return;
      if (item == null) {
        setState(() => _busy = false);
        return;
      }
      await _processSingleSheetAndReview(item);
    } catch (e) {
      _showError(e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _statusMessage = '';
        });
      }
    }
  }

  Future<void> _scanBatchAdf() async {
    if (_busy) return;
    if (!_canBatchGrade) {
      await _openUpgradeForBatch();
      return;
    }
    setState(() {
      _busy = true;
      _statusMessage = 'جارٍ سحب الأوراق من الملقّم الآلي (ADF)...';
      _progressCurrent = 0;
      _progressTotal = 0;
    });

    try {
      final items = await DesktopScannerService.scanBatchFromWindowsAdf(
        deviceId: _selectedScannerId,
      );
      if (!mounted) return;
      if (items.isEmpty) {
        _showInfo('لم يتم استلام أي أوراق من الماسح الضوئي.');
        return;
      }
      if (items.length == 1) {
        await _processSingleSheetAndReview(items.first);
      } else {
        await _processBatchSheets(items);
      }
    } catch (e) {
      _showError(e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _statusMessage = '';
          _progressCurrent = 0;
          _progressTotal = 0;
        });
      }
    }
  }

  Future<void> _pickImagesFromDevice() async {
    if (_busy) return;
    const typeGroup = XTypeGroup(
      label: 'صور أوراق الإجابة',
      extensions: DesktopScannerService.supportedImageExtensions,
    );
    final files = await openFiles(acceptedTypeGroups: const [typeGroup]);
    if (files.isEmpty || !mounted) return;

    if (files.length > 1 && !_canBatchGrade) {
      await _openUpgradeForBatch();
      return;
    }

    setState(() {
      _busy = true;
      _statusMessage = 'جارٍ قراءة الصور المحددة...';
      _progressCurrent = 0;
      _progressTotal = files.length;
    });

    try {
      final items = <ScannedSheetItem>[];
      for (final xf in files) {
        final bytes = await xf.readAsBytes();
        items.add(
          ScannedSheetItem(
            label: p.basenameWithoutExtension(xf.name),
            bytes: bytes,
          ),
        );
      }
      if (!mounted) return;
      if (items.length == 1) {
        await _processSingleSheetAndReview(items.first);
      } else {
        await _processBatchSheets(items);
      }
    } catch (e) {
      _showError('تعذر معالجة الصور: $e');
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _statusMessage = '';
          _progressCurrent = 0;
          _progressTotal = 0;
        });
      }
    }
  }

  Future<void> _pickPdfFromDevice() async {
    if (_busy) return;
    const typeGroup = XTypeGroup(
      label: 'ملفات PDF',
      extensions: ['pdf'],
    );
    final xf = await openFile(acceptedTypeGroups: const [typeGroup]);
    if (xf == null || !mounted) return;

    setState(() {
      _busy = true;
      _statusMessage = 'جارٍ تحويل صفحات ملف PDF إلى صور للتصحيح...';
      _progressCurrent = 0;
      _progressTotal = 0;
    });

    try {
      final pdfBytes = await xf.readAsBytes();
      final items = await DesktopScannerService.extractImagesFromPdf(
        pdfBytes,
        sourceName: xf.name,
      );
      if (!mounted) return;
      if (items.isEmpty) {
        _showInfo(
          tr(
            'ملف PDF لا يحتوي على صفحات صالحة.',
            'The PDF file has no valid pages.',
          ),
        );
        return;
      }
      if (items.length > 1 && !_canBatchGrade) {
        setState(() {
          _busy = false;
          _statusMessage = '';
        });
        await _openUpgradeForBatch();
        return;
      }
      if (items.length == 1) {
        await _processSingleSheetAndReview(items.first);
      } else {
        await _processBatchSheets(items);
      }
    } catch (e) {
      _showError('تعذر قراءة ملف PDF: $e');
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _statusMessage = '';
          _progressCurrent = 0;
          _progressTotal = 0;
        });
      }
    }
  }

  Future<void> _toggleWatchFolder() async {
    if (_watchedFolderPath != null) {
      _stopWatchingFolder();
      return;
    }
    if (!_canBatchGrade) {
      await _openUpgradeForBatch();
      return;
    }

    final dirPath = await getDirectoryPath(
      confirmButtonText: 'اختيار مجلد المراقبة',
    );
    if (dirPath == null || !mounted) return;

    final sub = await DesktopScannerService.watchDirectoryForFiles(
      dirPath,
      onNewFile: (path) {
        _watchQueue.add(path);
        _drainWatchQueue();
      },
    );
    if (!mounted) return;
    if (sub == null) {
      _showError('تعذر مراقبة المجلد المحدد.');
      return;
    }

    _folderSubscription = sub;
    setState(() => _watchedFolderPath = dirPath);
    _showInfo(
      'تم تفعيل مراقبة المجلد. أي صورة أو ملف PDF جديد يُحفظ فيه سيُصحح تلقائياً.',
    );
  }

  void _stopWatchingFolder({bool silent = false}) {
    _folderSubscription?.cancel();
    _folderSubscription = null;
    _watchQueue.clear();
    if (!silent && mounted) {
      setState(() => _watchedFolderPath = null);
    }
  }

  Future<void> _drainWatchQueue() async {
    if (_processingWatchQueue) return;
    _processingWatchQueue = true;

    try {
      while (_watchQueue.isNotEmpty && mounted) {
        final filePath = _watchQueue.removeAt(0);
        // Wait briefly so the scanner finishes flushing the file to disk
        await Future.delayed(const Duration(milliseconds: 900));

        try {
          final items =
              await DesktopScannerService.loadSheetsFromLocalPath(filePath);
          if (items.isNotEmpty && mounted) {
            await _processBatchSheets(items, silentSummary: true);
          }
        } catch (e) {
          if (mounted) {
            setState(() {
              _sessionLog.insert(
                0,
                _GradedSessionEntry(
                  label: p.basename(filePath),
                  score: 0,
                  maxScore: widget.exam.maxScore,
                  success: false,
                  error: 'فشل التحليل: $e',
                ),
              );
            });
          }
        }
      }
    } finally {
      _processingWatchQueue = false;
    }
  }

  Future<void> _processSingleSheetAndReview(ScannedSheetItem item) async {
    if (mounted) {
      setState(() {
        _statusMessage = 'جارٍ تحليل الورقة وتصحيح الإجابات...';
      });
    }
    final output = await compute(
      _runDesktopOmrIsolate,
      _DesktopOmrPayload(item.bytes, widget.exam, _choicesRightToLeft),
    );
    if (!mounted) return;

    setState(() {
      _busy = false;
      _statusMessage = '';
    });

    final scanNext = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => ScanReviewScreen(
          exam: widget.exam,
          scanOutput: output,
        ),
      ),
    );

    if (!mounted) return;
    setState(() {
      _sessionLog.insert(
        0,
        _GradedSessionEntry(
          label: item.label,
          score: output.score,
          maxScore: output.maxScore,
        ),
      );
    });

    if (scanNext == false) {
      Navigator.pop(context);
    }
  }

  Future<void> _processBatchSheets(
    List<ScannedSheetItem> items, {
    bool silentSummary = false,
  }) async {
    int okCount = 0;
    int failCount = 0;

    if (mounted) {
      setState(() {
        _busy = true;
        _progressTotal = items.length;
        _progressCurrent = 0;
      });
    }

    for (int i = 0; i < items.length; i++) {
      if (!mounted) return;
      final item = items[i];
      setState(() {
        _progressCurrent = i + 1;
        _statusMessage =
            'جارٍ تصحيح الورقة ${i + 1} من ${items.length}: ${item.label}';
      });

      try {
        final output = await compute(
          _runDesktopOmrIsolate,
          _DesktopOmrPayload(item.bytes, widget.exam, _choicesRightToLeft),
        );

        final id = const Uuid().v4();
        final imgPath = await StorageService.instance.saveAnnotatedImage(
          id,
          output.annotatedImagePng,
        );

        final submission = StudentSubmission(
          id: id,
          examId: widget.exam.id,
          studentName: item.label.trim().isEmpty
              ? 'طالب ${i + 1}'
              : item.label.trim(),
          studentId: '',
          score: output.score,
          maxScore: output.maxScore,
          correctCount: output.correctCount,
          wrongCount: output.wrongCount,
          blankCount: output.blankCount,
          multipleCount: output.multipleCount,
          questionResults: output.questionResults,
          gradedAt: DateTime.now(),
          annotatedImagePath: imgPath,
        );
        await StorageService.instance.saveSubmission(submission);

        okCount++;
        if (mounted) {
          setState(() {
            _sessionLog.insert(
              0,
              _GradedSessionEntry(
                label: submission.studentName,
                score: output.score,
                maxScore: output.maxScore,
              ),
            );
          });
        }
      } catch (e) {
        failCount++;
        if (mounted) {
          setState(() {
            _sessionLog.insert(
              0,
              _GradedSessionEntry(
                label: item.label,
                score: 0,
                maxScore: widget.exam.maxScore,
                success: false,
                error: e.toString(),
              ),
            );
          });
        }
      }
    }

    if (!mounted) return;
    setState(() {
      _busy = false;
      _statusMessage = '';
      _progressCurrent = 0;
      _progressTotal = 0;
    });

    if (!silentSummary) {
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('اكتمل تصحيح الدفعة'),
          content: Text(
            'تم تصحيح وحفظ $okCount ورقة بنجاح'
            '${failCount > 0 ? '، وتعذرت معالجة $failCount ورقة.' : '.'}\n'
            'يمكنك الآن مراجعة النتائج وتعديل أسماء الطلاب أو تصدير ملف Excel.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('متابعة المسح'),
            ),
            FilledButton.icon(
              onPressed: () {
                Navigator.pop(ctx);
                _openResults();
              },
              icon: const Icon(Icons.bar_chart_rounded, size: 18),
              label: const Text('عرض النتائج'),
            ),
          ],
        ),
      );
    }
  }

  Future<void> _openResults() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => ResultsScreen(exam: widget.exam)),
    );
  }

  void _showError(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: Colors.red.shade700,
      ),
    );
  }

  void _showInfo(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg)),
    );
  }

  @override
  Widget build(BuildContext context) {
    watchLocale(context);
    final theme = Theme.of(context);
    final isWindows = DesktopScannerService.isWindows;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          kIsWeb
              ? tr(
                  'تصحيح الأوراق (صور / PDF) • ${widget.exam.title}',
                  'Grade Sheets (Images / PDF) • ${widget.exam.title}',
                )
              : tr(
                  'التصحيح على الحاسوب • ${widget.exam.title}',
                  'Desktop Grading • ${widget.exam.title}',
                ),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: FilledButton.tonalIcon(
              onPressed: _openResults,
              icon: const Icon(Icons.bar_chart_rounded, size: 18),
              label: Text(tr('عرض النتائج', 'View Results')),
            ),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1080),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              // Top settings & scanner status card
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Wrap(
                    spacing: 16,
                    runSpacing: 12,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (isWindows)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.scanner_outlined,
                              color: _scanners.isNotEmpty
                                  ? Colors.green.shade700
                                  : Colors.grey.shade600,
                            ),
                            const SizedBox(width: 10),
                            if (_loadingScanners)
                              const Text('جارٍ البحث عن الماسحات الضوئية...')
                            else if (_scanners.isEmpty)
                              Text(
                                'لا يوجد ماسح ضوئي متصل حالياً (يمكنك استيراد الصور أو PDF)',
                                style: TextStyle(color: Colors.grey.shade700),
                              )
                            else
                              DropdownButton<String>(
                                value: _selectedScannerId,
                                underline: const SizedBox.shrink(),
                                items: _scanners
                                    .map(
                                      (d) => DropdownMenuItem(
                                        value: d.id,
                                        child: Text(d.name),
                                      ),
                                    )
                                    .toList(),
                                onChanged: (v) =>
                                    setState(() => _selectedScannerId = v),
                              ),
                            const SizedBox(width: 6),
                            IconButton(
                              tooltip: 'تحديث قائمة الماسحات الضوئية',
                              onPressed:
                                  _loadingScanners ? null : _refreshScanners,
                              icon: const Icon(Icons.refresh_rounded, size: 20),
                            ),
                          ],
                        ),
                      FilterChip(
                        avatar: const Icon(Icons.swap_horiz, size: 18),
                        selected: _choicesRightToLeft,
                        label: Text(
                          _choicesRightToLeft
                              ? tr(
                                  'ترتيب الخيارات: D C B A (يمين لليسار)',
                                  'Choice Order: D C B A (Right to Left)',
                                )
                              : tr(
                                  'ترتيب الخيارات: A B C D (يسار لليمين)',
                                  'Choice Order: A B C D (Left to Right)',
                                ),
                        ),
                        onSelected: (v) =>
                            setState(() => _choicesRightToLeft = v),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Busy / batch progress banner
              if (_busy) ...[
                Card(
                  color: theme.colorScheme.primaryContainer
                      .withValues(alpha: 0.45),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2.5),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                _statusMessage.isEmpty
                                    ? 'جارٍ المعالجة...'
                                    : _statusMessage,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (_progressTotal > 1) ...[
                          const SizedBox(height: 10),
                          LinearProgressIndicator(
                            value: _progressCurrent / _progressTotal,
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
              ],

              // Main 4 Desktop Grading Actions Grid
              LayoutBuilder(
                builder: (context, constraints) {
                  final crossAxisCount = constraints.maxWidth >= 700 ? 2 : 1;
                  return GridView.count(
                    crossAxisCount: crossAxisCount,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    mainAxisSpacing: 14,
                    crossAxisSpacing: 14,
                    childAspectRatio: crossAxisCount == 2 ? 2.45 : 2.9,
                    children: [
                      if (isWindows) ...[
                        _DesktopActionCard(
                          icon: Icons.scanner_rounded,
                          color: const Color(0xFF1D4ED8),
                          title: tr('مسح ضوئي من السكانر', 'Scan from Scanner'),
                          subtitle: tr(
                            'فتح نافذة الماسح الضوئي لالتقاط ورقة ومراجعتها فوراً',
                            'Open scanner dialog to capture and review a sheet immediately',
                          ),
                          enabled: !_busy,
                          onTap: _scanWithWindowsDialog,
                        ),
                        _DesktopActionCard(
                          icon: Icons.layers_outlined,
                          color: const Color(0xFF0F766E),
                          title: tr('مسح رزمة أوراق (ADF)', 'Batch ADF Scan'),
                          subtitle: tr(
                            'سحب وتصحيح جميع الأوراق من الملقّم الآلي للسكانر دفعة واحدة',
                            'Feed and grade all sheets from the automatic document feeder at once',
                          ),
                          proLocked: !_canBatchGrade,
                          enabled: !_busy,
                          onTap: _scanBatchAdf,
                        ),
                      ],
                      _DesktopActionCard(
                        icon: Icons.photo_library_outlined,
                        color: const Color(0xFF7C3AED),
                        title: tr('استيراد صور من الجهاز', 'Import Images'),
                        subtitle: _canBatchGrade
                            ? tr(
                                'اختر صورة واحدة للمراجعة أو عشرات الصور لتصحيحها دفعة واحدة',
                                'Select a single sheet to review or dozens of images to batch grade',
                              )
                            : tr(
                                'اختر ورقة واحدة للتصحيح (التصحيح المتعدد يتطلب الترقية)',
                                'Select one sheet to grade (multiple sheets require Pro upgrade)',
                              ),
                        enabled: !_busy,
                        onTap: _pickImagesFromDevice,
                      ),
                      _DesktopActionCard(
                        icon: Icons.picture_as_pdf_outlined,
                        color: const Color(0xFFDC2626),
                        title: tr(
                          'استيراد ملف PDF متعدد الصفحات',
                          'Import Multi-Page PDF',
                        ),
                        subtitle: _canBatchGrade
                            ? tr(
                                'استيراد ملف PDF ناتج عن الماسح الضوئي وتصحيح جميع صفحاته تلقائياً',
                                'Import a scanned PDF file and automatically grade every page',
                              )
                            : tr(
                                'ورقة واحدة مجاناً • ملفات PDF متعددة الصفحات تتطلب الترقية (Pro)',
                                'Single page in trial • Multi-page PDF batch grading requires Pro',
                              ),
                        proLocked: !_canBatchGrade,
                        enabled: !_busy,
                        onTap: _pickPdfFromDevice,
                      ),
                    ],
                  );
                },
              ),
              if (DesktopScannerService.isDesktop) ...[
                const SizedBox(height: 16),

                // Watch Folder Card (desktop only - works with ANY scanner brand/driver)
                Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: _watchedFolderPath != null
                              ? Colors.green.shade50
                              : Colors.amber.shade50,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          _watchedFolderPath != null
                              ? Icons.folder_copy_rounded
                              : Icons.create_new_folder_outlined,
                          color: _watchedFolderPath != null
                              ? Colors.green.shade700
                              : Colors.amber.shade800,
                          size: 28,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _watchedFolderPath != null
                                  ? 'مراقبة المجلد مفعّلة (تصحيح تلقائي)'
                                  : 'مراقبة مجلد السكانر تلقائياً (يعمل مع جميع الطابعات)',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 14.5,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              _watchedFolderPath ??
                                  'حدد المجلد الذي يحفظ فيه برنامج السكانر صور الأوراق أو ملفات PDF؛ سيصحح البرنامج أي ملف جديد تلقائياً فور حفظه.',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: Colors.grey.shade700,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      FilledButton.icon(
                        style: _watchedFolderPath != null
                            ? FilledButton.styleFrom(
                                backgroundColor: Colors.red.shade600,
                              )
                            : null,
                        onPressed: _toggleWatchFolder,
                        icon: Icon(
                          _watchedFolderPath != null
                              ? Icons.stop_circle_outlined
                              : Icons.play_arrow_rounded,
                        ),
                        label: Text(
                          _watchedFolderPath != null
                              ? 'إيقاف المراقبة'
                              : 'اختيار مجلد',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              ],

              // Session log
              if (_sessionLog.isNotEmpty) ...[
                const SizedBox(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'سجل التصحيح في هذه الجلسة (${_sessionLog.length})',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    TextButton.icon(
                      onPressed: _openResults,
                      icon: const Icon(Icons.open_in_new, size: 16),
                      label: const Text('فتح جدول النتائج'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Card(
                  child: ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: _sessionLog.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final entry = _sessionLog[index];
                      return ListTile(
                        leading: CircleAvatar(
                          backgroundColor: entry.success
                              ? Colors.green.shade50
                              : Colors.red.shade50,
                          child: Icon(
                            entry.success
                                ? Icons.check_circle_outline
                                : Icons.error_outline,
                            color: entry.success
                                ? Colors.green.shade700
                                : Colors.red.shade700,
                          ),
                        ),
                        title: Text(
                          entry.label,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: entry.error != null
                            ? Text(
                                entry.error!,
                                style: TextStyle(
                                  color: Colors.red.shade700,
                                  fontSize: 12,
                                ),
                              )
                            : null,
                        trailing: entry.success
                            ? Chip(
                                label: Text(
                                  '${entry.score.toStringAsFixed(entry.score % 1 == 0 ? 0 : 1)} / ${entry.maxScore.toStringAsFixed(entry.maxScore % 1 == 0 ? 0 : 1)}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              )
                            : const Text(
                                'فشل',
                                style: TextStyle(color: Colors.red),
                              ),
                      );
                    },
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _DesktopActionCard extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final bool enabled;
  final bool proLocked;
  final VoidCallback onTap;

  const _DesktopActionCard({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.enabled,
    this.proLocked = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: enabled ? onTap : null,
        child: Opacity(
          opacity: enabled ? 1.0 : 0.45,
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Row(
              children: [
                Container(
                  width: 54,
                  height: 54,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(icon, color: color, size: 28),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              title,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 15.5,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          if (proLocked) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFEF3C7),
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: const Color(0xFFF59E0B),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.workspace_premium_rounded,
                                    size: 12,
                                    color: Color(0xFFB45309),
                                  ),
                                  const SizedBox(width: 3),
                                  Text(
                                    tr('ترقية', 'PRO'),
                                    style: const TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFFB45309),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        subtitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: Colors.grey.shade700,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Icon(
                  proLocked
                      ? Icons.lock_outline_rounded
                      : Icons.chevron_left_rounded,
                  color: proLocked
                      ? const Color(0xFFD97706)
                      : Colors.grey.shade500,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
