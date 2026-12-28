import 'dart:typed_data';
import 'storage_backend_web.dart'
    if (dart.library.io) 'storage_backend_io.dart' as impl;

Future<String?> readTextKey(String key) => impl.readTextKey(key);
Future<void> writeTextKey(String key, String value) =>
    impl.writeTextKey(key, value);
Future<String> saveImageBytes(String id, Uint8List bytes) =>
    impl.saveImageBytes(id, bytes);
Future<Uint8List?> readImageBytes(String? pathOrKey) =>
    impl.readImageBytes(pathOrKey);
Future<void> deleteImage(String? pathOrKey) => impl.deleteImage(pathOrKey);
