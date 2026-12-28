import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:smart_exam_grader/models/exam.dart';
import 'package:smart_exam_grader/models/sheet_layout.dart';
import 'package:smart_exam_grader/models/student_submission.dart';
import 'package:smart_exam_grader/services/omr_processor.dart';

/// Helper to render a synthetic A4 exam sheet onto an image, optionally placed
/// inside a darker table background with uneven lighting and simulated printed
/// letters inside empty bubbles.
img.Image _renderSyntheticSheet({
  required Exam exam,
  required Map<int, List<int>> studentShaded,
  double scale = 4.5,
  int tableMarginPx = 0,
  bool unevenLighting = false,
  bool drawHeaderBox = false,
  bool drawInnerLetterNoise = false,
  bool bluePen = false,
  int? hideMarkerIndex, // 0=TL, 1=TR, 2=BL, 3=BR
}) {
  final pageW = (SheetLayout.pageWidthMm * scale).round();
  final pageH = (SheetLayout.pageHeightMm * scale).round();
  final totalW = pageW + tableMarginPx * 2;
  final totalH = pageH + tableMarginPx * 2;

  final canvas = img.Image(width: totalW, height: totalH);
  // Dark wooden table background
  img.fill(canvas, color: img.ColorRgba8(42, 34, 28, 255));

  // White A4 paper placed at (tableMarginPx, tableMarginPx)
  img.fillRect(
    canvas,
    x1: tableMarginPx,
    y1: tableMarginPx,
    x2: tableMarginPx + pageW - 1,
    y2: tableMarginPx + pageH - 1,
    color: img.ColorRgba8(248, 248, 248, 255),
  );

  final black = img.ColorRgba8(18, 18, 18, 255);
  final outlineGray = img.ColorRgba8(85, 85, 85, 255);
  final letterGray = img.ColorRgba8(155, 155, 155, 255);
  final markColor = bluePen
      ? img.ColorRgba8(35, 55, 130, 255)
      : img.ColorRgba8(22, 22, 22, 255);

  // Draw 4 solid black corner fiducial markers
  const inset = SheetLayout.markerInsetMm;
  const halfM = SheetLayout.markerSizeMm / 2.0;
  final markerCenters = [
    [inset, inset],
    [SheetLayout.pageWidthMm - inset, inset],
    [inset, SheetLayout.pageHeightMm - inset],
    [SheetLayout.pageWidthMm - inset, SheetLayout.pageHeightMm - inset],
  ];
  for (int i = 0; i < markerCenters.length; i++) {
    if (hideMarkerIndex == i) continue;
    final c = markerCenters[i];
    img.fillRect(
      canvas,
      x1: tableMarginPx + ((c[0] - halfM) * scale).round(),
      y1: tableMarginPx + ((c[1] - halfM) * scale).round(),
      x2: tableMarginPx + ((c[0] + halfM) * scale).round(),
      y2: tableMarginPx + ((c[1] + halfM) * scale).round(),
      color: black,
    );
  }

  // Optional header box border to simulate real PDF header
  if (drawHeaderBox) {
    final hx1 = tableMarginPx + (SheetLayout.nxToPageMm(0.05) * scale).round();
    final hy1 = tableMarginPx + (SheetLayout.nyToPageMm(0.02) * scale).round();
    final hx2 = tableMarginPx + (SheetLayout.nxToPageMm(0.95) * scale).round();
    final hy2 = tableMarginPx + (SheetLayout.nyToPageMm(0.17) * scale).round();
    img.drawRect(
      canvas,
      x1: hx1,
      y1: hy1,
      x2: hx2,
      y2: hy2,
      color: outlineGray,
      thickness: 2,
    );
  }

  final layout = SheetLayout(
    questionCount: exam.questionCount,
    choiceCount: exam.choiceCount,
  );
  for (final b in layout.computeBubbles()) {
    final cx = tableMarginPx + (SheetLayout.nxToPageMm(b.nx) * scale).round();
    final cy = tableMarginPx + (SheetLayout.nyToPageMm(b.ny) * scale).round();
    final r = (SheetLayout.nRadiusToMm(b.nRadius) * scale).round();

    img.drawCircle(canvas, x: cx, y: cy, radius: r, color: outlineGray);

    if (drawInnerLetterNoise) {
      // Simulate a printed letter in the center of every bubble
      img.fillCircle(
        canvas,
        x: cx,
        y: cy,
        radius: (r * 0.25).round().clamp(1, 4),
        color: letterGray,
      );
    }

    final shaded = studentShaded[b.questionNumber] ?? [];
    if (shaded.contains(b.choiceIndex)) {
      img.fillCircle(
        canvas,
        x: cx,
        y: cy,
        radius: (r * 0.82).round(),
        color: markColor,
      );
    }
  }

  if (unevenLighting) {
    // Apply a diagonal shadow gradient across the entire photo
    for (int y = 0; y < totalH; y++) {
      for (int x = 0; x < totalW; x++) {
        final factor = 0.68 + 0.32 * ((x / totalW) * 0.6 + (y / totalH) * 0.4);
        final p = canvas.getPixel(x, y);
        canvas.setPixelRgba(
          x,
          y,
          (p.r * factor).round().clamp(0, 255),
          (p.g * factor).round().clamp(0, 255),
          (p.b * factor).round().clamp(0, 255),
          255,
        );
      }
    }
  }

  return canvas;
}

