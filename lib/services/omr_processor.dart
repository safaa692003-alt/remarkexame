import 'dart:math' as math;
import 'dart:typed_data';
import 'package:image/image.dart' as img;
import '../models/exam.dart';
import '../models/sheet_layout.dart';
import '../models/student_submission.dart';

class Point2D {
  final double x;
  final double y;
  const Point2D(this.x, this.y);
}

class OmrScanOutput {
  final List<QuestionResult> questionResults;
  final double score;
  final double maxScore;
  final int correctCount;
  final int wrongCount;
  final int blankCount;
  final int multipleCount;
  final bool allMarkersDetected;
  final bool autoGridDetected;
  final Uint8List annotatedImagePng;

  const OmrScanOutput({
    required this.questionResults,
    required this.score,
    required this.maxScore,
    required this.correctCount,
    required this.wrongCount,
    required this.blankCount,
    required this.multipleCount,
    required this.allMarkersDetected,
    this.autoGridDetected = false,
    required this.annotatedImagePng,
  });
}

class OmrProcessor {
  /// Minimum combined darkness score (0..1) inside the inner bubble area.
  static const double fillThreshold = 0.28;

  /// Minimum contrast above the row's empty-bubble baseline to count as shaded.
  static const double relativeDeltaThreshold = 0.15;

  /// Process raw photo bytes (JPEG/PNG) of an exam sheet and grade it against [exam].
  /// Supports both standardized A4 sheets with 4 corner black fiducial squares
  /// and markerless/custom bubble sheets via automatic circular bubble-grid detection.
  /// Designed to be safe to run inside Flutter's `compute()` isolate.
  static OmrScanOutput processSheet({
    required Uint8List imageBytes,
    required Exam exam,
    bool? choicesRightToLeftOverride,
  }) {
    final decoded = img.decodeImage(imageBytes);
    if (decoded == null) {
      throw ArgumentError('تعذر قراءة الصورة. تأكد من أن الملف صورة صالحة.');
    }

    // Respect EXIF orientation from mobile cameras
    img.Image working = img.bakeOrientation(decoded);

    // Downscale large camera photos for fast on-device processing
    const maxWorkingWidth = 1200;
    if (working.width > maxWorkingWidth) {
      working = img.copyResize(
        working,
        width: maxWorkingWidth,
        interpolation: img.Interpolation.linear,
      );
    }

    final width = working.width;
    final height = working.height;

    // 1. Grayscale buffer
    final gray = Uint8List(width * height);
    for (int y = 0; y < height; y++) {
      for (int x = 0; x < width; x++) {
        final p = working.getPixel(x, y);
        final lum = (0.299 * p.r + 0.587 * p.g + 0.114 * p.b).round();
        gray[y * width + x] = lum.clamp(0, 255);
      }
    }

    // 2. Detect the 4 corner black square fiducial markers using local adaptive
    //    thresholding, white quiet-zone verification, and 4-point quad geometry.
    final markers = _detectCornerMarkers(gray, width, height);

    // 2b. If no fiducial markers were found (e.g. external / custom bubble sheet
    //     without corner black squares), automatically detect the bubble grid directly!
    if (!markers.allDetected && !markers.recoveredFromThree) {
      final rtl = choicesRightToLeftOverride ?? exam.choicesRightToLeft;
      final markerlessOutput = _processMarkerlessSheet(
        working: working,
        gray: gray,
        width: width,
        height: height,
        exam: exam,
        choicesRightToLeft: rtl,
      );
      if (markerlessOutput != null) {
        return markerlessOutput;
      }
    }

    // 3. Perspective warp (rectify) to canonical SheetLayout frame
    final rectified = _warpPerspective(
      source: working,
      tl: markers.tl,
      tr: markers.tr,
      bl: markers.bl,
      br: markers.br,
      outWidth: SheetLayout.rectifiedWidth,
      outHeight: SheetLayout.rectifiedHeight,
    );

    // Grayscale of rectified image for accurate local-contrast bubble reading
    final rectW = rectified.width;
    final rectH = rectified.height;
    final rectGray = Uint8List(rectW * rectH);
    for (int y = 0; y < rectH; y++) {
      for (int x = 0; x < rectW; x++) {
        final p = rectified.getPixel(x, y);
        rectGray[y * rectW + x] =
            (0.299 * p.r + 0.587 * p.g + 0.114 * p.b).round().clamp(0, 255);
      }
    }

    // 4. Compute canonical bubble layout & refine slight global grid offset
    //    (compensates for minor printer scaling or lens distortion).
    final layout = SheetLayout(
      questionCount: exam.questionCount,
      choiceCount: exam.choiceCount,
    );
    final bubbles = layout.computeBubbles();
    final gridOffset = _estimateGridMicroOffset(rectGray, rectW, rectH, bubbles);

    // Group bubbles by question number
    final bubblesByQ = <int, List<BubblePosition>>{};
    for (final b in bubbles) {
      bubblesByQ.putIfAbsent(b.questionNumber, () => []).add(b);
    }

    final results = <QuestionResult>[];
    int correctCount = 0;
    int wrongCount = 0;
    int blankCount = 0;
    int multipleCount = 0;

    // Colors for visual verification overlay
    final greenColor = img.ColorRgba8(22, 163, 74, 255);
    final redColor = img.ColorRgba8(220, 38, 38, 255);
    final blueColor = img.ColorRgba8(37, 99, 235, 255);
    final orangeColor = img.ColorRgba8(234, 88, 12, 255);

    for (int q = 1; q <= exam.questionCount; q++) {
      final qBubbles = bubblesByQ[q] ?? [];
      qBubbles.sort((a, b) => a.choiceIndex.compareTo(b.choiceIndex));

      final scores = <double>[];
      for (final b in qBubbles) {
        final cx = b.nx * rectW + gridOffset.x;
        final cy = b.ny * rectH + gridOffset.y;
        final radius = b.nRadius * rectW;
        scores.add(_measureBubbleScore(
          rectGray,
          rectW,
          rectH,
          cx,
          cy,
          radius,
        ));
      }

      // Compute robust empty-bubble baseline for this question row
      final sortedScores = List<double>.from(scores)..sort();
      double rowBaseline = 0.0;
      if (sortedScores.isNotEmpty) {
        if (sortedScores.length >= 2 &&
            (sortedScores[1] - sortedScores[0]) < 0.12) {
          rowBaseline = (sortedScores[0] + sortedScores[1]) * 0.5;
        } else {
          rowBaseline = sortedScores[0];
        }
      }

      final filledIndices = <int>[];
      for (int c = 0; c < scores.length; c++) {
        if (scores[c] >= fillThreshold &&
            (scores[c] - rowBaseline) >= relativeDeltaThreshold) {
          filledIndices.add(c);
        }
      }

      int? selectedChoice;
      AnswerStatus status;
      final correctChoice = exam.answerKey[q];

      if (filledIndices.isEmpty) {
        selectedChoice = null;
        status = AnswerStatus.blank;
        blankCount++;
      } else if (filledIndices.length == 1) {
        selectedChoice = filledIndices.first;
        if (correctChoice != null && selectedChoice == correctChoice) {
          status = AnswerStatus.correct;
          correctCount++;
        } else {
          status = AnswerStatus.wrong;
          wrongCount++;
        }
      } else {
        // Check if one choice is decisively darker (e.g., light erasure on another)
        final sortedFilled = List<int>.from(filledIndices)
          ..sort((a, b) => scores[b].compareTo(scores[a]));
        if (scores[sortedFilled[0]] - scores[sortedFilled[1]] >= 0.22) {
          selectedChoice = sortedFilled[0];
          if (correctChoice != null && selectedChoice == correctChoice) {
            status = AnswerStatus.correct;
            correctCount++;
          } else {
            status = AnswerStatus.wrong;
            wrongCount++;
          }
        } else {
          selectedChoice = null;
          status = AnswerStatus.multiple;
          multipleCount++;
        }
      }

      results.add(QuestionResult(
        questionNumber: q,
        selectedChoice: selectedChoice,
        correctChoice: correctChoice,
        status: status,
        fillRatios: scores,
      ));

      // Draw annotations on rectified image at exact evaluated positions
      for (final b in qBubbles) {
        final cx = (b.nx * rectW + gridOffset.x).round();
        final cy = (b.ny * rectH + gridOffset.y).round();
        final r = (b.nRadius * rectW).round();

        if (status == AnswerStatus.correct && b.choiceIndex == selectedChoice) {
          _drawThickCircle(rectified, cx, cy, r + 3, greenColor, thickness: 3);
        } else if (status == AnswerStatus.wrong) {
          if (b.choiceIndex == selectedChoice) {
            _drawThickCircle(rectified, cx, cy, r + 3, redColor, thickness: 3);
          }
          if (b.choiceIndex == correctChoice) {
            _drawThickCircle(rectified, cx, cy, r + 3, blueColor, thickness: 2);
          }
        } else if (status == AnswerStatus.blank) {
          if (b.choiceIndex == correctChoice) {
            _drawThickCircle(rectified, cx, cy, r + 3, blueColor, thickness: 2);
          }
        } else if (status == AnswerStatus.multiple) {
          if (filledIndices.contains(b.choiceIndex)) {
            _drawThickCircle(rectified, cx, cy, r + 3, orangeColor,
                thickness: 3);
          }
          if (b.choiceIndex == correctChoice) {
            _drawThickCircle(rectified, cx, cy, r + 3, blueColor, thickness: 2);
          }
        }
      }
    }

    final score = correctCount * exam.pointsPerQuestion;
    final annotatedPng = Uint8List.fromList(img.encodePng(rectified));

    return OmrScanOutput(
      questionResults: results,
      score: score,
      maxScore: exam.maxScore,
      correctCount: correctCount,
      wrongCount: wrongCount,
      blankCount: blankCount,
      multipleCount: multipleCount,
      allMarkersDetected: markers.allDetected,
      annotatedImagePng: annotatedPng,
    );
  }

