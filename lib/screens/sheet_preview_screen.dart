import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';
import '../models/exam.dart';
import '../models/student_submission.dart';
import '../services/locale_service.dart';
import '../services/pdf_sheet_generator.dart';

class SheetPreviewScreen extends StatefulWidget {
  final Exam exam;
  final StudentSubmission? submission;

  const SheetPreviewScreen({
    super.key,
    required this.exam,
    this.submission,
  });

  @override
  State<SheetPreviewScreen> createState() => _SheetPreviewScreenState();
}

class _SheetPreviewScreenState extends State<SheetPreviewScreen> {
  Uint8List? _pdfBytes;
  String? _error;
  bool _loading = true;
  bool _busyAction = false;

  bool get _isGradedPaper => widget.submission != null;

  String get _fileName {
    final safeTitle = widget.exam.title
        .trim()
        .replaceAll(RegExp(r'[^\w\u0600-\u06FF]+'), '_');
    if (_isGradedPaper) {
      final safeStudent = widget.submission!.studentName
          .trim()
          .replaceAll(RegExp(r'[^\w\u0600-\u06FF]+'), '_');
      return 'ورقة_${safeStudent.isEmpty ? 'طالب' : safeStudent}_${safeTitle.isEmpty ? 'امتحان' : safeTitle}.pdf';
    }
    return 'ورقة_إجابة_${safeTitle.isEmpty ? 'امتحان' : safeTitle}.pdf';
  }

  String get _screenTitle {
    if (_isGradedPaper) {
      return tr(
        'طباعة ورقة: ${widget.submission!.studentName}',
        'Print Sheet: ${widget.submission!.studentName}',
      );
    }
    return tr(
      'ورقة الإجابة: ${widget.exam.title}',
      'Answer Sheet: ${widget.exam.title}',
    );
  }

  @override
  void initState() {
    super.initState();
    _generateSheet();
  }

  Future<void> _generateSheet() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final bytes = _isGradedPaper
          ? await PdfSheetGenerator.generateGradedPaperPdf(
              exam: widget.exam,
              submission: widget.submission!,
            )
          : await PdfSheetGenerator.generateBubbleSheet(widget.exam);
      if (!mounted) return;
      setState(() {
        _pdfBytes = bytes;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = tr(
          'تعذر إنشاء ورقة الإجابة: $e',
          'Could not generate answer sheet: $e',
        );
        _loading = false;
      });
    }
  }

  Future<Uint8List> _buildPreviewPdf(PdfPageFormat _) async => _pdfBytes!;

  Future<void> _printSheet() async {
    final bytes = _pdfBytes;
    if (bytes == null || _busyAction) return;
    setState(() => _busyAction = true);
    try {
      await Printing.layoutPdf(
        name: _fileName,
        format: PdfPageFormat.a4,
        dynamicLayout: false,
        onLayout: (_) async => bytes,
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr(
              'تعذر فتح نافذة الطباعة: $e',
              'Could not open print dialog: $e',
            ),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _busyAction = false);
    }
  }

  Future<void> _shareSheet() async {
    final bytes = _pdfBytes;
    if (bytes == null || _busyAction) return;
    setState(() => _busyAction = true);
    try {
      await Printing.sharePdf(
        bytes: bytes,
        filename: _fileName,
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr(
              'تعذر مشاركة ملف PDF: $e',
              'Could not share PDF file: $e',
            ),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _busyAction = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    watchLocale(context);
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(_screenTitle),
        actions: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Center(
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFFF0FDF4),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: const Color(0xFF86EFAC)),
                ),
                child: const Text(
                  'A4 • 210×297 mm',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF166534),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      body: _loading
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const CircularProgressIndicator(),
                  const SizedBox(height: 12),
                  Text(
                    tr(
                      'جاري تجهيز ورقة الإجابة للطباعة...',
                      'Preparing answer sheet for printing...',
                    ),
                  ),
                ],
              ),
            )
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.error_outline,
                          size: 52,
                          color: theme.colorScheme.error,
                        ),
                        const SizedBox(height: 12),
                        Text(_error!, textAlign: TextAlign.center),
                        const SizedBox(height: 16),
                        FilledButton.icon(
                          onPressed: _generateSheet,
                          icon: const Icon(Icons.refresh),
                          label: Text(tr('إعادة المحاولة', 'Try Again')),
                        ),
                      ],
                    ),
                  ),
                )
              : Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 760),
                    child: PdfPreview(
                      build: _buildPreviewPdf,
                      initialPageFormat: PdfPageFormat.a4,
                      canChangePageFormat: false,
                      canChangeOrientation: false,
                      canDebug: false,
                      dynamicLayout: false,
                      useActions: false,
                      maxPageWidth: 680,
                      pdfFileName: _fileName,
                      padding: const EdgeInsets.all(16),
                      loadingWidget: Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const CircularProgressIndicator(),
                            const SizedBox(height: 12),
                            Text(
                              tr('جاري عرض الورقة...', 'Rendering A4 sheet...'),
                            ),
                          ],
                        ),
                      ),
                      onError: (context, error) => Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.picture_as_pdf_outlined,
                                size: 56,
                                color: Colors.grey,
                              ),
                              const SizedBox(height: 12),
                              Text(
                                tr(
                                  'تعذر عرض معاينة الورقة على هذا الجهاز، يمكنك الطباعة أو المشاركة مباشرة من الأزرار بالأسفل.',
                                  'Preview is unavailable on this device. You can print or share directly using the buttons below.',
                                ),
                                textAlign: TextAlign.center,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
      bottomNavigationBar: _pdfBytes == null
          ? null
          : SafeArea(
              top: false,
              child: Container(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  border: Border(top: BorderSide(color: Colors.grey.shade200)),
                ),
                child: Center(
                  heightFactor: 1,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 760),
                    child: Row(
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: _busyAction ? null : _printSheet,
                            icon: const Icon(Icons.print_outlined, size: 20),
                            label: Text(
                              tr('طباعة الورقة (A4)', 'Print A4 Sheet'),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _busyAction ? null : _shareSheet,
                            icon: const Icon(Icons.share_outlined, size: 20),
                            label: Text(
                              tr('مشاركة / حفظ PDF (A4)', 'Share / Save A4 PDF'),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
    );
  }
}
