import 'dart:convert';
import 'dart:io';

import 'package:air_apk/console.dart';
import 'package:air_apk/console_io.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'decodes complete lines, split characters and unterminated tail',
    () async {
      final data = utf8.encode('正常😃\r\n\n第二行\r进度\n结尾');
      final chunks = Stream.fromIterable(data.map((b) => [b]));
      expect(await consoleLines(chunks, localWindows: true).toList(), [
        '正常😃',
        '',
        '第二行',
        '进度',
        '结尾',
      ]);
    },
  );

  test('Windows legacy text and UTF-8 can alternate between lines', () async {
    const text = '不是内部或外部命令';
    final native = systemEncoding.encode(text);
    if (systemEncoding.decode(native) != text) return;
    final bytes = [...native, 13, 10, ...utf8.encode('设备已连接')];
    expect(
      await consoleLines(
        Stream.fromIterable(bytes.map((b) => [b])),
        localWindows: true,
      ).toList(),
      [text, '设备已连接'],
    );
  }, skip: !Platform.isWindows);

  test('Windows stdout, stderr and exit failures are readable', () async {
    final command = consoleCommand(
      'echo 中文输出&echo 中文错误 1>&2&airapk_missing_79856',
    );
    final p = await Process.start(command.executable, command.args);
    final results = await (
      consoleLines(p.stdout, localWindows: true).toList(),
      consoleLines(p.stderr, localWindows: true).toList(),
      p.exitCode,
    ).wait;
    expect(results.$3, isNot(0));
    expect(results.$2.join(), isNot(contains('\uFFFD')));
    expect(results.$2.join(), contains('airapk_missing_79856'));
    if (systemEncoding.decode(systemEncoding.encode('中文输出')) == '中文输出') {
      expect(results.$1, contains('中文输出'));
      expect(results.$2.join(), contains('中文错误'));
    }
  }, skip: !Platform.isWindows);

  test(
    'device shell keeps pipes, quotes and redirects in one ADB argument',
    () {
      const raw =
          r'p=$(pm path dev.wriststats.watch | cut -d: -f2); echo "$p" 2>&1 &';
      final cmd = consoleCommand(
        raw,
        adbPath: 'test adb',
        deviceId: 'watch:123',
      );
      expect(cmd.executable, 'test adb');
      expect(cmd.args, ['-s', 'watch:123', 'shell', raw]);
      expect(
        () => consoleCommand(raw, deviceId: 'watch:123'),
        throwsStateError,
      );
    },
  );

  testWidgets('device switch and disconnect require explicit retargeting', (
    t,
  ) async {
    Widget panel(String? device) => MaterialApp(
      home: Scaffold(
        body: ShellConsole(adbPath: 'fake-adb', deviceId: device),
      ),
    );
    await t.pumpWidget(panel('watch:123'));
    await t.tap(find.text('设备 Shell'));
    await t.pumpAndSettle();
    expect(find.text('watch:123'), findsOneWidget);
    await t.pumpWidget(panel(null));
    await t.pumpAndSettle();
    expect(t.widget<TextField>(find.byType(TextField)).enabled, false);
    await t.pumpWidget(panel('phone:456'));
    await t.pumpAndSettle();
    expect(t.widget<TextField>(find.byType(TextField)).enabled, false);
    await t.tap(find.text('设备 Shell'));
    await t.pumpAndSettle();
    expect(find.text('phone:456'), findsOneWidget);
    await t.tap(find.text('本机'));
    await t.pumpAndSettle();
    expect(find.text('目录'), findsOneWidget);
  });
}