  /// Estimate a small global (dx, dy) grid offset in [-6, +6] px by maximizing
  /// the contrast of printed circular bubble outlines against surrounding paper.
  static Point2D _estimateGridMicroOffset(
    Uint8List gray,
    int width,
    int height,
    List<BubblePosition> bubbles,
  ) {
    if (bubbles.isEmpty) return const Point2D(0, 0);

    // Sample up to 32 evenly spaced bubbles across the sheet for speed
    final step = math.max(1, bubbles.length ~/ 32);
    final sampled = <BubblePosition>[];
    for (int i = 0; i < bubbles.length; i += step) {
      sampled.add(bubbles[i]);
    }

    double bestScore = -1e9;
    double bestDx = 0;
    double bestDy = 0;

    // 12 points around the bubble outline at angle k * pi / 6
    const numAngles = 12;
    final cosA = List<double>.generate(
        numAngles, (k) => math.cos(k * 2 * math.pi / numAngles));
    final sinA = List<double>.generate(
        numAngles, (k) => math.sin(k * 2 * math.pi / numAngles));

    for (int dy = -6; dy <= 6; dy += 2) {
      for (int dx = -6; dx <= 6; dx += 2) {
        double totalContrast = 0;
        int count = 0;

        for (final b in sampled) {
          final cx = b.nx * width + dx;
          final cy = b.ny * height + dy;
          final r = b.nRadius * width;
          final outerR = r * 1.38;

          double rimSum = 0;
          double outSum = 0;
          int validPts = 0;

          for (int k = 0; k < numAngles; k++) {
            final rx = (cx + r * cosA[k]).round();
            final ry = (cy + r * sinA[k]).round();
            final ox = (cx + outerR * cosA[k]).round();
            final oy = (cy + outerR * sinA[k]).round();
            if (rx >= 0 &&
                rx < width &&
                ry >= 0 &&
                ry < height &&
                ox >= 0 &&
                ox < width &&
                oy >= 0 &&
                oy < height) {
              rimSum += gray[ry * width + rx];
              outSum += gray[oy * width + ox];
              validPts++;
            }
          }

          if (validPts >= 8) {
            totalContrast += (outSum - rimSum) / validPts;
            count++;
          }
        }

        if (count > 0) {
          // Slight preference for (0,0) when contrast is equal
          final penalty = (dx * dx + dy * dy) * 0.08;
          final score = (totalContrast / count) - penalty;
          if (score > bestScore) {
            bestScore = score;
            bestDx = dx.toDouble();
            bestDy = dy.toDouble();
          }
        }
      }
    }

    // Only apply shift if the outline contrast is meaningfully positive
    if (bestScore < 6.0) return const Point2D(0, 0);
    return Point2D(bestDx, bestDy);
  }

  /// Measure a combined darkness score (0..1) inside the inner 66% of a bubble
  /// relative to the local paper brightness in a clean ring around the bubble.
  /// Combines dark-pixel fraction with mean luminance drop so both dark pen
  /// and lighter pencil/blue pen marks are reliably separated from printed letters.
  static double _measureBubbleScore(
    Uint8List gray,
    int width,
    int height,
    double cx,
    double cy,
    double radius,
  ) {
    final innerR = radius * 0.66;
    final innerR2 = innerR * innerR;
    final ringInR2 = (radius * 1.22) * (radius * 1.22);
    final ringOutR2 = (radius * 1.54) * (radius * 1.54);

    final minX = math.max(0, (cx - radius * 1.56).floor());
    final maxX = math.min(width - 1, (cx + radius * 1.56).ceil());
    final minY = math.max(0, (cy - radius * 1.56).floor());
    final maxY = math.min(height - 1, (cy + radius * 1.56).ceil());

    // Sample outer ring to estimate local paper brightness (handles shadows)
    final ringSamples = <int>[];
    for (int y = minY; y <= maxY; y++) {
      final dy = y - cy;
      for (int x = minX; x <= maxX; x++) {
        final dx = x - cx;
        final d2 = dx * dx + dy * dy;
        if (d2 >= ringInR2 && d2 <= ringOutR2) {
          ringSamples.add(gray[y * width + x]);
        }
      }
    }

    double localPaperLum = 230.0;
    if (ringSamples.isNotEmpty) {
      ringSamples.sort();
      // 80th percentile represents clean paper background (ignoring nearby text)
      localPaperLum =
          ringSamples[(ringSamples.length * 0.80).floor()].toDouble();
      if (localPaperLum < 95.0) localPaperLum = 175.0;
    }

    final darkCutoff = math.min(localPaperLum * 0.76, 188.0);

    int totalInner = 0;
    int darkInner = 0;
    double innerLumSum = 0.0;

    for (int y = minY; y <= maxY; y++) {
      final dy = y - cy;
      for (int x = minX; x <= maxX; x++) {
        final dx = x - cx;
        if (dx * dx + dy * dy <= innerR2) {
          final v = gray[y * width + x];
          totalInner++;
          innerLumSum += v;
          if (v < darkCutoff) {
            darkInner++;
          }
        }
      }
    }

    if (totalInner == 0) return 0.0;
    final darkRatio = darkInner / totalInner;
    final innerMean = innerLumSum / totalInner;
    final meanDrop =
        ((localPaperLum - innerMean) / localPaperLum).clamp(0.0, 1.0);

    // Weighted combination: resilient to both bold printed letters inside empty
    // bubbles (low meanDrop) and medium-tone blue/pencil shading.
    return (0.55 * darkRatio + 0.45 * (meanDrop * 1.35).clamp(0.0, 1.0))
        .clamp(0.0, 1.0);
  }

  /// Build an integral image (summed-area table) for O(1) local window means.
  static Int32List _buildIntegralImage(Uint8List gray, int width, int height) {
    final stride = width + 1;
    final integral = Int32List((height + 1) * stride);
    for (int y = 0; y < height; y++) {
      int rowSum = 0;
      final rowOffset = y * width;
      final curRow = (y + 1) * stride;
      final prevRow = y * stride;
      for (int x = 0; x < width; x++) {
        rowSum += gray[rowOffset + x];
        integral[curRow + x + 1] = integral[prevRow + x + 1] + rowSum;
      }
    }
    return integral;
  }

  static double _rectMean(
    Int32List integral,
    int width,
    int height,
    int x0,
    int y0,
    int x1,
    int y1,
  ) {
    final cx0 = x0.clamp(0, width - 1);
    final cy0 = y0.clamp(0, height - 1);
    final cx1 = x1.clamp(cx0 + 1, width);
    final cy1 = y1.clamp(cy0 + 1, height);
    final stride = width + 1;
    final sum = integral[cy1 * stride + cx1] -
        integral[cy0 * stride + cx1] -
        integral[cy1 * stride + cx0] +
        integral[cy0 * stride + cx0];
    return sum / ((cx1 - cx0) * (cy1 - cy0));
  }

