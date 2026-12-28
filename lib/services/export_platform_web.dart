import 'dart:js_interop';
import 'dart:typed_data';
import 'package:web/web.dart' as web;

void _triggerBrowserDownload(Uint8List bytes, String fileName, String mime) {
  final blob = web.Blob(
    [bytes.toJS].toJS,
    web.BlobPropertyBag(type: mime),
  );
  final url = web.URL.createObjectURL(blob);
  final anchor = web.document.createElement('a') as web.HTMLAnchorElement
    ..href = url
    ..download = fileName
    ..style.display = 'none';
  web.document.body?.appendChild(anchor);
  anchor.click();
  anchor.remove();
  web.URL.revokeObjectURL(url);
}

Future<void> saveOrShareXlsx({
  required Uint8List bytes,
  required String fileName,
  required String subject,
  required String text,
}) async {
  _triggerBrowserDownload(
    bytes,
    fileName,
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
  );
}

Future<void> shareOrEmailStudent({
  required String to,
  required String subject,
  required String body,
  Uint8List? attachmentBytes,
  String? attachmentFileName,
}) async {
  if (attachmentBytes != null && attachmentFileName != null) {
    _triggerBrowserDownload(attachmentBytes, attachmentFileName, 'image/png');
  }
  final uri = Uri(
    scheme: 'mailto',
    path: to,
    queryParameters: {
      'subject': subject,
      'body': body,
    },
  );
  web.window.open(uri.toString(), '_blank');
}

Future<void> openExternalUrl(String url) async {
  final clean = url.trim();
  if (clean.isEmpty) return;
  web.window.open(clean, '_blank');
}
