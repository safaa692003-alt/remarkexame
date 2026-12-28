import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'desktop_scanner_service.dart';

bool get isDesktopPlatform =>
    Platform.isWindows || Platform.isMacOS || Platform.isLinux;

bool get isWindowsPlatform => Platform.isWindows;

Future<List<ScannerDeviceInfo>> listWindowsScanners() async {
  if (!Platform.isWindows) return const [];

  const script = r'''
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
try {
  $dm = New-Object -ComObject WIA.DeviceManager
  $list = @()
  foreach ($d in $dm.DeviceInfos) {
    if ($d.Type -eq 1) {
      $name = ""
      try { $name = $d.Properties("Name").Value } catch { $name = "Scanner" }
      $list += [PSCustomObject]@{ id = $d.DeviceID; name = $name }
    }
  }
  if ($list.Count -eq 0) {
    Write-Output "[]"
  } else {
    $list | ConvertTo-Json -Compress
  }
} catch {
  Write-Output "[]"
}
''';

  try {
    final result = await Process.run(
      'powershell',
      ['-NoProfile', '-NonInteractive', '-STA', '-Command', script],
      stdoutEncoding: utf8,
      stderrEncoding: utf8,
    );
    if (result.exitCode != 0) return const [];
    final out = (result.stdout as String).trim();
    if (out.isEmpty || out == '[]') return const [];

    final decoded = jsonDecode(out);
    if (decoded is List) {
      return decoded
          .whereType<Map<String, dynamic>>()
          .map((m) => ScannerDeviceInfo(
                id: (m['id'] ?? '').toString(),
                name: (m['name'] ?? 'ماسح ضوئي').toString(),
              ))
          .where((d) => d.id.isNotEmpty)
          .toList();
    }
    if (decoded is Map<String, dynamic>) {
      final id = (decoded['id'] ?? '').toString();
      if (id.isNotEmpty) {
        return [
          ScannerDeviceInfo(
            id: id,
            name: (decoded['name'] ?? 'ماسح ضوئي').toString(),
          ),
        ];
      }
    }
    return const [];
  } catch (_) {
    return const [];
  }
}

Future<ScannedSheetItem?> scanWithWindowsDialog() async {
  if (!Platform.isWindows) {
    throw UnsupportedError('المسح المباشر عبر WIA متاح على نظام Windows فقط.');
  }

  final tempDir = await getTemporaryDirectory();
  final scanDir = Directory(p.join(tempDir.path, 'wia_scans'));
  if (!await scanDir.exists()) {
    await scanDir.create(recursive: true);
  }

  final stamp = DateTime.now().millisecondsSinceEpoch;
  final basePath = p.join(scanDir.path, 'scan_$stamp');
  final escapedBase = basePath.replaceAll("'", "''");

  final script = '''
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
\$ErrorActionPreference = 'Stop'
try {
  \$dialog = New-Object -ComObject WIA.CommonDialog
  \$image = \$dialog.ShowAcquireImage(1)
  if (\$null -eq \$image) {
    Write-Output "CANCELLED"
    exit 0
  }
  \$ext = \$image.FileExtension
  if ([string]::IsNullOrWhiteSpace(\$ext)) { \$ext = "bmp" }
  \$outFile = '$escapedBase.' + \$ext
  if (Test-Path \$outFile) { Remove-Item -Force \$outFile }
  \$image.SaveFile(\$outFile)
  Write-Output "FILE:\$outFile"
} catch {
  \$msg = \$_.Exception.Message
  if (\$msg -match '0x80210015' -or \$msg -match 'No WIA device') {
    Write-Error "NO_SCANNER"
  } else {
    Write-Error \$msg
  }
  exit 1
}
''';

  final result = await Process.run(
    'powershell',
    ['-NoProfile', '-STA', '-Command', script],
    stdoutEncoding: utf8,
    stderrEncoding: utf8,
  );

  final stdoutStr = (result.stdout as String).trim();
  final stderrStr = (result.stderr as String).trim();

  if (result.exitCode != 0) {
    if (stderrStr.contains('NO_SCANNER')) {
      throw Exception(
        'لم يتم العثور على ماسح ضوئي متصل. تأكد من توصيل السكانر وتشغيله وتثبيت تعريفه.',
      );
    }
    throw Exception('تعذر المسح من الماسح الضوئي: $stderrStr');
  }

  if (stdoutStr == 'CANCELLED' || stdoutStr.isEmpty) {
    return null;
  }

  final line = stdoutStr
      .split('\n')
      .map((e) => e.trim())
      .firstWhere((e) => e.startsWith('FILE:'), orElse: () => '');
  if (line.isEmpty) return null;

  final filePath = line.substring('FILE:'.length).trim();
  final file = File(filePath);
  if (!await file.exists()) {
    throw Exception('لم يتم العثور على ملف الصورة الممسوحة.');
  }

  final bytes = await file.readAsBytes();
  try {
    await file.delete();
  } catch (_) {}

  return ScannedSheetItem(
    label: 'ماسح ضوئي $stamp',
    bytes: bytes,
  );
}