  static _CornerMarkers _detectCornerMarkers(
    Uint8List gray,
    int width,
    int height,
  ) {
    final integral = _buildIntegralImage(gray, width, height);
    final windowR = (width * 0.045).round().clamp(16, 54);

    // Generous corner ROIs so both close-up and slightly distant photos work
    final roiW = (width * 0.44).round();
    final roiH = (height * 0.42).round();

    final tlCands = _findMarkerCandidatesInRoi(
      gray,
      integral,
      width,
      height,
      0,
      0,
      roiW,
      roiH,
      windowR,
      targetCorner: const Point2D(0, 0),
    );
    final trCands = _findMarkerCandidatesInRoi(
      gray,
      integral,
      width,
      height,
      width - roiW,
      0,
      width,
      roiH,
      windowR,
      targetCorner: Point2D(width.toDouble(), 0),
    );
    final blCands = _findMarkerCandidatesInRoi(
      gray,
      integral,
      width,
      height,
      0,
      height - roiH,
      roiW,
      height,
      windowR,
      targetCorner: Point2D(0, height.toDouble()),
    );
    final brCands = _findMarkerCandidatesInRoi(
      gray,
      integral,
      width,
      height,
      width - roiW,
      height - roiH,
      width,
      height,
      windowR,
      targetCorner: Point2D(width.toDouble(), height.toDouble()),
    );

    // 1. Try to find the best geometrically consistent 4-marker quadrilateral
    final bestQuad = _selectBestQuad(
      tlCands,
      trCands,
      blCands,
      brCands,
      width,
      height,
    );
    if (bestQuad != null) {
      return bestQuad;
    }

    // 2. If 1 corner marker was obscured/missed, reconstruct it from the other 3
    //    using parallelogram geometry (and still flag allDetected = false).
    final recovered = _recoverFromThreeCorners(
      tlCands,
      trCands,
      blCands,
      brCands,
      width,
      height,
    );
    if (recovered != null) {
      return recovered;
    }

    // 3. Fallback defaults matching standard A4 margin ratio
    final fallbackX =
        width * (SheetLayout.markerInsetMm / SheetLayout.pageWidthMm);
    final fallbackY =
        height * (SheetLayout.markerInsetMm / SheetLayout.pageHeightMm);

    return _CornerMarkers(
      tl: tlCands.isNotEmpty ? tlCands.first.center : Point2D(fallbackX, fallbackY),
      tr: trCands.isNotEmpty
          ? trCands.first.center
          : Point2D(width - fallbackX, fallbackY),
      bl: blCands.isNotEmpty
          ? blCands.first.center
          : Point2D(fallbackX, height - fallbackY),
      br: brCands.isNotEmpty
          ? brCands.first.center
          : Point2D(width - fallbackX, height - fallbackY),
      allDetected: false,
    );
  }

  /// Find solid black square fiducial marker candidates inside a corner ROI
  /// using local adaptive thresholding + 4-sided white quiet-zone verification.
  static List<_MarkerCandidate> _findMarkerCandidatesInRoi(
    Uint8List gray,
    Int32List integral,
    int imgW,
    int imgH,
    int x0,
    int y0,
    int x1,
    int y1,
    int windowR, {
    required Point2D targetCorner,
  }) {
    final roiW = x1 - x0;
    final roiH = y1 - y0;
    final visited = Uint8List(roiW * roiH);
    final darkMask = Uint8List(roiW * roiH);

    // Local adaptive binarization: only pixels clearly darker than their
    // local neighborhood (and not bright light-gray) are marked dark.
    // This completely ignores dark table backgrounds and uneven shadows.
    const adaptiveDelta = 24.0;
    for (int ry = 0; ry < roiH; ry++) {
      final gy = y0 + ry;
      final wy0 = math.max(0, gy - windowR);
      final wy1 = math.min(imgH, gy + windowR + 1);
      final rowOff = ry * roiW;
      for (int rx = 0; rx < roiW; rx++) {
        final gx = x0 + rx;
        final lum = gray[gy * imgW + gx];
        if (lum >= 170) continue;
        final wx0 = math.max(0, gx - windowR);
        final wx1 = math.min(imgW, gx + windowR + 1);
        final localMean = _rectMean(integral, imgW, imgH, wx0, wy0, wx1, wy1);
        if (lum < localMean - adaptiveDelta) {
          darkMask[rowOff + rx] = 1;
        }
      }
    }

    final imgArea = imgW * imgH;
    final minArea = math.max(25, (imgArea * 0.00012).round());
    final maxArea = (imgArea * 0.022).round();
    final maxDist = math.sqrt(roiW * roiW + roiH * roiH);

    final candidates = <_MarkerCandidate>[];
    final queueX = <int>[];
    final queueY = <int>[];

    for (int ry = 1; ry < roiH - 1; ry++) {
      for (int rx = 1; rx < roiW - 1; rx++) {
        final idx = ry * roiW + rx;
        if (visited[idx] != 0 || darkMask[idx] == 0) continue;

        // BFS connected component
        visited[idx] = 1;
        queueX.clear();
        queueY.clear();
        queueX.add(rx);
        queueY.add(ry);

        int head = 0;
        int minX = rx, maxX = rx, minY = ry, maxY = ry;
        double sumX = 0, sumY = 0;
        double lumSum = 0;

        while (head < queueX.length) {
          final cx = queueX[head];
          final cy = queueY[head];
          head++;

          sumX += cx;
          sumY += cy;
          lumSum += gray[(y0 + cy) * imgW + (x0 + cx)];
          if (cx < minX) minX = cx;
          if (cx > maxX) maxX = cx;
          if (cy < minY) minY = cy;
          if (cy > maxY) maxY = cy;

          if (cx > 0) {
            final nIdx = cy * roiW + (cx - 1);
            if (visited[nIdx] == 0 && darkMask[nIdx] != 0) {
              visited[nIdx] = 1;
              queueX.add(cx - 1);
              queueY.add(cy);
            }
          }
          if (cx + 1 < roiW) {
            final nIdx = cy * roiW + (cx + 1);
            if (visited[nIdx] == 0 && darkMask[nIdx] != 0) {
              visited[nIdx] = 1;
              queueX.add(cx + 1);
              queueY.add(cy);
            }
          }
          if (cy > 0) {
            final nIdx = (cy - 1) * roiW + cx;
            if (visited[nIdx] == 0 && darkMask[nIdx] != 0) {
              visited[nIdx] = 1;
              queueX.add(cx);
              queueY.add(cy - 1);
            }
          }
          if (cy + 1 < roiH) {
            final nIdx = (cy + 1) * roiW + cx;
            if (visited[nIdx] == 0 && darkMask[nIdx] != 0) {
              visited[nIdx] = 1;
              queueX.add(cx);
              queueY.add(cy + 1);
            }
          }
        }

        final count = queueX.length;
        if (count < minArea || count > maxArea) continue;

        final gMinX = x0 + minX;
        final gMaxX = x0 + maxX;
        final gMinY = y0 + minY;
        final gMaxY = y0 + maxY;

        // Reject components touching the outer border of the photo
        if (gMinX <= 2 || gMinY <= 2 || gMaxX >= imgW - 3 || gMaxY >= imgH - 3) {
          continue;
        }

        final bw = gMaxX - gMinX + 1;
        final bh = gMaxY - gMinY + 1;
        if (bw < 6 || bh < 6) continue;

        final aspect = bw / bh;
        if (aspect < 0.55 || aspect > 1.80) continue;

        final solidity = count / (bw * bh);
        // Solid fiducial squares have solidity ~0.88-1.00 (circles are ~0.785)
        if (solidity < 0.80) continue;

        // 4-sided white quiet-zone check around the square
        final innerMean = lumSum / count;
        final pad = math.max(3, (math.max(bw, bh) * 0.30).round());
        final band = math.max(3, (math.max(bw, bh) * 0.40).round());

        final topMean = _rectMean(
          integral,
          imgW,
          imgH,
          gMinX,
          gMinY - pad - band,
          gMaxX + 1,
          gMinY - pad,
        );
        final bottomMean = _rectMean(
          integral,
          imgW,
          imgH,
          gMinX,
          gMaxY + 1 + pad,
          gMaxX + 1,
          gMaxY + 1 + pad + band,
        );
        final leftMean = _rectMean(
          integral,
          imgW,
          imgH,
          gMinX - pad - band,
          gMinY,
          gMinX - pad,
          gMaxY + 1,
        );
        final rightMean = _rectMean(
          integral,
          imgW,
          imgH,
          gMaxX + 1 + pad,
          gMinY,
          gMaxX + 1 + pad + band,
          gMaxY + 1,
        );

        final minSideMean = math.min(
          math.min(topMean, bottomMean),
          math.min(leftMean, rightMean),
        );
        final avgRingMean =
            (topMean + bottomMean + leftMean + rightMean) * 0.25;
        final contrast = avgRingMean - innerMean;

        // Every side of a true fiducial square sits on white paper margin
        if (contrast < 38.0 || (minSideMean - innerMean) < 22.0) continue;

        final centroidX = x0 + sumX / count;
        final centroidY = y0 + sumY / count;

        final squareness = 1.0 - (1.0 - aspect).abs().clamp(0.0, 1.0);
        final distToCorner = math.sqrt(
          math.pow(centroidX - targetCorner.x, 2) +
              math.pow(centroidY - targetCorner.y, 2),
        );
        final cornerBonus = 1.0 - (distToCorner / maxDist).clamp(0.0, 1.0);
        final contrastScore = (contrast / 140.0).clamp(0.0, 1.0);

        final score = solidity * 2.4 +
            squareness * 1.6 +
            contrastScore * 1.5 +
            cornerBonus * 0.8;

        candidates.add(_MarkerCandidate(
          center: Point2D(centroidX, centroidY),
          area: count.toDouble(),
          score: score,
        ));
      }
    }

    candidates.sort((a, b) => b.score.compareTo(a.score));
    return candidates.take(8).toList();
  }