void main() {
  final answerKey = <int, int>{
    1: 0,
    2: 1,
    3: 2,
    4: 3,
    5: 0,
    6: 1,
    7: 2,
    8: 3,
    9: 0,
    10: 1,
  };

  final exam = Exam(
    id: 'test-exam-1',
    title: 'اختبار تجريبي',
    subject: 'علوم',
    questionCount: 10,
    choiceCount: 4,
    pointsPerQuestion: 2.0,
    answerKey: answerKey,
    createdAt: DateTime(2026, 1, 1),
  );

  // Q1..Q7: Correct, Q8: Wrong (0 instead of 3), Q9: Blank, Q10: Multiple (1 & 2)
  final studentShaded = <int, List<int>>{
    1: [0],
    2: [1],
    3: [2],
    4: [3],
    5: [0],
    6: [1],
    7: [2],
    8: [0],
    9: [],
    10: [1, 2],
  };

  test('OmrProcessor detects corner markers and grades clean synthetic sheet accurately', () {
    final canvas = _renderSyntheticSheet(
      exam: exam,
      studentShaded: studentShaded,
      scale: 5.0,
    );
    final output = OmrProcessor.processSheet(
      imageBytes: Uint8List.fromList(img.encodePng(canvas)),
      exam: exam,
    );

    expect(output.allMarkersDetected, isTrue);
    expect(output.correctCount, 7);
    expect(output.wrongCount, 1);
    expect(output.blankCount, 1);
    expect(output.multipleCount, 1);
    expect(output.score, 14.0);
    expect(output.maxScore, 20.0);
    expect(output.questionResults[7].status, AnswerStatus.wrong);
    expect(output.questionResults[7].selectedChoice, 0);
    expect(output.questionResults[8].status, AnswerStatus.blank);
    expect(output.questionResults[9].status, AnswerStatus.multiple);
  });

  test('OmrProcessor handles dark table background, uneven shadow, blue pen, and printed letters', () {
    final canvas = _renderSyntheticSheet(
      exam: exam,
      studentShaded: studentShaded,
      scale: 4.0,
      tableMarginPx: 140,
      unevenLighting: true,
      drawHeaderBox: true,
      drawInnerLetterNoise: true,
      bluePen: true,
    );
    final output = OmrProcessor.processSheet(
      imageBytes: Uint8List.fromList(img.encodePng(canvas)),
      exam: exam,
    );

    expect(output.allMarkersDetected, isTrue);
    expect(output.correctCount, 7);
    expect(output.wrongCount, 1);
    expect(output.blankCount, 1);
    expect(output.multipleCount, 1);
    expect(output.score, 14.0);
  });

  test('OmrProcessor recovers alignment from 3 corner markers when 1 is obscured', () {
    final canvas = _renderSyntheticSheet(
      exam: exam,
      studentShaded: studentShaded,
      scale: 4.0,
      tableMarginPx: 80,
      hideMarkerIndex: 3, // Hide bottom-right marker
    );
    final output = OmrProcessor.processSheet(
      imageBytes: Uint8List.fromList(img.encodePng(canvas)),
      exam: exam,
    );

    expect(output.allMarkersDetected, isFalse);
    expect(output.correctCount, 7);
    expect(output.wrongCount, 1);
    expect(output.blankCount, 1);
    expect(output.multipleCount, 1);
    expect(output.score, 14.0);
  });

  test('OmrProcessor reads markerless RTL (D C B A) bubble sheet without corner squares', () {
    // Render a markerless 10x4 bubble sheet (no corner fiducial squares) with RTL D C B A layout
    final canvas = img.Image(width: 600, height: 1100);
    img.fill(canvas, color: img.ColorRgba8(250, 250, 250, 255));

    final outline = img.ColorRgba8(40, 40, 40, 255);
    final filled = img.ColorRgba8(18, 18, 18, 255);

    // Expected answers (A=0, B=1, C=2, D=3): B, C, D, A, D, C, A, A, C, B
    final expected = [1, 2, 3, 0, 3, 2, 0, 0, 2, 1];
    final rtlExam = exam.copyWith(
      labelStyle: ChoiceLabelStyle.english,
      choicesRightToLeft: true,
      answerKey: {for (int i = 0; i < 10; i++) i + 1: expected[i]},
    );

    const r = 16;
    const colXs = [160, 245, 330, 415]; // D, C, B, A left-to-right
    for (int row = 0; row < 10; row++) {
      final cy = 140 + row * 85;
      for (int col = 0; col < 4; col++) {
        final cx = colXs[col];
        final choiceIdx = 3 - col; // RTL: col 0 = D(3), col 3 = A(0)
        img.drawCircle(canvas, x: cx, y: cy, radius: r, color: outline);
        img.drawCircle(canvas, x: cx, y: cy, radius: r - 1, color: outline);
        if (choiceIdx == expected[row]) {
          img.fillCircle(canvas, x: cx, y: cy, radius: r - 2, color: filled);
        }
      }
    }

    final output = OmrProcessor.processSheet(
      imageBytes: Uint8List.fromList(img.encodePng(canvas)),
      exam: rtlExam,
    );

    expect(output.autoGridDetected, isTrue);
    expect(output.correctCount, 10);
    expect(output.wrongCount, 0);
    expect(output.blankCount, 0);
    expect(output.score, 20.0);
  });
}
