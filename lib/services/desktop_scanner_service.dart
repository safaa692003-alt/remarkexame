import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:printing/printing.dart';
import 'desktop_scanner_platform.dart' as platform;

class ScannerDeviceInfo {
  final String id;
  final String name;

  const ScannerDeviceInfo({
    required this.id,
    required this.name,
  });
}

class ScannedSheetItem {
  final String label;
  final Uint8List bytes;

  const ScannedSheetItem({
    required this.label,
    required this.bytes,
  });
}

/// Handles desktop & web sheet acquisition:
/// - Windows WIA scanner discovery and single/ADF scanning
/// - Multi-page PDF rasterization into OMR-ready PNG images
/// - Watch folder support on desktop platforms
class DesktopScannerService {
  static const List<String> supportedImageExtensions = [
    'png',
    'jpg',
    'jpeg',
    'bmp',
    'webp',
    'tif',
    'tiff',
  ];

  static const List<String> supportedWatchExtensions = [
    ...supportedImageExtensions,
    'pdf',
  ];

  static bool get isDesktop => !kIsWeb && platform.isDesktopPlatform;

  static bool get isWindows => !kIsWeb && platform.isWindowsPlatform;

  /// True on Desktop or Web where the image/PDF/scanner hub should be used.
  static bool get useDesktopOrWebHub => kIsWeb || isDesktop;

  static Future<List<ScannerDeviceInfo>> listWindowsScanners() =>
      platform.listWindowsScanners();

  static Future<ScannedSheetItem?> scanWithWindowsDialog() =>
      platform.scanWithWindowsDialog();

  static Future<List<ScannedSheetItem>> scanBatchFromWindowsAdf({
    String? deviceId,
  }) =>
      platform.scanBatchFromWindowsAdf(deviceId: deviceId);

  static Future<StreamSubscription<String>?> watchDirectoryForFiles(
    String dirPath, {
    required void Function(String filePath) onNewFile,
  }) =>
      platform.watchDirectoryForFiles(dirPath, onNewFile: onNewFile);

  static Future<List<ScannedSheetItem>> loadSheetsFromLocalPath(
    String filePath,
  ) =>
      platform.loadSheetsFromLocalPath(filePath);

  /// Converts every page of a scanned PDF file into a PNG image for OMR grading.
  static Future<List<ScannedSheetItem>> extractImagesFromPdf(
    Uint8List pdfBytes, {
    required String sourceName,
    double dpi = 200,
  }) async {
    final items = <ScannedSheetItem>[];
    final cleanName = p.basenameWithoutExtension(sourceName);
    int pageNum = 1;

    await for (final page in Printing.raster(pdfBytes, dpi: dpi)) {
      final pngBytes = await page.toPng();
      items.add(
        ScannedSheetItem(
          label: '$cleanName - صفحة $pageNum',
          bytes: pngBytes,
        ),
      );
      pageNum++;
    }
    return items;
  }

  static bool isSupportedWatchFile(String filePath) {
    final ext = p.extension(filePath).replaceFirst('.', '').toLowerCase();
    return supportedWatchExtensions.contains(ext);
  }
}