  /// Evaluate combinations of corner candidates to pick the best valid A4
  /// fiducial quadrilateral.
  static _CornerMarkers? _selectBestQuad(
    List<_MarkerCandidate> tlList,
    List<_MarkerCandidate> trList,
    List<_MarkerCandidate> blList,
    List<_MarkerCandidate> brList,
    int imgW,
    int imgH,
  ) {
    if (tlList.isEmpty || trList.isEmpty || blList.isEmpty || brList.isEmpty) {
      return null;
    }

    _CornerMarkers? best;
    double bestQuadScore = -1e9;

    for (final tl in tlList) {
      for (final tr in trList) {
        if (tr.center.x <= tl.center.x + imgW * 0.25) continue;
        for (final bl in blList) {
          if (bl.center.y <= tl.center.y + imgH * 0.28) continue;
          for (final br in brList) {
            if (br.center.x <= bl.center.x + imgW * 0.25) continue;
            if (br.center.y <= tr.center.y + imgH * 0.28) continue;

            final geomScore = _scoreQuadGeometry(
              tl.center,
              tr.center,
              bl.center,
              br.center,
              imgW,
              imgH,
            );
            if (geomScore == null) continue;

            // All 4 fiducial squares have the same physical size on paper
            final areas = [tl.area, tr.area, bl.area, br.area];
            final minA = areas.reduce(math.min);
            final maxA = areas.reduce(math.max);
            final areaRatio = maxA / math.max(1.0, minA);
            if (areaRatio > 2.8) continue;

            final areaConsistency =
                1.0 - ((areaRatio - 1.0) / 1.8).clamp(0.0, 1.0);

            final totalScore = tl.score +
                tr.score +
                bl.score +
                br.score +
                geomScore * 4.0 +
                areaConsistency * 2.5;

            if (totalScore > bestQuadScore) {
              bestQuadScore = totalScore;
              best = _CornerMarkers(
                tl: tl.center,
                tr: tr.center,
                bl: bl.center,
                br: br.center,
                allDetected: true,
              );
            }
          }
        }
      }
    }

    return best;
  }

  /// If 3 corner markers are reliably found and 1 is missing, estimate the 4th
  /// via parallelogram completion and validate the resulting quadrilateral.
  static _CornerMarkers? _recoverFromThreeCorners(
    List<_MarkerCandidate> tlList,
    List<_MarkerCandidate> trList,
    List<_MarkerCandidate> blList,
    List<_MarkerCandidate> brList,
    int imgW,
    int imgH,
  ) {
    _CornerMarkers? best;
    double bestScore = -1e9;

    void tryTriple(
      _MarkerCandidate? tl,
      _MarkerCandidate? tr,
      _MarkerCandidate? bl,
      _MarkerCandidate? br,
    ) {
      Point2D pTl, pTr, pBl, pBr;
      double baseScore = 0;
      final areas = <double>[];

      if (tl == null) {
        pTr = tr!.center;
        pBl = bl!.center;
        pBr = br!.center;
        pTl = Point2D(pTr.x + pBl.x - pBr.x, pTr.y + pBl.y - pBr.y);
        baseScore = tr.score + bl.score + br.score;
        areas.addAll([tr.area, bl.area, br.area]);
      } else if (tr == null) {
        pTl = tl.center;
        pBl = bl!.center;
        pBr = br!.center;
        pTr = Point2D(pTl.x + pBr.x - pBl.x, pTl.y + pBr.y - pBl.y);
        baseScore = tl.score + bl.score + br.score;
        areas.addAll([tl.area, bl.area, br.area]);
      } else if (bl == null) {
        pTl = tl.center;
        pTr = tr.center;
        pBr = br!.center;
        pBl = Point2D(pTl.x + pBr.x - pTr.x, pTl.y + pBr.y - pTr.y);
        baseScore = tl.score + tr.score + br.score;
        areas.addAll([tl.area, tr.area, br.area]);
      } else {
        pTl = tl.center;
        pTr = tr.center;
        pBl = bl.center;
        pBr = Point2D(pTr.x + pBl.x - pTl.x, pTr.y + pBl.y - pTl.y);
        baseScore = tl.score + tr.score + bl.score;
        areas.addAll([tl.area, tr.area, bl.area]);
      }

      // Check reconstructed point lies reasonably inside image bounds
      for (final p in [pTl, pTr, pBl, pBr]) {
        if (p.x < -imgW * 0.05 ||
            p.x > imgW * 1.05 ||
            p.y < -imgH * 0.05 ||
            p.y > imgH * 1.05) {
          return;
        }
      }

      final minA = areas.reduce(math.min);
      final maxA = areas.reduce(math.max);
      if (maxA / math.max(1.0, minA) > 2.4) return;

      final geomScore = _scoreQuadGeometry(pTl, pTr, pBl, pBr, imgW, imgH);
      if (geomScore == null) return;

      final total = baseScore + geomScore * 3.5;
      if (total > bestScore) {
        bestScore = total;
        best = _CornerMarkers(
          tl: pTl,
          tr: pTr,
          bl: pBl,
          br: pBr,
          allDetected: false,
          recoveredFromThree: true,
        );
      }
    }

    // Missing BR
    for (final tl in tlList.take(4)) {
      for (final tr in trList.take(4)) {
        for (final bl in blList.take(4)) {
          tryTriple(tl, tr, bl, null);
        }
      }
    }
    // Missing BL
    for (final tl in tlList.take(4)) {
      for (final tr in trList.take(4)) {
        for (final br in brList.take(4)) {
          tryTriple(tl, tr, null, br);
        }
      }
    }
    // Missing TR
    for (final tl in tlList.take(4)) {
      for (final bl in blList.take(4)) {
        for (final br in brList.take(4)) {
          tryTriple(tl, null, bl, br);
        }
      }
    }
    // Missing TL
    for (final tr in trList.take(4)) {
      for (final bl in blList.take(4)) {
        for (final br in brList.take(4)) {
          tryTriple(null, tr, bl, br);
        }
      }
    }

    return best;
  }

  /// Validate and score the geometry of 4 fiducial corners.
  /// Returns null if the quad is invalid (non-convex, wrong aspect, too small).
  static double? _scoreQuadGeometry(
    Point2D tl,
    Point2D tr,
    Point2D bl,
    Point2D br,
    int imgW,
    int imgH,
  ) {
    final topW = _dist(tl, tr);
    final bottomW = _dist(bl, br);
    final leftH = _dist(tl, bl);
    final rightH = _dist(tr, br);

    if (topW < imgW * 0.25 || bottomW < imgW * 0.25) return null;
    if (leftH < imgH * 0.28 || rightH < imgH * 0.28) return null;

    // Perspective trapezoid consistency
    final wRatio = topW / bottomW;
    final hRatio = leftH / rightH;
    if (wRatio < 0.72 || wRatio > 1.38) return null;
    if (hRatio < 0.72 || hRatio > 1.38) return null;

    // Aspect ratio must be reasonably close to A4 fiducial frame (0.6766)
    final avgW = (topW + bottomW) * 0.5;
    final avgH = (leftH + rightH) * 0.5;
    final aspect = avgW / avgH;
    if (aspect < 0.48 || aspect > 0.90) return null;

    // Convexity check via cross products around perimeter TL -> TR -> BR -> BL
    final c1 = _cross(tl, tr, br);
    final c2 = _cross(tr, br, bl);
    final c3 = _cross(br, bl, tl);
    final c4 = _cross(bl, tl, tr);
    if (!(c1 > 0 && c2 > 0 && c3 > 0 && c4 > 0)) return null;

    // Interior corner angles must be close to 90 degrees (~68..112 deg)
    if (_absCosAngle(bl, tl, tr) > 0.38 ||
        _absCosAngle(tl, tr, br) > 0.38 ||
        _absCosAngle(tr, br, bl) > 0.38 ||
        _absCosAngle(br, bl, tl) > 0.38) {
      return null;
    }

    // Score closeness to ideal A4 fiducial aspect ratio & parallelism
    final aspectErr = (aspect - SheetLayout.frameAspectRatio).abs() /
        SheetLayout.frameAspectRatio;
    final aspectScore = (1.0 - aspectErr * 2.0).clamp(0.0, 1.0);
    final parallelScore =
        (1.0 - ((1.0 - wRatio).abs() + (1.0 - hRatio).abs())).clamp(0.0, 1.0);

    return aspectScore * 1.5 + parallelScore;
  }

