import 'dart:io';

import 'package:air_apk/adb.dart';
import 'package:air_apk/apk.dart';
import 'package:air_apk/devices.dart';
import 'package:air_apk/main.dart';
import 'package:air_apk/session.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const address = '192.168.1.2:42000';
const watch = (id: address, model: 'Watch 1');
const phone = (id: '192.168.1.3:40001', model: 'Phone 2');
const output = '''
List of discovered mdns services
adb-unit _adb._tcp 192.168.1.2:5555
adb-unit-abcd _adb-tls-connect._tcp. 192.168.1.2:42000
adb-unit-abcd _adb-tls-pairing._tcp 192.168.1.2:38765
adb-unit-fake _adb._tcp 192.168.300.1:5555
''';

class FakeAdb extends Adb {
  FakeAdb() : super('fake');
  List<Device> online = [];
  List<Nearby> services = parseServices(output);
  final commands = <List<String>>[];
  String installReply = 'Performing Streamed Install\nSuccess';
  @override
  Future<String> run(
    List<String> args, {
    String? code,
    int seconds = 20,
  }) async {
    commands.add(args);
    switch (args.first) {
      case 'pair':
        expect(code, '010111');
        return 'Successfully paired to ${args.last}';
      case 'connect':
        online = [watch];
        return 'connected to ${args.last}';
      case 'disconnect':
        online = [];
        return 'disconnected';
      case '-s':
        if (args.contains('install')) return installReply;
        return 'name=Smart watch\nmodel=Watch 1\nform=watch\nsdk=35\nrelease=15\nlevel=50\nscale=100\nfree=2097152\nabi=armeabi-v7a';
      default:
        throw StateError('unexpected command $args');
    }
  }

  @override
  Future<List<Device>> devices() async => online;
  @override
  Future<List<Nearby>> discover() async => services;
  @override
  Future<String> version() async => '36';
}

