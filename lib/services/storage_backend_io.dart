import 'dart:io';
import 'dart:typed_data';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

Future<Directory> _baseDir() async {
  final docs = await getApplicationDocumentsDirectory();
  final dir = Directory(p.join(docs.path, 'smart_exam_grader'));
  if (!await dir.exists()) {
    await dir.create(recursive: true);
  }
  return dir;
}

Future<String?> readTextKey(String key) async {
  final dir = await _baseDir();
  final file = File(p.join(dir.path, '$key.json'));
  if (!await file.exists()) return null;
  return file.readAsString();
}

Future<void> writeTextKey(String key, String value) async {
  final dir = await _baseDir();
  final file = File(p.join(dir.path, '$key.json'));
  await file.writeAsString(value);
}

Future<String> saveImageBytes(String id, Uint8List bytes) async {
  final dir = await _baseDir();
  final scansDir = Directory(p.join(dir.path, 'scans'));
  if (!await scansDir.exists()) {
    await scansDir.create(recursive: true);
  }
  final file = File(p.join(scansDir.path, '$id.png'));
  await file.writeAsBytes(bytes, flush: true);
  return file.path;
}

Future<Uint8List?> readImageBytes(String? pathOrKey) async {
  if (pathOrKey == null || pathOrKey.isEmpty) return null;
  final file = File(pathOrKey);
  if (!await file.exists()) return null;
  return file.readAsBytes();
}

Future<void> deleteImage(String? pathOrKey) async {
  if (pathOrKey == null || pathOrKey.isEmpty) return;
  final file = File(pathOrKey);
  if (await file.exists()) {
    await file.delete();
  }
}