  static double _dist(Point2D a, Point2D b) {
    final dx = a.x - b.x;
    final dy = a.y - b.y;
    return math.sqrt(dx * dx + dy * dy);
  }

  static double _cross(Point2D a, Point2D b, Point2D c) {
    return (b.x - a.x) * (c.y - b.y) - (b.y - a.y) * (c.x - b.x);
  }

  static double _absCosAngle(Point2D a, Point2D vertex, Point2D c) {
    final v1x = a.x - vertex.x;
    final v1y = a.y - vertex.y;
    final v2x = c.x - vertex.x;
    final v2y = c.y - vertex.y;
    final mag = math.sqrt((v1x * v1x + v1y * v1y) * (v2x * v2x + v2y * v2y));
    if (mag < 1e-6) return 1.0;
    return ((v1x * v2x + v1y * v2y) / mag).abs();
  }

  /// Warp [source] using a projective homography mapping the 4 marker corners
  /// to the rectangle [0..outWidth-1] x [0..outHeight-1].
  static img.Image _warpPerspective({
    required img.Image source,
    required Point2D tl,
    required Point2D tr,
    required Point2D bl,
    required Point2D br,
    required int outWidth,
    required int outHeight,
  }) {
    // Compute inverse homography: destination (u, v) -> source (x, y)
    final dstPts = [
      const Point2D(0, 0),
      Point2D(outWidth - 1.0, 0),
      Point2D(outWidth - 1.0, outHeight - 1.0),
      Point2D(0, outHeight - 1.0),
    ];
    final srcPts = [tl, tr, br, bl];
    final h = _computeHomography(dstPts, srcPts);

    final out = img.Image(width: outWidth, height: outHeight);
    final srcW = source.width;
    final srcH = source.height;

    for (int v = 0; v < outHeight; v++) {
      for (int u = 0; u < outWidth; u++) {
        final denom = h[6] * u + h[7] * v + 1.0;
        final sx = (h[0] * u + h[1] * v + h[2]) / denom;
        final sy = (h[3] * u + h[4] * v + h[5]) / denom;

        final x0 = sx.floor();
        final y0 = sy.floor();

        if (x0 >= 0 && x0 < srcW - 1 && y0 >= 0 && y0 < srcH - 1) {
          final fx = sx - x0;
          final fy = sy - y0;
          final p00 = source.getPixel(x0, y0);
          final p10 = source.getPixel(x0 + 1, y0);
          final p01 = source.getPixel(x0, y0 + 1);
          final p11 = source.getPixel(x0 + 1, y0 + 1);

          final r = ((1 - fx) * (1 - fy) * p00.r +
                  fx * (1 - fy) * p10.r +
                  (1 - fx) * fy * p01.r +
                  fx * fy * p11.r)
              .round();
          final g = ((1 - fx) * (1 - fy) * p00.g +
                  fx * (1 - fy) * p10.g +
                  (1 - fx) * fy * p01.g +
                  fx * fy * p11.g)
              .round();
          final b = ((1 - fx) * (1 - fy) * p00.b +
                  fx * (1 - fy) * p10.b +
                  (1 - fx) * fy * p01.b +
                  fx * fy * p11.b)
              .round();

          out.setPixelRgba(u, v, r, g, b, 255);
        } else {
          out.setPixelRgba(u, v, 255, 255, 255, 255);
        }
      }
    }

    return out;
  }

  /// Solve for 8 homography parameters [h0..h7] (with h8 = 1) mapping [from] -> [to].
  static List<double> _computeHomography(
    List<Point2D> from,
    List<Point2D> to,
  ) {
    final a = List.generate(8, (_) => List<double>.filled(9, 0.0));
    for (int i = 0; i < 4; i++) {
      final u = from[i].x;
      final v = from[i].y;
      final x = to[i].x;
      final y = to[i].y;

      final r1 = i * 2;
      a[r1][0] = u;
      a[r1][1] = v;
      a[r1][2] = 1;
      a[r1][6] = -u * x;
      a[r1][7] = -v * x;
      a[r1][8] = x;

      final r2 = i * 2 + 1;
      a[r2][3] = u;
      a[r2][4] = v;
      a[r2][5] = 1;
      a[r2][6] = -u * y;
      a[r2][7] = -v * y;
      a[r2][8] = y;
    }

    // Gaussian elimination with partial pivoting
    for (int col = 0; col < 8; col++) {
      int pivot = col;
      double maxVal = a[col][col].abs();
      for (int row = col + 1; row < 8; row++) {
        if (a[row][col].abs() > maxVal) {
          maxVal = a[row][col].abs();
          pivot = row;
        }
      }
      if (pivot != col) {
        final tmp = a[col];
        a[col] = a[pivot];
        a[pivot] = tmp;
      }

      final diag = a[col][col];
      if (diag.abs() < 1e-12) continue;

      for (int j = col; j <= 8; j++) {
        a[col][j] /= diag;
      }
      for (int row = 0; row < 8; row++) {
        if (row == col) continue;
        final factor = a[row][col];
        for (int j = col; j <= 8; j++) {
          a[row][j] -= factor * a[col][j];
        }
      }
    }

    return List<double>.generate(8, (i) => a[i][8]);
  }

  static void _drawThickCircle(
    img.Image canvas,
    int cx,
    int cy,
    int radius,
    img.Color color, {
    int thickness = 2,
  }) {
    for (int t = 0; t < thickness; t++) {
      img.drawCircle(canvas, x: cx, y: cy, radius: radius - t, color: color);
    }
  }

  // =========================================================================
  // Markerless / Custom Bubble Sheet Auto-Grid OMR Engine
  // =========================================================================

