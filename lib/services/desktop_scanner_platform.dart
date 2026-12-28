import 'dart:async';
import 'desktop_scanner_service.dart';
import 'desktop_scanner_platform_web.dart'
    if (dart.library.io) 'desktop_scanner_platform_io.dart' as impl;

bool get isDesktopPlatform => impl.isDesktopPlatform;
bool get isWindowsPlatform => impl.isWindowsPlatform;

Future<List<ScannerDeviceInfo>> listWindowsScanners() =>
    impl.listWindowsScanners();

Future<ScannedSheetItem?> scanWithWindowsDialog() =>
    impl.scanWithWindowsDialog();

Future<List<ScannedSheetItem>> scanBatchFromWindowsAdf({String? deviceId}) =>
    impl.scanBatchFromWindowsAdf(deviceId: deviceId);

Future<StreamSubscription<String>?> watchDirectoryForFiles(
  String dirPath, {
  required void Function(String filePath) onNewFile,
}) =>
    impl.watchDirectoryForFiles(dirPath, onNewFile: onNewFile);

Future<List<ScannedSheetItem>> loadSheetsFromLocalPath(String filePath) =>
    impl.loadSheetsFromLocalPath(filePath);
