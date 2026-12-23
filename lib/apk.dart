import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import 'devices.dart';

class Apk {
  Apk(this.path, this.size, this.modified, this.meta);
  final String path;
  final int size;
  final DateTime modified;
  final Map<String, String> meta;
  String get name => File(path).uri.pathSegments.last;
  String get package => meta['package']!;
  String get version => meta['versionName'] ?? meta['versionCode'] ?? '—';
  String get displaySize => size < 1048576
      ? '${(size / 1024).toStringAsFixed(1)} KB'
      : '${(size / 1048576).toStringAsFixed(1)} MB';

  void verify() {
    final stat = File(path).statSync();
    if (stat.type != FileSystemEntityType.file ||
        stat.size != size ||
        stat.modified != modified) {
      throw const AirError('安装包已变更或被移走，请重新选择');
    }
  }

  static Future<Apk> read(String path) => Isolate.run(() => _read(path));
  static Apk _read(String path) {
    final file = File(path).absolute;
    if (!path.toLowerCase().endsWith('.apk') || !file.existsSync()) {
      throw const AirError('请选取一个本地 .apk 文件');
    }
    final stat = file.statSync();
    try {
      final input = InputFileStream(file.path);
      try {
        for (final entry in ZipDirectory().headers(input, verify: true)) {
          if (entry.filename != 'AndroidManifest.xml') continue;
          // Read only the manifest. Nothing is extracted to disk.
          if (entry.uncompressedSize > 16 * 1024 * 1024 ||
              entry.compressedSize > 16 * 1024 * 1024 ||
              ![0, 8].contains(entry.compressionMethod)) {
            break;
          }
          final xml = entry.file!.getStream().toUint8List();
          final meta = readManifest(xml);
          if (meta['package']?.isNotEmpty != true) break;
          if (meta['split']?.isNotEmpty == true ||
              meta['isSplitRequired'] == 'true') {
            throw const AirError('这是拆分安装包，请选择完整的单文件 APK');
          }
          return Apk(file.path, stat.size, stat.modified, meta);
        }
      } finally {
        input.closeSync();
      }
    } on AirError {
      rethrow;
    } catch (_) {
      throw const AirError('无法读取 APK，请检查文件是否完整、可访问');
    }
    throw const AirError('未找到有效的 Android 应用清单，请检查 APK');
  }
}

// Read the manifest and uses-sdk start tags from Android's binary XML.
// Keep resource references unresolved; they are not plain text versions.
Map<String, String> readManifest(Uint8List bytes) {
  final buf = ByteData.sublistView(bytes);
  int u16(int i) => buf.getUint16(i, Endian.little);
  int u32(int i) => buf.getUint32(i, Endian.little);
  if (u16(0) != 3 || u16(2) < 8 || u32(4) > bytes.length) {
    throw const FormatException();
  }
  final result = <String, String>{};
  int indices = 0, strings = 0, count = 0, poolEnd = 0;
  bool isUtf8 = false;
  String string(int index) {
    if (index >= count) return '';
    int at = strings + u32(indices + 4 * index);
    if (isUtf8) {
      at += bytes[at] & 128 == 0 ? 1 : 2;
      int n = bytes[at++];
      if (n & 128 != 0) n = ((n & 127) << 8) | bytes[at++];
      if (at + n > poolEnd || n > 4096) throw const FormatException();
      return utf8.decode(bytes.sublist(at, at + n), allowMalformed: true);
    }
    int n = u16(at);
    at += 2;
    if (n & 0x8000 != 0) {
      n = ((n & 0x7fff) << 16) | u16(at);
      at += 2;
    }
    if (at + 2 * n > poolEnd || n > 4096) throw const FormatException();
    return String.fromCharCodes(List.generate(n, (i) => u16(at + 2 * i)));
  }

  final end = u32(4);
  for (int at = u16(2); at + 8 <= end;) {
    final type = u16(at), header = u16(at + 2), size = u32(at + 4);
    if (header < 8 || size < header || at + size > end) {
      throw const FormatException();
    }
    if (type == 1) {
      indices = at + header;
      count = u32(at + 8);
      isUtf8 = u32(at + 16) & 256 != 0;
      strings = at + u32(at + 20);
      poolEnd = at + size;
      if (indices + 4 * count > strings || strings > poolEnd) {
        throw const FormatException();
      }
    } else if (type == 0x102) {
      final ext = at + header;
      final name = string(u32(ext + 4));
      if (name == 'application') break;
      if (name == 'manifest' || name == 'uses-sdk') {
        final start = ext + u16(ext + 8),
            stride = u16(ext + 10),
            number = u16(ext + 12);
        if (stride < 20 ||
            number > 512 ||
            start + number * stride > at + size) {
          throw const FormatException();
        }
        for (int i = 0; i < number; i++) {
          final a = start + i * stride;
          final key = string(u32(a + 4)),
              kind = bytes[a + 15],
              value = u32(a + 16);
          if (!const {
            'package',
            'split',
            'versionName',
            'versionCode',
            'minSdkVersion',
            'isSplitRequired',
          }.contains(key)) {
            continue;
          }
          if (kind == 3) result[key] = string(value);
          if (kind == 16 || kind == 17) result[key] = value.toString();
          if (kind == 18) result[key] = (value != 0).toString();
        }
      }
      if (name == 'uses-sdk') break;
    }
    at += size;
  }
  return result;
}