  /// Automatically detects circular bubbles (both hollow and filled) on sheets
  /// that do not have 4 corner fiducial squares, deskews tilt, reconstructs the
  /// question x choice grid, grades every bubble, and returns an annotated preview.
  static OmrScanOutput? _processMarkerlessSheet({
    required img.Image working,
    required Uint8List gray,
    required int width,
    required int height,
    required Exam exam,
    required bool choicesRightToLeft,
  }) {
    final integral = _buildIntegralImage(gray, width, height);
    final candidates = _detectCircularBubbles(gray, integral, width, height);
    if (candidates.length < exam.choiceCount * 2) {
      return null;
    }

    // 1. Keep dominant radius cluster (rejects printed letters D/C/B/A & noise)
    final filtered = _filterByDominantRadius(candidates);
    if (filtered.length < exam.choiceCount * 2) {
      return null;
    }

    final radii = filtered.map((b) => b.r).toList()..sort();
    final medianR = radii[radii.length ~/ 2];

    // 2. Estimate sheet tilt angle from horizontal neighbor bubble pairs
    final tiltAngle = _estimateTiltAngle(filtered, medianR);
    final cx0 = width * 0.5;
    final cy0 = height * 0.5;
    final cosT = math.cos(-tiltAngle);
    final sinT = math.sin(-tiltAngle);

    final deskewed = filtered.map((b) {
      final dx = b.cx - cx0;
      final dy = b.cy - cy0;
      return _DeskewedBubble(
        orig: b,
        u: dx * cosT - dy * sinT + cx0,
        v: dx * sinT + dy * cosT + cy0,
      );
    }).toList();

    // 3. Reconstruct the (questionNumber, choiceIndex) -> (u, v) grid
    final grid = _reconstructBubbleGrid(
      deskewed: deskewed,
      medianR: medianR,
      questionCount: exam.questionCount,
      choiceCount: exam.choiceCount,
      choicesRightToLeft: choicesRightToLeft,
    );
    if (grid == null || grid.isEmpty) {
      return null;
    }

    // Inverse rotation (u, v) -> original image (x, y)
    final invCos = math.cos(tiltAngle);
    final invSin = math.sin(tiltAngle);
    Point2D toOrig(double u, double v) {
      final du = u - cx0;
      final dv = v - cy0;
      return Point2D(
        du * invCos - dv * invSin + cx0,
        du * invSin + dv * invCos + cy0,
      );
    }

    final annotated = img.Image.from(working);
    final greenColor = img.ColorRgba8(22, 163, 74, 255);
    final redColor = img.ColorRgba8(220, 38, 38, 255);
    final blueColor = img.ColorRgba8(37, 99, 235, 255);
    final orangeColor = img.ColorRgba8(234, 88, 12, 255);

    final results = <QuestionResult>[];
    int correctCount = 0;
    int wrongCount = 0;
    int blankCount = 0;
    int multipleCount = 0;

    double minGridX = width.toDouble();
    double maxGridX = 0.0;
    double minGridY = height.toDouble();
    double maxGridY = 0.0;

    for (int q = 1; q <= exam.questionCount; q++) {
      final rowCells = grid[q] ?? [];
      rowCells.sort((a, b) => a.choiceIndex.compareTo(b.choiceIndex));

      final scores = <double>[];
      final origPoints = <Point2D>[];

      for (final cell in rowCells) {
        final pt = toOrig(cell.u, cell.v);
        origPoints.add(pt);
        if (pt.x < minGridX) minGridX = pt.x;
        if (pt.x > maxGridX) maxGridX = pt.x;
        if (pt.y < minGridY) minGridY = pt.y;
        if (pt.y > maxGridY) maxGridY = pt.y;

        scores.add(_measureBubbleScore(
          gray,
          width,
          height,
          pt.x,
          pt.y,
          medianR,
        ));
      }

      // Compute robust empty-bubble baseline for this question row
      final sortedScores = List<double>.from(scores)..sort();
      double rowBaseline = 0.0;
      if (sortedScores.isNotEmpty) {
        if (sortedScores.length >= 2 &&
            (sortedScores[1] - sortedScores[0]) < 0.12) {
          rowBaseline = (sortedScores[0] + sortedScores[1]) * 0.5;
        } else {
          rowBaseline = sortedScores[0];
        }
      }

      final filledIndices = <int>[];
      for (int c = 0; c < scores.length; c++) {
        if (scores[c] >= fillThreshold &&
            (scores[c] - rowBaseline) >= relativeDeltaThreshold) {
          filledIndices.add(c);
        }
      }

      int? selectedChoice;
      AnswerStatus status;
      final correctChoice = exam.answerKey[q];

      if (filledIndices.isEmpty) {
        selectedChoice = null;
        status = AnswerStatus.blank;
        blankCount++;
      } else if (filledIndices.length == 1) {
        selectedChoice = filledIndices.first;
        if (correctChoice != null && selectedChoice == correctChoice) {
          status = AnswerStatus.correct;
          correctCount++;
        } else {
          status = AnswerStatus.wrong;
          wrongCount++;
        }
      } else {
        final sortedFilled = List<int>.from(filledIndices)
          ..sort((a, b) => scores[b].compareTo(scores[a]));
        if (scores[sortedFilled[0]] - scores[sortedFilled[1]] >= 0.22) {
          selectedChoice = sortedFilled[0];
          if (correctChoice != null && selectedChoice == correctChoice) {
            status = AnswerStatus.correct;
            correctCount++;
          } else {
            status = AnswerStatus.wrong;
            wrongCount++;
          }
        } else {
          selectedChoice = null;
          status = AnswerStatus.multiple;
          multipleCount++;
        }
      }

      results.add(QuestionResult(
        questionNumber: q,
        selectedChoice: selectedChoice,
        correctChoice: correctChoice,
        status: status,
        fillRatios: scores,
      ));

      final drawR = medianR.round().clamp(6, 60);
      final thick = (medianR * 0.16).round().clamp(2, 5);
      for (int i = 0; i < rowCells.length; i++) {
        final cell = rowCells[i];
        final pt = origPoints[i];
        final px = pt.x.round();
        final py = pt.y.round();

        if (status == AnswerStatus.correct && cell.choiceIndex == selectedChoice) {
          _drawThickCircle(annotated, px, py, drawR + 3, greenColor,
              thickness: thick);
        } else if (status == AnswerStatus.wrong) {
          if (cell.choiceIndex == selectedChoice) {
            _drawThickCircle(annotated, px, py, drawR + 3, redColor,
                thickness: thick);
          }
          if (cell.choiceIndex == correctChoice) {
            _drawThickCircle(annotated, px, py, drawR + 3, blueColor,
                thickness: math.max(2, thick - 1));
          }
        } else if (status == AnswerStatus.blank) {
          if (cell.choiceIndex == correctChoice) {
            _drawThickCircle(annotated, px, py, drawR + 3, blueColor,
                thickness: math.max(2, thick - 1));
          }
        } else if (status == AnswerStatus.multiple) {
          if (filledIndices.contains(cell.choiceIndex)) {
            _drawThickCircle(annotated, px, py, drawR + 3, orangeColor,
                thickness: thick);
          }
          if (cell.choiceIndex == correctChoice) {
            _drawThickCircle(annotated, px, py, drawR + 3, blueColor,
                thickness: math.max(2, thick - 1));
          }
        }
      }
    }

    // Crop around the detected bubble grid with comfortable padding for clear review
    final padX = (medianR * 4.5).round();
    final padY = (medianR * 4.5).round();
    final cropX = (minGridX.floor() - padX).clamp(0, width - 1);
    final cropY = (minGridY.floor() - padY).clamp(0, height - 1);
    final cropX2 = (maxGridX.ceil() + padX).clamp(cropX + 1, width);
    final cropY2 = (maxGridY.ceil() + padY).clamp(cropY + 1, height);

    final preview = img.copyCrop(
      annotated,
      x: cropX,
      y: cropY,
      width: cropX2 - cropX,
      height: cropY2 - cropY,
    );

    final score = correctCount * exam.pointsPerQuestion;
    final annotatedPng = Uint8List.fromList(img.encodePng(preview));

    return OmrScanOutput(
      questionResults: results,
      score: score,
      maxScore: exam.maxScore,
      correctCount: correctCount,
      wrongCount: wrongCount,
      blankCount: blankCount,
      multipleCount: multipleCount,
      allMarkersDetected: false,
      autoGridDetected: true,
      annotatedImagePng: annotatedPng,
    );
  }

