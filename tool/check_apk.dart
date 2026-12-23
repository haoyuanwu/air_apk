import 'dart:io';

import 'package:air_apk/apk.dart';

Future<void> main(List<String> args) async {
  for (final path in args) {
    final apk = await Apk.read(path);
    apk.verify();
    stdout.writeln('${apk.name} (${apk.displaySize}) ${apk.meta}');
  }
}
