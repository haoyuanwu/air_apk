import 'dart:convert';
import 'dart:io';

typedef ConsoleCommand = ({String executable, List<String> args});

ConsoleCommand consoleCommand(
  String command, {
  String? adbPath,
  String? deviceId,
}) {
  if (deviceId != null) {
    if (deviceId.isEmpty || adbPath == null || adbPath.isEmpty) {
      throw StateError('请先连接并选择设备');
    }
    // Pass a single argument to adb. Android owns all shell syntax in it.
    return (executable: adbPath, args: ['-s', deviceId, 'shell', command]);
  }
  return Platform.isWindows
      ? (executable: 'cmd.exe', args: ['/d', '/c', command])
      : (executable: '/bin/sh', args: ['-c', command]);
}

/// A pipe read can split UTF-8 or Windows multibyte characters. Frame complete
/// lines before decoding and keep stdout and stderr in independent streams.
Stream<String> consoleLines(
  Stream<List<int>> bytes, {
  required bool localWindows,
}) async* {
  final line = <int>[];
  String decode() {
    try {
      return utf8.decode(line);
    } on FormatException {
      // cmd built-ins emit the Windows code page. adb and modern CLI tools
      // normally emit UTF-8, even when launched from that same cmd session.
      if (localWindows) return systemEncoding.decode(line);
      return utf8.decode(line, allowMalformed: true);
    }
  }

  var afterCr = false;
  await for (final chunk in bytes) {
    for (final byte in chunk) {
      if (byte == 10 || byte == 13) {
        if (!afterCr) {
          yield decode();
          line.clear();
        }
        afterCr = byte == 13;
      } else {
        afterCr = false;
        line.add(byte);
      }
    }
  }
  if (line.isNotEmpty) yield decode();
}