  /// Find circular bubble candidates (both hollow outlines and solid shaded circles)
  /// using local adaptive binarization, 8-connected components, and circularity tests.
  static List<_DetectedBubble> _detectCircularBubbles(
    Uint8List gray,
    Int32List integral,
    int width,
    int height,
  ) {
    final minDim = math.min(width, height);
    final windowR = (minDim * 0.085).round().clamp(14, 54);
    final darkMask = Uint8List(width * height);

    const adaptiveDelta = 18.0;
    for (int y = 0; y < height; y++) {
      final wy0 = math.max(0, y - windowR);
      final wy1 = math.min(height, y + windowR + 1);
      final rowOff = y * width;
      for (int x = 0; x < width; x++) {
        final lum = gray[rowOff + x];
        if (lum >= 212) continue;
        final wx0 = math.max(0, x - windowR);
        final wx1 = math.min(width, x + windowR + 1);
        final localMean = _rectMean(integral, width, height, wx0, wy0, wx1, wy1);
        if (lum < localMean - adaptiveDelta) {
          darkMask[rowOff + x] = 1;
        }
      }
    }

    final visited = Uint8List(width * height);
    final candidates = <_DetectedBubble>[];
    final qx = <int>[];
    final qy = <int>[];

    // Precompute 16 unit-circle directions for rim verification
    const numDirs = 16;
    final cosD = List<double>.generate(
        numDirs, (k) => math.cos(k * 2 * math.pi / numDirs));
    final sinD = List<double>.generate(
        numDirs, (k) => math.sin(k * 2 * math.pi / numDirs));

    final maxBoxDim = (minDim * 0.28).round();
    final minBoxDim = math.max(10, (minDim * 0.018).round());

    for (int y = 1; y < height - 1; y++) {
      final rowOff = y * width;
      for (int x = 1; x < width - 1; x++) {
        final startIdx = rowOff + x;
        if (visited[startIdx] != 0 || darkMask[startIdx] == 0) continue;

        visited[startIdx] = 1;
        qx.clear();
        qy.clear();
        qx.add(x);
        qy.add(y);

        int head = 0;
        int minX = x, maxX = x, minY = y, maxY = y;

        while (head < qx.length) {
          final cx = qx[head];
          final cy = qy[head];
          head++;

          if (cx < minX) minX = cx;
          if (cx > maxX) maxX = cx;
          if (cy < minY) minY = cy;
          if (cy > maxY) maxY = cy;

          // 8-connected neighbors so thin hollow circle rings never break
          for (int dy = -1; dy <= 1; dy++) {
            final ny = cy + dy;
            if (ny < 0 || ny >= height) continue;
            final nRow = ny * width;
            for (int dx = -1; dx <= 1; dx++) {
              if (dx == 0 && dy == 0) continue;
              final nx = cx + dx;
              if (nx < 0 || nx >= width) continue;
              final nIdx = nRow + nx;
              if (visited[nIdx] == 0 && darkMask[nIdx] != 0) {
                visited[nIdx] = 1;
                qx.add(nx);
                qy.add(ny);
              }
            }
          }
        }

        final count = qx.length;
        if (minX <= 1 || minY <= 1 || maxX >= width - 2 || maxY >= height - 2) {
          continue;
        }

        final bw = maxX - minX + 1;
        final bh = maxY - minY + 1;
        if (bw < minBoxDim || bh < minBoxDim || bw > maxBoxDim || bh > maxBoxDim) {
          continue;
        }

        final aspect = bw / bh;
        if (aspect < 0.68 || aspect > 1.45) continue;

        final solidity = count / (bw * bh);
        if (solidity < 0.12 || solidity > 0.94) continue;

        final cx = (minX + maxX) * 0.5;
        final cy = (minY + maxY) * 0.5;
        final r = (bw + bh) * 0.25;

        // Verify circular rim coverage across 16 angular directions
        int rimHits = 0;
        for (int k = 0; k < numDirs; k++) {
          bool hit = false;
          for (final scale in const [0.84, 0.94, 1.04]) {
            final sx = (cx + r * scale * cosD[k]).round();
            final sy = (cy + r * scale * sinD[k]).round();
            if (sx >= 1 && sx < width - 1 && sy >= 1 && sy < height - 1) {
              if (darkMask[sy * width + sx] != 0 ||
                  darkMask[sy * width + sx - 1] != 0 ||
                  darkMask[sy * width + sx + 1] != 0 ||
                  darkMask[(sy - 1) * width + sx] != 0 ||
                  darkMask[(sy + 1) * width + sx] != 0) {
                hit = true;
                break;
              }
            }
          }
          if (hit) rimHits++;
        }
        if (rimHits < 12) continue;

        // Verify outer bounding-box corners are bright (separates circles from squares)
        int clearCorners = 0;
        final cornerOffset = r * 0.96;
        for (final sx in [cx - cornerOffset, cx + cornerOffset]) {
          for (final sy in [cy - cornerOffset, cy + cornerOffset]) {
            final ix = sx.round().clamp(0, width - 1);
            final iy = sy.round().clamp(0, height - 1);
            if (darkMask[iy * width + ix] == 0) {
              clearCorners++;
            }
          }
        }
        if (clearCorners < 3) continue;

        candidates.add(_DetectedBubble(
          cx: cx,
          cy: cy,
          r: r,
          solidity: solidity,
          rimHits: rimHits,
        ));
      }
    }

    return candidates;
  }

  /// Select the dominant bubble-radius cluster and remove overlapping duplicates.
  static List<_DetectedBubble> _filterByDominantRadius(
    List<_DetectedBubble> candidates,
  ) {
    if (candidates.isEmpty) return [];

    double bestR = candidates.first.r;
    double bestScore = -1;

    for (final c in candidates) {
      int count = 0;
      for (final other in candidates) {
        if (other.r >= c.r * 0.76 && other.r <= c.r * 1.28) {
          count++;
        }
      }
      // Slight tie-breaker favoring larger radius (bubbles > printed letters)
      final score = count + c.r * 0.001;
      if (score > bestScore) {
        bestScore = score;
        bestR = c.r;
      }
    }

    final clustered = candidates
        .where((b) => b.r >= bestR * 0.74 && b.r <= bestR * 1.30)
        .toList();

    // Sort by quality (rimHits desc, closeness to bestR) before deduplicating
    clustered.sort((a, b) {
      final rimCmp = b.rimHits.compareTo(a.rimHits);
      if (rimCmp != 0) return rimCmp;
      return (a.r - bestR).abs().compareTo((b.r - bestR).abs());
    });

    final deduped = <_DetectedBubble>[];
    final minDist2 = (bestR * 1.25) * (bestR * 1.25);
    for (final b in clustered) {
      bool overlap = false;
      for (final kept in deduped) {
        final dx = b.cx - kept.cx;
        final dy = b.cy - kept.cy;
        if (dx * dx + dy * dy < minDist2) {
          overlap = true;
          break;
        }
      }
      if (!overlap) deduped.add(b);
    }

    return deduped;
  }

  /// Estimate sheet rotation/tilt angle in radians from horizontal neighbor pairs.
  static double _estimateTiltAngle(
    List<_DetectedBubble> bubbles,
    double medianR,
  ) {
    final angles = <double>[];
    final minDist = medianR * 1.6;
    final maxDist = medianR * 7.5;

    for (int i = 0; i < bubbles.length; i++) {
      for (int j = i + 1; j < bubbles.length; j++) {
        double dx = bubbles[j].cx - bubbles[i].cx;
        double dy = bubbles[j].cy - bubbles[i].cy;
        if (dx < 0) {
          dx = -dx;
          dy = -dy;
        }
        final dist = math.sqrt(dx * dx + dy * dy);
        if (dist < minDist || dist > maxDist) continue;
        if (dy.abs() < dx * 0.45) {
          angles.add(math.atan2(dy, dx));
        }
      }
    }

    if (angles.length < 3) return 0.0;
    angles.sort();
    return angles[angles.length ~/ 2];
  }

  /// Reconstruct question-by-choice grid coordinates in deskewed (u, v) space.
  static Map<int, List<_GridCell>>? _reconstructBubbleGrid({
    required List<_DeskewedBubble> deskewed,
    required double medianR,
    required int questionCount,
    required int choiceCount,
    required bool choicesRightToLeft,
  }) {
    if (deskewed.length < choiceCount * 2) return null;

    // Group bubbles into horizontal rows by V coordinate
    final byV = List<_DeskewedBubble>.from(deskewed)
      ..sort((a, b) => a.v.compareTo(b.v));

    final rawRows = <List<_DeskewedBubble>>[];
    for (final b in byV) {
      if (rawRows.isEmpty) {
        rawRows.add([b]);
      } else {
        final lastRow = rawRows.last;
        final meanV = lastRow.fold<double>(0, (s, e) => s + e.v) / lastRow.length;
        if ((b.v - meanV).abs() <= medianR * 1.25) {
          lastRow.add(b);
        } else {
          rawRows.add([b]);
        }
      }
    }

    final minBubblesPerRow = math.max(2, (choiceCount * 0.5).floor());
    final validRows = rawRows.where((r) => r.length >= minBubblesPerRow).toList();
    if (validRows.length < 2) return null;

    for (final row in validRows) {
      row.sort((a, b) => a.u.compareTo(b.u));
    }

    // Determine whether this is a single-column or multi-column sheet
    final rowLengths = validRows.map((r) => r.length).toList()..sort();
    final medRowLen = rowLengths[rowLengths.length ~/ 2];
    final detectedColBlocks =
        math.max(1, (medRowLen / choiceCount).round()).clamp(1, 3);

    // Split into column blocks if multi-column
    final blocks = <List<_DeskewedBubble>>[];
    if (detectedColBlocks == 1) {
      blocks.add(validRows.expand((r) => r).toList());
    } else {
      // Find largest horizontal gaps between sorted U coordinates
      final allU = validRows.expand((r) => r).map((b) => b.u).toList()..sort();
      final gaps = <(double gap, double splitU)>[];
      for (int i = 1; i < allU.length; i++) {
        final g = allU[i] - allU[i - 1];
        if (g > medianR * 2.5) {
          gaps.add((g, (allU[i] + allU[i - 1]) * 0.5));
        }
      }
      gaps.sort((a, b) => b.$1.compareTo(a.$1));
      final splits = gaps.take(detectedColBlocks - 1).map((e) => e.$2).toList()
        ..sort();

      final allBubbles = validRows.expand((r) => r).toList();
      for (int blk = 0; blk < detectedColBlocks; blk++) {
        final low = blk == 0 ? double.negativeInfinity : splits[blk - 1];
        final high =
            blk == detectedColBlocks - 1 ? double.infinity : splits[blk];
        final inBlk =
            allBubbles.where((b) => b.u > low && b.u <= high).toList();
        if (inBlk.isNotEmpty) blocks.add(inBlk);
      }
    }

    if (blocks.isEmpty) return null;

    final grid = <int, List<_GridCell>>{};
    final rowsPerBlock = (questionCount / blocks.length).ceil();
    int nextQuestion = 1;

    for (int blkIdx = 0; blkIdx < blocks.length; blkIdx++) {
      final remainingQ = questionCount - nextQuestion + 1;
      if (remainingQ <= 0) break;
      final expectedRows = math.min(rowsPerBlock, remainingQ);

      final blockGrid = _fitSingleBlockGrid(
        bubbles: blocks[blkIdx],
        medianR: medianR,
        expectedRows: expectedRows,
        choiceCount: choiceCount,
        choicesRightToLeft: choicesRightToLeft,
        startQuestion: nextQuestion,
      );
      if (blockGrid == null) return null;
      grid.addAll(blockGrid);
      nextQuestion += expectedRows;
    }

    return grid.length == questionCount ? grid : null;
  }

