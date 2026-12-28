import 'dart:async';
import 'desktop_scanner_service.dart';

bool get isDesktopPlatform => false;
bool get isWindowsPlatform => false;

Future<List<ScannerDeviceInfo>> listWindowsScanners() async => const [];

Future<ScannedSheetItem?> scanWithWindowsDialog() async {
  throw UnsupportedError('المسح المباشر من السكانر غير متاح داخل المتصفح.');
}

Future<List<ScannedSheetItem>> scanBatchFromWindowsAdf({
  String? deviceId,
}) async {
  throw UnsupportedError('المسح التلقائي ADF غير متاح داخل المتصفح.');
}

Future<StreamSubscription<String>?> watchDirectoryForFiles(
  String dirPath, {
  required void Function(String filePath) onNewFile,
}) async =>
    null;

Future<List<ScannedSheetItem>> loadSheetsFromLocalPath(String filePath) async =>
    const [];
