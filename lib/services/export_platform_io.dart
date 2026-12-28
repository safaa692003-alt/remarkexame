import 'dart:io';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

const _emailChannel = MethodChannel('smart_exam_grader/email');

bool get _isDesktopIo =>
    Platform.isWindows || Platform.isMacOS || Platform.isLinux;

Future<void> saveOrShareXlsx({
  required Uint8List bytes,
  required String fileName,
  required String subject,
  required String text,
}) async {
  if (_isDesktopIo) {
    const xlsxGroup = XTypeGroup(
      label: 'ملف Excel',
      extensions: ['xlsx'],
    );
    final location = await getSaveLocation(
      suggestedName: fileName,
      acceptedTypeGroups: const [xlsxGroup],
    );
    if (location == null) return;
    final outPath = location.path.toLowerCase().endsWith('.xlsx')
        ? location.path
        : '${location.path}.xlsx';
    await File(outPath).writeAsBytes(bytes, flush: true);
    return;
  }

  final tempDir = await getTemporaryDirectory();
  final filePath = p.join(tempDir.path, fileName);
  final file = File(filePath);
  await file.writeAsBytes(bytes, flush: true);

  await Share.shareXFiles(
    [
      XFile(
        filePath,
        mimeType:
            'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      ),
    ],
    subject: subject,
    text: text,
    sharePositionOrigin: Platform.isIOS ? const Rect.fromLTWH(0, 0, 10, 10) : null,
  );
}

Future<void> shareOrEmailStudent({
  required String to,
  required String subject,
  required String body,
  Uint8List? attachmentBytes,
  String? attachmentFileName,
}) async {
  String? attachmentPath;
  if (attachmentBytes != null && attachmentFileName != null) {
    final tempDir = await getTemporaryDirectory();
    final friendlyPath = p.join(tempDir.path, attachmentFileName);
    await File(friendlyPath).writeAsBytes(attachmentBytes, flush: true);
    attachmentPath = friendlyPath;
  }

  bool sentViaEmailIntent = false;
  if (Platform.isAndroid) {
    try {
      final ok = await _emailChannel.invokeMethod<bool>('sendEmail', {
        'to': to,
        'subject': subject,
        'body': body,
        'attachmentPath': attachmentPath,
      });
      sentViaEmailIntent = ok == true;
    } catch (_) {
      sentViaEmailIntent = false;
    }
  }

  if (!sentViaEmailIntent) {
    final origin = Platform.isIOS ? const Rect.fromLTWH(0, 0, 10, 10) : null;
    if (attachmentPath != null) {
      await Share.shareXFiles(
        [XFile(attachmentPath, mimeType: 'image/png')],
        subject: subject,
        text: body,
        sharePositionOrigin: origin,
      );
    } else {
      await Share.share(body, subject: subject, sharePositionOrigin: origin);
    }
  }
}

Future<void> openExternalUrl(String url) async {
  final clean = url.trim();
  if (clean.isEmpty) return;
  if (Platform.isWindows) {
    await Process.run('cmd', ['/c', 'start', '', clean]);
  } else if (Platform.isMacOS) {
    await Process.run('open', [clean]);
  } else if (Platform.isLinux) {
    await Process.run('xdg-open', [clean]);
  } else if (Platform.isAndroid || Platform.isIOS) {
    try {
      final ok = await _emailChannel.invokeMethod<bool>('openUrl', {
        'url': clean,
      });
      if (ok == true) return;
    } catch (_) {}
    await Share.share(
      clean,
      sharePositionOrigin:
          Platform.isIOS ? const Rect.fromLTWH(0, 0, 10, 10) : null,
    );
  } else {
    await Share.share(clean);
  }
}