  /// Fit an exact [expectedRows] x [choiceCount] grid for one column block of bubbles.
  static Map<int, List<_GridCell>>? _fitSingleBlockGrid({
    required List<_DeskewedBubble> bubbles,
    required double medianR,
    required int expectedRows,
    required int choiceCount,
    required bool choicesRightToLeft,
    required int startQuestion,
  }) {
    final byV = List<_DeskewedBubble>.from(bubbles)
      ..sort((a, b) => a.v.compareTo(b.v));

    final rows = <List<_DeskewedBubble>>[];
    for (final b in byV) {
      if (rows.isEmpty) {
        rows.add([b]);
      } else {
        final meanV =
            rows.last.fold<double>(0, (s, e) => s + e.v) / rows.last.length;
        if ((b.v - meanV).abs() <= medianR * 1.25) {
          rows.last.add(b);
        } else {
          rows.add([b]);
        }
      }
    }

    final validRows = rows.where((r) => r.length >= 2).toList();
    if (validRows.isEmpty) return null;
    for (final r in validRows) {
      r.sort((a, b) => a.u.compareTo(b.u));
    }

    // 1. Estimate the [choiceCount] column U positions
    final fullRows = validRows.where((r) => r.length == choiceCount).toList();
    final colU = List<double>.filled(choiceCount, 0.0);

    if (fullRows.isNotEmpty) {
      for (int c = 0; c < choiceCount; c++) {
        final us = fullRows.map((r) => r[c].u).toList()..sort();
        colU[c] = us[us.length ~/ 2];
      }
    } else {
      // Fallback: estimate column step from consecutive horizontal gaps
      final dUs = <double>[];
      for (final r in validRows) {
        for (int i = 1; i < r.length; i++) {
          final du = r[i].u - r[i - 1].u;
          if (du >= medianR * 1.5 && du <= medianR * 6.0) {
            dUs.add(du);
          }
        }
      }
      if (dUs.isEmpty) return null;
      dUs.sort();
      final stepU = dUs[dUs.length ~/ 2];
      final minUs = validRows.map((r) => r.first.u).toList()..sort();
      final baseU = minUs[minUs.length ~/ 2];
      for (int c = 0; c < choiceCount; c++) {
        colU[c] = baseU + c * stepU;
      }
    }

    // 2. Estimate the [expectedRows] row V positions
    final detectedRowVs = validRows
        .map((r) => r.fold<double>(0, (s, e) => s + e.v) / r.length)
        .toList();

    List<double> rowVs;
    if (detectedRowVs.length == expectedRows) {
      rowVs = detectedRowVs;
    } else if (detectedRowVs.length > expectedRows) {
      // Pick the contiguous window of [expectedRows] with most detected bubbles
      int bestStart = 0;
      double bestWinScore = -1e9;
      for (int start = 0; start <= detectedRowVs.length - expectedRows; start++) {
        int bubbleSum = 0;
        for (int i = 0; i < expectedRows; i++) {
          bubbleSum += math.min(choiceCount, validRows[start + i].length);
        }
        final gaps = <double>[];
        for (int i = 1; i < expectedRows; i++) {
          gaps.add(detectedRowVs[start + i] - detectedRowVs[start + i - 1]);
        }
        final meanGap =
            gaps.isEmpty ? 1.0 : gaps.reduce((a, b) => a + b) / gaps.length;
        double varSum = 0;
        for (final g in gaps) {
          varSum += (g - meanGap).abs();
        }
        final regularity =
            gaps.isEmpty ? 0.0 : varSum / (gaps.length * math.max(1.0, meanGap));
        final winScore = bubbleSum - regularity * 10.0;
        if (winScore > bestWinScore) {
          bestWinScore = winScore;
          bestStart = start;
        }
      }
      rowVs = detectedRowVs.sublist(bestStart, bestStart + expectedRows);
    } else {
      // Fewer rows detected than expected: interpolate missing rows via median row step
      final dVs = <double>[];
      for (int i = 1; i < detectedRowVs.length; i++) {
        final dv = detectedRowVs[i] - detectedRowVs[i - 1];
        if (dv >= medianR * 1.5 && dv <= medianR * 12.0) {
          dVs.add(dv);
        }
      }
      if (dVs.isEmpty) return null;
      dVs.sort();
      final stepV = dVs[dVs.length ~/ 2];

      final slotToV = <int, double>{};
      final firstV = detectedRowVs.first;
      for (final rv in detectedRowVs) {
        final slot = ((rv - firstV) / stepV).round();
        if (slot >= 0 && slot < expectedRows) {
          slotToV[slot] = rv;
        }
      }
      rowVs = List<double>.generate(
        expectedRows,
        (i) => slotToV[i] ?? (firstV + i * stepV),
      );
    }

    // 3. Build grid cells, snapping each cell to its actual detected bubble if nearby
    final snapDist2 = (medianR * 0.75) * (medianR * 0.75);
    final result = <int, List<_GridCell>>{};

    for (int r = 0; r < expectedRows; r++) {
      final qNum = startQuestion + r;
      final cells = <_GridCell>[];
      for (int colIdx = 0; colIdx < choiceCount; colIdx++) {
        double targetU = colU[colIdx];
        double targetV = rowVs[r];

        // Snap to actual detected bubble center if one exists right here
        double bestD2 = snapDist2;
        for (final b in bubbles) {
          final du = b.u - targetU;
          final dv = b.v - targetV;
          final d2 = du * du + dv * dv;
          if (d2 < bestD2) {
            bestD2 = d2;
            targetU = b.u;
            targetV = b.v;
          }
        }

        final choiceIndex =
            choicesRightToLeft ? (choiceCount - 1 - colIdx) : colIdx;
        cells.add(_GridCell(
          questionNumber: qNum,
          choiceIndex: choiceIndex,
          u: targetU,
          v: targetV,
        ));
      }
      result[qNum] = cells;
    }

    return result;
  }
}

class _DetectedBubble {
  final double cx;
  final double cy;
  final double r;
  final double solidity;
  final int rimHits;

  const _DetectedBubble({
    required this.cx,
    required this.cy,
    required this.r,
    required this.solidity,
    required this.rimHits,
  });
}

class _DeskewedBubble {
  final _DetectedBubble orig;
  final double u;
  final double v;

  const _DeskewedBubble({
    required this.orig,
    required this.u,
    required this.v,
  });
}

class _GridCell {
  final int questionNumber;
  final int choiceIndex;
  final double u;
  final double v;

  const _GridCell({
    required this.questionNumber,
    required this.choiceIndex,
    required this.u,
    required this.v,
  });
}

class _MarkerCandidate {
  final Point2D center;
  final double area;
  final double score;

  const _MarkerCandidate({
    required this.center,
    required this.area,
    required this.score,
  });
}

class _CornerMarkers {
  final Point2D tl;
  final Point2D tr;
  final Point2D bl;
  final Point2D br;
  final bool allDetected;
  final bool recoveredFromThree;

  const _CornerMarkers({
    required this.tl,
    required this.tr,
    required this.bl,
    required this.br,
    required this.allDetected,
    this.recoveredFromThree = false,
  });
}
