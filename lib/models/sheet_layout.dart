/// Shared geometric specification for the printable A4 OMR answer sheet
/// and the camera OMR vision processor.
///
/// All bubble coordinates are normalized in [0.0, 1.0] relative to the
/// rectangle formed by the CENTERS of the 4 corner black fiducial squares:
///   (0, 0) = Top-Left marker center
///   (1, 0) = Top-Right marker center
///   (0, 1) = Bottom-Left marker center
///   (1, 1) = Bottom-Right marker center
///
/// Because both the PDF generator and the OMR processor read coordinates
/// from this single class, perspective-warped photos always align with the
/// exact bubble centers regardless of camera angle or distance.
class BubblePosition {
  final int questionNumber; // 1-based
  final int choiceIndex; // 0-based
  final double nx; // Normalized X in [0, 1] inside fiducial frame
  final double ny; // Normalized Y in [0, 1] inside fiducial frame
  final double nRadius; // Normalized radius relative to fiducial frame width

  const BubblePosition({
    required this.questionNumber,
    required this.choiceIndex,
    required this.nx,
    required this.ny,
    required this.nRadius,
  });
}

class SheetLayout {
  /// A4 dimensions in millimeters
  static const double pageWidthMm = 210.0;
  static const double pageHeightMm = 297.0;

  /// Distance from page edge to center of each corner fiducial square (mm)
  static const double markerInsetMm = 14.0;

  /// Side length of each solid black corner fiducial square (mm)
  static const double markerSizeMm = 8.0;

  /// Width & height of the fiducial coordinate frame (distance between centers)
  static const double frameWidthMm = pageWidthMm - 2 * markerInsetMm; // 182 mm
  static const double frameHeightMm = pageHeightMm - 2 * markerInsetMm; // 269 mm

  /// Aspect ratio of the rectified fiducial frame (width / height)
  static const double frameAspectRatio = frameWidthMm / frameHeightMm;

  /// Canonical rectified image dimensions used by OmrProcessor
  static const int rectifiedWidth = 800;
  static const int rectifiedHeight = 1182; // ~ 800 / frameAspectRatio

  final int questionCount;
  final int choiceCount;

  const SheetLayout({
    required this.questionCount,
    required this.choiceCount,
  });

  /// Number of columns of questions on the answer sheet
  int get columnCount {
    if (questionCount <= 20) return 1;
    if (questionCount <= 40) return 2;
    return 3;
  }

  /// Max rows per column
  int get rowsPerColumn => (questionCount / columnCount).ceil();

  /// Top of the answer grid inside the fiducial frame (normalized Y)
  /// Leaves room for the exam header + student info box at the top.
  double get gridTopNy => 0.22;

  /// Bottom of the answer grid inside the fiducial frame (normalized Y)
  double get gridBottomNy => 0.94;

  /// Left & right padding inside the fiducial frame (normalized X)
  double get gridLeftNx => 0.05;
  double get gridRightNx => 0.95;

  /// Compute exact normalized bubble positions for all questions and choices.
  /// Choices are laid out left-to-right (0..choiceCount-1) inside each column
  /// so the OMR geometry is deterministic and unambiguous.
  List<BubblePosition> computeBubbles() {
    final bubbles = <BubblePosition>[];
    final cols = columnCount;
    final rows = rowsPerColumn;

    final usableWidth = gridRightNx - gridLeftNx;
    final usableHeight = gridBottomNy - gridTopNy;

    final colGap = cols > 1 ? 0.04 : 0.0;
    final colWidth = (usableWidth - colGap * (cols - 1)) / cols;

    // Reserve space at left of each column for the question number label
    final labelWidth = colWidth * (cols == 1 ? 0.16 : 0.22);
    final choicesAreaWidth = colWidth - labelWidth;
    final choiceStep = choicesAreaWidth / choiceCount;

    final rowStep = usableHeight / rows;

    // Bubble radius fits comfortably within both row height and choice spacing
    final maxRadiusByX = choiceStep * 0.34;
    final maxRadiusByY = (rowStep * (frameHeightMm / frameWidthMm)) * 0.34;
    final nRadius =
        (maxRadiusByX < maxRadiusByY ? maxRadiusByX : maxRadiusByY)
            .clamp(0.011, 0.022);

    for (int q = 1; q <= questionCount; q++) {
      final col = (q - 1) ~/ rows;
      final row = (q - 1) % rows;

      final colStartX = gridLeftNx + col * (colWidth + colGap);
      final ny = gridTopNy + (row + 0.5) * rowStep;

      for (int c = 0; c < choiceCount; c++) {
        final nx = colStartX + labelWidth + (c + 0.5) * choiceStep;
        bubbles.add(BubblePosition(
          questionNumber: q,
          choiceIndex: c,
          nx: nx,
          ny: ny,
          nRadius: nRadius,
        ));
      }
    }

    return bubbles;
  }

  /// Helper to convert normalized fiducial coordinate X to millimeters on A4 page
  static double nxToPageMm(double nx) => markerInsetMm + nx * frameWidthMm;

  /// Helper to convert normalized fiducial coordinate Y to millimeters on A4 page
  static double nyToPageMm(double ny) => markerInsetMm + ny * frameHeightMm;

  /// Helper to convert normalized radius to millimeters on A4 page
  static double nRadiusToMm(double nRadius) => nRadius * frameWidthMm;
}
