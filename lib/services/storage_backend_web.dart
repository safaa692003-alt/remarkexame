import 'dart:convert';
import 'dart:typed_data';
import 'package:shared_preferences/shared_preferences.dart';

final Map<String, Uint8List> _memoryImages = {};

Future<String?> readTextKey(String key) async {
  final prefs = await SharedPreferences.getInstance();
  return prefs.getString('smart_exam_grader_$key');
}

Future<void> writeTextKey(String key, String value) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.setString('smart_exam_grader_$key', value);
}

Future<String> saveImageBytes(String id, Uint8List bytes) async {
  final key = 'web_img_$id';
  _memoryImages[key] = bytes;
  // Best-effort persist small thumbnails/images; ignore quota errors on web
  try {
    if (bytes.lengthInBytes <= 450 * 1024) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(key, base64Encode(bytes));
    }
  } catch (_) {}
  return key;
}

Future<Uint8List?> readImageBytes(String? pathOrKey) async {
  if (pathOrKey == null || pathOrKey.isEmpty) return null;
  final cached = _memoryImages[pathOrKey];
  if (cached != null) return cached;
  try {
    final prefs = await SharedPreferences.getInstance();
    final b64 = prefs.getString(pathOrKey);
    if (b64 != null && b64.isNotEmpty) {
      final bytes = base64Decode(b64);
      _memoryImages[pathOrKey] = bytes;
      return bytes;
    }
  } catch (_) {}
  return null;
}

Future<void> deleteImage(String? pathOrKey) async {
  if (pathOrKey == null || pathOrKey.isEmpty) return;
  _memoryImages.remove(pathOrKey);
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(pathOrKey);
  } catch (_) {}
}
