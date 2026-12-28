import 'dart:typed_data';
import 'package:flutter/services.dart' show rootBundle;
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../models/exam.dart';
import '../models/sheet_layout.dart';
import '../models/student_submission.dart';
import 'storage_service.dart';

class PdfSheetGenerator {
  static const double _mmToPt = PdfPageFormat.mm;
  static pw.Font? _cachedArialBold;

  /// Generates a standardized A4 OMR Bubble Sheet PDF whose fiducial markers
  /// and bubble coordinates match [SheetLayout] with sub-millimeter accuracy.
  static Future<Uint8List> generateBubbleSheet(Exam exam) async {
    pw.Font regularFont;
    pw.Font boldFont;
    try {
      _cachedArialBold ??=
          pw.Font.ttf(await rootBundle.load('assets/fonts/arialbd.ttf'));
      regularFont = _cachedArialBold!;
      boldFont = _cachedArialBold!;
    } catch (_) {
      try {
        regularFont = await PdfGoogleFonts.cairoRegular();
        boldFont = await PdfGoogleFonts.cairoBold();
      } catch (_) {
        regularFont = pw.Font.helvetica();
        boldFont = pw.Font.helveticaBold();
      }
    }

    final doc = pw.Document(
      title: exam.title,
      author: 'مصحح الاختبارات',
    );

    final layout = SheetLayout(
      questionCount: exam.questionCount,
      choiceCount: exam.choiceCount,
    );
    final bubbles = layout.computeBubbles();
    final labels = exam.choiceLabels;

    // Group bubbles by question number for drawing row numbers
    final firstBubbleByQ = <int, BubblePosition>{};
    for (final b in bubbles) {
      if (b.choiceIndex == 0) {
        firstBubbleByQ[b.questionNumber] = b;
      }
    }

    const inset = SheetLayout.markerInsetMm;
    const mSize = SheetLayout.markerSizeMm;
    const halfM = mSize / 2.0;

    final markerCentersMm = [
      [inset, inset], // Top-Left
      [SheetLayout.pageWidthMm - inset, inset], // Top-Right
      [inset, SheetLayout.pageHeightMm - inset], // Bottom-Left
      [
        SheetLayout.pageWidthMm - inset,
        SheetLayout.pageHeightMm - inset
      ], // Bottom-Right
    ];

    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: pw.EdgeInsets.zero,
        theme: pw.ThemeData.withFont(
          base: regularFont,
          bold: boldFont,
        ),
        build: (context) {
          return pw.Stack(
            children: [
              // 1. Four solid black corner fiducial markers
              for (final center in markerCentersMm)
                pw.Positioned(
                  left: (center[0] - halfM) * _mmToPt,
                  top: (center[1] - halfM) * _mmToPt,
                  child: pw.Container(
                    width: mSize * _mmToPt,
                    height: mSize * _mmToPt,
                    color: PdfColors.black,
                  ),
                ),

              // 2. Exam Header & Student Info Box (inside top area above gridTopNy)
              pw.Positioned(
                left: SheetLayout.nxToPageMm(0.05) * _mmToPt,
                top: SheetLayout.nyToPageMm(0.02) * _mmToPt,
                child: pw.Container(
                  width: (SheetLayout.frameWidthMm * 0.90) * _mmToPt,
                  padding: const pw.EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: pw.BoxDecoration(
                    border: pw.Border.all(color: PdfColors.grey700, width: 1),
                    borderRadius: pw.BorderRadius.circular(6),
                  ),
                  child: pw.Directionality(
                    textDirection: pw.TextDirection.rtl,
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                      children: [
                        pw.Row(
                          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                          children: [
                            pw.Text(
                              exam.title,
                              style: pw.TextStyle(
                                font: boldFont,
                                fontSize: 13,
                              ),
                            ),
                            pw.Text(
                              exam.subject.isNotEmpty
                                  ? 'المادة: ${exam.subject}'
                                  : 'ورقة إجابة (OMR)',
                              style: pw.TextStyle(
                                font: regularFont,
                                fontSize: 10,
                                color: PdfColors.grey800,
                              ),
                            ),
                          ],
                        ),
                        pw.SizedBox(height: 6),
                        pw.Row(
                          children: [
                            pw.Expanded(
                              flex: 3,
                              child: pw.Text(
                                'اسم الطالب: ....................................................',
                                style: const pw.TextStyle(fontSize: 10),
                              ),
                            ),
                            pw.SizedBox(width: 8),
                            pw.Expanded(
                              flex: 2,
                              child: pw.Text(
                                'الرقم الجامعي / الجلوس: ................',
                                style: const pw.TextStyle(fontSize: 10),
                              ),
                            ),
                          ],
                        ),
                        pw.SizedBox(height: 4),
                        pw.Text(
                          'تعليمات: ظلل الدائرة بالكامل بقلم جاف أزرق أو أسود أو قلم رصاص غامق. تجنب الشطب أو تظليل أكثر من إجابة للسؤال الواحد.',
                          style: const pw.TextStyle(
                            fontSize: 7.5,
                            color: PdfColors.grey700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              // 3. Question Numbers
              for (final entry in firstBubbleByQ.entries)
                pw.Positioned(
                  left: (SheetLayout.nxToPageMm(entry.value.nx) -
                          SheetLayout.nRadiusToMm(entry.value.nRadius) -
                          9.5) *
                      _mmToPt,
                  top: (SheetLayout.nyToPageMm(entry.value.ny) - 2.6) * _mmToPt,
                  child: pw.SizedBox(
                    width: 8 * _mmToPt,
                    child: pw.Text(
                      '${entry.key}.',
                      textAlign: pw.TextAlign.right,
                      style: pw.TextStyle(
                        font: boldFont,
                        fontSize: layout.columnCount == 3 ? 8 : 9.5,
                        color: PdfColors.grey900,
                      ),
                    ),
                  ),
                ),

              // 4. All Answer Bubbles at exact SheetLayout positions
              for (final b in bubbles)
                () {
                  final cxMm = SheetLayout.nxToPageMm(b.nx);
                  final cyMm = SheetLayout.nyToPageMm(b.ny);
                  final rMm = SheetLayout.nRadiusToMm(b.nRadius);
                  final dPt = (rMm * 2) * _mmToPt;

                  return pw.Positioned(
                    left: (cxMm - rMm) * _mmToPt,
                    top: (cyMm - rMm) * _mmToPt,
                    child: pw.Container(
                      width: dPt,
                      height: dPt,
                      alignment: pw.Alignment.center,
                      decoration: pw.BoxDecoration(
                        shape: pw.BoxShape.circle,
                        border: pw.Border.all(
                          color: PdfColors.grey800,
                          width: 0.9,
                        ),
                      ),
                      child: pw.Directionality(
                        textDirection: exam.labelStyle == ChoiceLabelStyle.arabic
                            ? pw.TextDirection.rtl
                            : pw.TextDirection.ltr,
                        child: pw.Text(
                          labels[b.choiceIndex],
                          style: pw.TextStyle(
                            font: regularFont,
                            fontSize: (dPt * 0.44).clamp(5.0, 8.2),
                            color: PdfColors.grey400,
                          ),
                        ),
                      ),
                    ),
                  );
                }(),

              // 5. Subtle footer
              pw.Positioned(
                left: SheetLayout.nxToPageMm(0.05) * _mmToPt,
                bottom: (inset - 6) * _mmToPt,
                child: pw.SizedBox(
                  width: (SheetLayout.frameWidthMm * 0.90) * _mmToPt,
                  child: pw.Directionality(
                    textDirection: pw.TextDirection.rtl,
                    child: pw.Text(
                      'عدد الأسئلة: ${exam.questionCount}  |  الدرجة الكلية: ${exam.maxScore.toStringAsFixed(exam.maxScore % 1 == 0 ? 0 : 1)}  |  مصحح الاختبارات',
                      textAlign: pw.TextAlign.center,
                      style: const pw.TextStyle(
                        fontSize: 7.5,
                        color: PdfColors.grey600,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );

    return doc.save();
  }

  /// Generates a printable A4 PDF for a single student's graded paper,
  /// including student info, score breakdown, annotated sheet image (if available),
  /// and per-question answer details.
  static Future<Uint8List> generateGradedPaperPdf({
    required Exam exam,
    required StudentSubmission submission,
  }) async {
    pw.Font regularFont;
    pw.Font boldFont;
    try {
      _cachedArialBold ??=
          pw.Font.ttf(await rootBundle.load('assets/fonts/arialbd.ttf'));
      regularFont = _cachedArialBold!;
      boldFont = _cachedArialBold!;
    } catch (_) {
      try {
        regularFont = await PdfGoogleFonts.cairoRegular();
        boldFont = await PdfGoogleFonts.cairoBold();
      } catch (_) {
        regularFont = pw.Font.helvetica();
        boldFont = pw.Font.helveticaBold();
      }
    }

    final Uint8List? annotatedImageBytes = await StorageService.instance
        .loadAnnotatedImageBytes(submission.annotatedImagePath);

    final scoreStr = submission.score
        .toStringAsFixed(submission.score % 1 == 0 ? 0 : 1);
    final maxScoreStr = submission.maxScore
        .toStringAsFixed(submission.maxScore % 1 == 0 ? 0 : 1);
    final dateStr = DateFormat('yyyy-MM-dd HH:mm').format(submission.gradedAt);
    final passed = submission.percentage >= 50;

    final doc = pw.Document(
      title: 'ورقة ${submission.studentName} - ${exam.title}',
      author: 'مصحح الاختبارات',
    );

    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(24),
        theme: pw.ThemeData.withFont(
          base: regularFont,
          bold: boldFont,
        ),
        build: (context) {
          return pw.Directionality(
            textDirection: pw.TextDirection.rtl,
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.stretch,
              children: [
                // Header card
                pw.Container(
                  padding: const pw.EdgeInsets.all(12),
                  decoration: pw.BoxDecoration(
                    border: pw.Border.all(color: PdfColors.grey700, width: 1),
                    borderRadius: pw.BorderRadius.circular(8),
                    color: PdfColors.grey100,
                  ),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                    children: [
                      pw.Row(
                        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                        children: [
                          pw.Text(
                            exam.title,
                            style: pw.TextStyle(font: boldFont, fontSize: 15),
                          ),
                          pw.Text(
                            exam.subject.isNotEmpty
                                ? 'المادة: ${exam.subject}'
                                : 'ورقة مصححة',
                            style: pw.TextStyle(
                              font: regularFont,
                              fontSize: 11,
                              color: PdfColors.grey800,
                            ),
                          ),
                        ],
                      ),
                      pw.SizedBox(height: 6),
                      pw.Row(
                        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                        children: [
                          pw.Text(
                            'الطالب: ${submission.studentName}',
                            style: pw.TextStyle(font: boldFont, fontSize: 12),
                          ),
                          if (submission.studentId.isNotEmpty)
                            pw.Text(
                              'الرقم: ${submission.studentId}',
                              style: const pw.TextStyle(fontSize: 11),
                            ),
                          pw.Text(
                            'التاريخ: $dateStr',
                            style: const pw.TextStyle(
                              fontSize: 10,
                              color: PdfColors.grey700,
                            ),
                          ),
                        ],
                      ),
                      pw.SizedBox(height: 8),
                      pw.Divider(color: PdfColors.grey400, height: 1),
                      pw.SizedBox(height: 8),
                      pw.Row(
                        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                        children: [
                          pw.Text(
                            'الدرجة: $scoreStr / $maxScoreStr (${submission.percentage.toStringAsFixed(1)}%)',
                            style: pw.TextStyle(
                              font: boldFont,
                              fontSize: 13,
                              color: passed
                                  ? PdfColors.green800
                                  : PdfColors.red800,
                            ),
                          ),
                          pw.Text(
                            'صحيحة: ${submission.correctCount}  |  خاطئة: ${submission.wrongCount}  |  فارغة: ${submission.blankCount}${submission.multipleCount > 0 ? '  |  مكررة: ${submission.multipleCount}' : ''}',
                            style: const pw.TextStyle(fontSize: 10),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                pw.SizedBox(height: 12),

                // Annotated sheet image if present
                if (annotatedImageBytes != null)
                  pw.Expanded(
                    child: pw.Container(
                      padding: const pw.EdgeInsets.all(6),
                      decoration: pw.BoxDecoration(
                        border:
                            pw.Border.all(color: PdfColors.grey400, width: 0.8),
                        borderRadius: pw.BorderRadius.circular(6),
                      ),
                      alignment: pw.Alignment.center,
                      child: pw.Image(
                        pw.MemoryImage(annotatedImageBytes),
                        fit: pw.BoxFit.contain,
                      ),
                    ),
                  )
                else
                  pw.Expanded(
                    child: pw.Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final q in submission.questionResults)
                          pw.Container(
                            width: 120,
                            padding: const pw.EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 6,
                            ),
                            decoration: pw.BoxDecoration(
                              border: pw.Border.all(
                                color: q.isCorrect
                                    ? PdfColors.green700
                                    : PdfColors.red700,
                                width: 0.8,
                              ),
                              borderRadius: pw.BorderRadius.circular(6),
                            ),
                            child: pw.Text(
                              'س${q.questionNumber}: ${exam.labelForChoice(q.selectedChoice)} (الصحيح: ${exam.labelForChoice(q.correctChoice)})',
                              style: const pw.TextStyle(fontSize: 9.5),
                            ),
                          ),
                      ],
                    ),
                  ),

                pw.SizedBox(height: 8),
                pw.Text(
                  'مصحح الاختبارات - ورقة مصححة للطالب ${submission.studentName}',
                  textAlign: pw.TextAlign.center,
                  style: const pw.TextStyle(
                    fontSize: 8,
                    color: PdfColors.grey600,
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );

    return doc.save();
  }
}