void main() {
  test('mDNS groups a host, distinguishes ports and rejects invalid IPs', () {
    final d = parseServices(output).single;
    expect(d.address, address);
    expect(d.pairing, '192.168.1.2:38765');
    expect(d.matches('adb-unit-abcd._adb-tls-connect._tcp'), isTrue);
    expect(d.matches('192.168.1.2:38765'), isFalse);
    expect(
      parseServices('x _adb-tls-pairing._tcp 10.1.1.1:30001').single.address,
      isNull,
    );
  });
  test('only authorized devices can be selected', () {
    expect(
      parseDevices(
        'List of devices attached\n$address\tdevice model:Watch_1 transport_id:3\nabc offline\nxyz unauthorized\n',
      ),
      [watch],
    );
    expect(validAddress('10.0.0.1:65535'), '10.0.0.1:65535');
    for (final a in [
      '10.0.0.1:65536',
      '10.0.0.1:0',
      'abc:2222',
      '10.0.0.1:22 -x',
      '224.0.0.1:123',
    ]) {
      expect(validAddress(a), isNull);
    }
  });
  test('partial device details and battery scaling', () {
    final info = DeviceInfo.parse(
      'level=30\nscale=60\nfree=2097152\nform=watch\n',
    );
    expect(info['battery'], '50%');
    expect(info['storage'], '2.0 GiB');
    expect(info['abi'], '—');
    expect(info.isWatch, isTrue);
  });
  test(
    'pair then connect with separate ports, no secret in commands',
    () async {
      final fake = FakeAdb(), s = Session(backend: fake);
      addTearDown(s.dispose);
      await s.start();
      expect(await s.pair('192.168.1.2', '38765', '010111'), true);
      expect(fake.commands.first, ['pair', '192.168.1.2:38765']);
      expect(fake.commands[1], ['connect', address]);
      expect(s.target, watch);
      expect(s.info?['release'], '15');
      expect(s.entries.toString(), isNot(contains('010111')));
      await s.disconnect();
      expect(s.target, isNull);
      expect(fake.commands.last, ['disconnect', address]);
    },
  );
  test(
    'install targets one device, handles failure and refuses a changed file or lost device',
    () async {
      final fake = FakeAdb()..online = [watch];
      final s = Session(backend: fake);
      addTearDown(s.dispose);
      await s.start();
      final folder = Directory.systemTemp.createTempSync('airapk-test');
      final file = File('${folder.path}/My 安装包.apk')..writeAsStringSync('test');
      addTearDown(() {
        file.deleteSync();
        folder.deleteSync();
      });
      final apk = Apk(file.path, file.lengthSync(), file.lastModifiedSync(), {
        'package': 'test.app',
      });
      s.apk = apk;
      expect(await s.install(watch, apk), isTrue);
      expect(fake.commands.last, ['-s', address, 'install', '-r', file.path]);
      fake.installReply = 'Failure [INSTALL_FAILED]';
      expect(await s.install(watch, apk), isFalse);
      final n = fake.commands.length;
      file.writeAsStringSync('changed');
      expect(await s.install(watch, apk), isFalse);
      fake.online = [phone];
      expect(await s.install(watch, apk), isFalse);
      expect(s.target, isNull);
      expect(fake.commands.length, n);
    },
  );
  test(
    'multiple devices require selection, offline polls do not retarget',
    () async {
      final fake = FakeAdb()..online = [watch, phone];
      final s = Session(backend: fake);
      addTearDown(s.dispose);
      await s.start();
      expect(s.target, isNull);
      await s.select(watch);
      fake.online = [phone];
      await s.poll();
      expect(s.target, isNull);
      expect(s.canInstall, isFalse);
    },
  );
  testWidgets('desktop widths, paste address, connect and confirm target', (
    t,
  ) async {
    final fake = FakeAdb(), s = Session(backend: fake)..version = '36';
    addTearDown(s.dispose);
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(1020, 720);
    addTearDown(t.view.reset);
    await t.pumpWidget(AirApp(session: s));
    // The console starts expanded. Collapse it for the full-height install workflow.
    await t.tap(find.byTooltip('隐藏控制台'));
    await t.pumpAndSettle();
    await t.tap(find.text('手动输入'));
    await t.pumpAndSettle();
    s.nearby = parseServices(output);
    await t.enterText(find.byType(TextField).first, '192.168.1.2');
    await t.pump();
    expect(find.text('42000'), findsOneWidget);
    t.view.physicalSize = const Size(650, 720);
    await t.pumpAndSettle();
    expect(find.text('42000'), findsOneWidget);
    t.view.physicalSize = const Size(1020, 720);
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).first, address);
    await t.pump();
    expect(find.text('42000'), findsOneWidget);
    await t.tap(find.text('连接设备'));
    await t.pumpAndSettle();
    expect(find.text('Smart watch'), findsWidgets);
    expect(find.text('50%'), findsOneWidget);
    await t.tap(find.byTooltip('显示控制台'));
    await t.pumpAndSettle();
    await t.tap(find.text('设备 Shell'));
    await t.pumpAndSettle();
    expect(find.text('输入 Android 命令，无需 adb shell 前缀'), findsOneWidget);
    await t.tap(find.byTooltip('关闭控制台'));
    await t.pumpAndSettle();
    await t.tap(find.text('详情'));
    await t.pumpAndSettle();
    expect(find.text('屏幕分辨率'), findsOneWidget);
    await t.tap(find.text('关闭'));
    await t.pumpAndSettle();
    s.apk = Apk('app.apk', 1024, DateTime.now(), {'package': 'test.app'});
    s.log('selected');
    await t.pumpAndSettle();
    await t.tap(find.text('安装到设备'));
    await t.pumpAndSettle();
    expect(find.text('确认安装'), findsNWidgets(2));
    await t.tap(find.text('取消'));
    await t.pumpAndSettle();
    expect(fake.commands.any((a) => a.contains('install')), false);
    for (final size in [
      const Size(840, 690),
      const Size(465, 480),
      const Size(1300, 900),
    ]) {
      t.view.physicalSize = size;
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    }
    await t.tap(find.text('配对设备'));
    await t.pumpAndSettle();
    expect(find.text('6 位配对码'), findsOneWidget);
    await t.tap(find.text('取消'));
    await t.pumpAndSettle();
  });
}
