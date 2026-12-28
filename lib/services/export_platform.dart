import 'dart:typed_data';
import 'export_platform_web.dart'
    if (dart.library.io) 'export_platform_io.dart' as impl;

Future<void> saveOrShareXlsx({
  required Uint8List bytes,
  required String fileName,
  required String subject,
  required String text,
}) =>
    impl.saveOrShareXlsx(
      bytes: bytes,
      fileName: fileName,
      subject: subject,
      text: text,
    );

Future<void> shareOrEmailStudent({
  required String to,
  required String subject,
  required String body,
  Uint8List? attachmentBytes,
  String? attachmentFileName,
}) =>
    impl.shareOrEmailStudent(
      to: to,
      subject: subject,
      body: body,
      attachmentBytes: attachmentBytes,
      attachmentFileName: attachmentFileName,
    );

Future<void> openExternalUrl(String url) => impl.openExternalUrl(url);