Future<List<ScannedSheetItem>> scanBatchFromWindowsAdf({
  String? deviceId,
}) async {
  if (!Platform.isWindows) {
    throw UnsupportedError('المسح التلقائي ADF متاح على نظام Windows فقط.');
  }

  final tempDir = await getTemporaryDirectory();
  final batchDir = Directory(
    p.join(
      tempDir.path,
      'wia_batch_${DateTime.now().millisecondsSinceEpoch}',
    ),
  );
  await batchDir.create(recursive: true);

  final escapedDir = batchDir.path.replaceAll("'", "''");
  final escapedDevId = (deviceId ?? '').replaceAll("'", "''");

  final script = '''
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
\$ErrorActionPreference = 'Stop'
try {
  \$dm = New-Object -ComObject WIA.DeviceManager
  \$targetInfo = \$null
  foreach (\$d in \$dm.DeviceInfos) {
    if (\$d.Type -eq 1) {
      if ([string]::IsNullOrEmpty('$escapedDevId') -or \$d.DeviceID -eq '$escapedDevId') {
        \$targetInfo = \$d
        break
      }
    }
  }
  if (\$null -eq \$targetInfo) {
    Write-Error "NO_SCANNER"
    exit 1
  }

  \$device = \$targetInfo.Connect()
  try { \$device.Properties("3088").Value = 1 } catch {}
  try { \$device.Properties("3096").Value = 0 } catch {}

  \$item = \$device.Items.Item(1)
  try { \$item.Properties("6147").Value = 200 } catch {}
  try { \$item.Properties("6148").Value = 200 } catch {}

  \$page = 0
  while (\$page -lt 300) {
    try {
      \$img = \$item.Transfer()
      if (\$null -eq \$img) { break }
      \$page++
      \$ext = \$img.FileExtension
      if ([string]::IsNullOrWhiteSpace(\$ext)) { \$ext = "bmp" }
      \$outFile = Join-Path '$escapedDir' ("page_{0:D4}.{1}" -f \$page, \$ext)
      \$img.SaveFile(\$outFile)
      Write-Output "FILE:\$outFile"
    } catch {
      \$msg = \$_.Exception.Message
      if (\$page -gt 0 -and (\$msg -match '0x80210003' -or \$msg -match 'paper empty' -or \$msg -match 'No more')) {
        break
      }
      if (\$page -gt 0) {
        break
      }
      throw
    }
  }
} catch {
  \$msg = \$_.Exception.Message
  if (\$msg -match 'NO_SCANNER') {
    Write-Error "NO_SCANNER"
  } else {
    Write-Error \$msg
  }
  exit 1
}
''';

  try {
    final result = await Process.run(
      'powershell',
      ['-NoProfile', '-STA', '-Command', script],
      stdoutEncoding: utf8,
      stderrEncoding: utf8,
    );

    final stdoutStr = (result.stdout as String).trim();
    final stderrStr = (result.stderr as String).trim();

    if (result.exitCode != 0 && !stdoutStr.contains('FILE:')) {
      if (stderrStr.contains('NO_SCANNER')) {
        throw Exception(
          'لم يتم العثور على ماسح ضوئي متصل. تأكد من توصيل السكانر وتشغيله.',
        );
      }
      throw Exception(
        'تعذر المسح التلقائي من الملقّم (ADF). جرب "مسح عبر نافذة السكانر".\n($stderrStr)',
      );
    }

    final items = <ScannedSheetItem>[];
    final lines = stdoutStr
        .split('\n')
        .map((e) => e.trim())
        .where((e) => e.startsWith('FILE:'));

    int idx = 1;
    for (final line in lines) {
      final filePath = line.substring('FILE:'.length).trim();
      final file = File(filePath);
      if (await file.exists()) {
        final bytes = await file.readAsBytes();
        items.add(
          ScannedSheetItem(
            label: 'ورقة ممسوحة $idx',
            bytes: bytes,
          ),
        );
        idx++;
      }
    }
    return items;
  } finally {
    try {
      if (await batchDir.exists()) {
        await batchDir.delete(recursive: true);
      }
    } catch (_) {}
  }
}

Future<StreamSubscription<String>?> watchDirectoryForFiles(
  String dirPath, {
  required void Function(String filePath) onNewFile,
}) async {
  final dir = Directory(dirPath);
  if (!await dir.exists()) return null;

  final seen = <String>{};
  await for (final entity in dir.list(followLinks: false)) {
    if (entity is File) {
      seen.add(entity.path.toLowerCase());
    }
  }

  return dir
      .watch(events: FileSystemEvent.create | FileSystemEvent.modify)
      .map((e) => e.path)
      .where((path) {
        if (!DesktopScannerService.isSupportedWatchFile(path)) return false;
        final norm = path.toLowerCase();
        if (seen.contains(norm)) return false;
        seen.add(norm);
        return true;
      })
      .listen(onNewFile);
}

Future<List<ScannedSheetItem>> loadSheetsFromLocalPath(String filePath) async {
  final file = File(filePath);
  if (!await file.exists()) return const [];
  final ext = p.extension(filePath).replaceFirst('.', '').toLowerCase();
  final bytes = await file.readAsBytes();
  if (ext == 'pdf') {
    return DesktopScannerService.extractImagesFromPdf(
      bytes,
      sourceName: p.basename(filePath),
    );
  }
  if (DesktopScannerService.supportedImageExtensions.contains(ext)) {
    return [
      ScannedSheetItem(
        label: p.basenameWithoutExtension(filePath),
        bytes: bytes,
      ),
    ];
  }
  return const [];
}
