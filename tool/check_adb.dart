import 'dart:io';

import 'package:air_apk/adb.dart';

Future<void> main() async {
  final adb = Adb(locate());
  stdout.writeln('ADB ${await adb.version()}');
  final devices = await adb.devices();
  final discovered = await adb.discover();
  stdout.writeln('Discovery: ${discovered.length} host(s)');
  for (final d in devices) {
    stdout.writeln('${d.model}: ${(await adb.inspect(d.id)).data}');
  }
}
