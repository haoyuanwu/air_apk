import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'devices.dart';

final home =
    Platform.environment[Platform.isWindows ? 'USERPROFILE' : 'HOME'] ??
    Directory.current.path;
final config = File('$home/.airapk/adb-path');
final binary = Platform.isWindows ? 'adb.exe' : 'adb';

String locate({bool useSaved = true}) {
  final env = Platform.environment;
  final root = File(Platform.resolvedExecutable).parent;
  for (final path in [
    if (useSaved && config.existsSync()) config.readAsStringSync().trim(),
    '${root.path}/platform-tools/$binary',
    if (Platform.isMacOS)
      '${root.parent.parent.parent.path}/platform-tools/adb',
    for (final key in ['ANDROID_HOME', 'ANDROID_SDK_ROOT'])
      if (env[key] != null) '${env[key]}/platform-tools/$binary',
    if (Platform.isWindows)
      '${env['LOCALAPPDATA']}/Android/Sdk/platform-tools/$binary',
    if (Platform.isMacOS) ...[
      '$home/Library/Android/sdk/platform-tools/adb',
      '/opt/homebrew/bin/adb',
      '/usr/local/bin/adb',
    ],
    for (final dir in (env['PATH'] ?? '').split(Platform.isWindows ? ';' : ':'))
      if (dir.isNotEmpty) '$dir/$binary',
  ]) {
    if (File(path).isAbsolute && File(path).existsSync()) {
      return File(path).absolute.path;
    }
  }
  throw AirError('未找到 ADB，请点击右上角的设置，选择 platform-tools 中的 $binary');
}

String describeFailure(String out) {
  final lower = out.toLowerCase();
  const messages = {
    'install_failed_update_incompatible': '安装包签名与已安装版本不同，请使用相同签名的 APK',
    'install_failed_version_downgrade': '安装包版本较低，请选择相同或更高版本',
    'install_failed_insufficient_storage': '设备空间不足，请清理存储后重试',
    'install_failed_no_matching_abis': 'APK 不支持这台设备的处理器架构',
    'install_failed_older_sdk': 'APK 要求更高的 Android 版本',
    'install_failed_user_restricted': '设备禁止安装，请检查设备上的授权和安装限制',
    'install_failed_test_only': '此 APK 仅供测试，请选择正式安装包',
    'install_failed_missing_split': '缺少分包，请使用完整的单文件 APK',
    'install_parse_failed': '无法解析 APK，请检查安装包和签名',
    'unauthorized': '设备未授权，请在设备上允许调试或重新配对',
    'failed to authenticate': '认证失败，请先使用无线调试配对码配对',
    'offline': '设备已离线，请刷新后重新连接',
    'no devices': '设备已断开，请重新连接',
    'cannot connect': '无法连接，请核对 IP、连接端口和网络',
    'failed to connect': '连接失败，请检查无线调试是否已开启及端口是否已变化',
    'connection refused': '设备拒绝连接，请核对无线调试页面的连接端口',
    'protocol fault': '配对失败，请重新获取配对端口和配对码',
  };
  for (final e in messages.entries) {
    if (lower.contains(e.key)) return e.value;
  }
  return 'ADB 操作失败，请查看操作记录';
}

class Adb {
  Adb(this.path);
  final String path;

  Future<String> run(
    List<String> args, {
    String? code,
    int seconds = 20,
  }) async {
    final Process process;
    try {
      process = await Process.start(path, args, runInShell: false);
    } on ProcessException catch (e) {
      throw AirError('无法启动 ADB，请在设置中检查文件路径及执行权限', e.message);
    }
    final streams = [process.stdout, process.stderr]
        .map((s) => s.transform(const Utf8Decoder(allowMalformed: true)).join())
        .toList();
    // Interactive input keeps the secret out of process lists and history.
    if (code != null) process.stdin.writeln(code);
    unawaited(process.stdin.close().catchError((Object _) {}));
    final status = await process.exitCode.timeout(
      Duration(seconds: seconds),
      onTimeout: () {
        process.kill();
        throw const AirError('操作超时，请检查网络和设备状态后刷新');
      },
    );
    final result = await Future.wait(streams);
    var out = result.join('\n').trim();
    if (code != null) out = out.replaceAll(code, '******');
    if (status != 0 ||
        RegExp(
          r'^(failed|unable|cannot|error:|Failure\b)',
          caseSensitive: false,
          multiLine: true,
        ).hasMatch(out)) {
      throw AirError(describeFailure(out), out);
    }
    return result.first.trim();
  }

  Future<String> version() async {
    final output = await run(['version']);
    if (!output.contains('Android Debug Bridge')) {
      throw const AirError('请选择 Android SDK 中的 ADB 程序');
    }
    return RegExp(r'^Version (\S+)', multiLine: true).firstMatch(output)?[1] ??
        output.split('\n').first;
  }

  Future<List<Device>> devices() async =>
      parseDevices(await run(['devices', '-l']));
  Future<List<Nearby>> discover() async =>
      parseServices(await run(['mdns', 'services'], seconds: 8));
  Future<DeviceInfo> inspect(String id) async => DeviceInfo.parse(
    await run(['-s', id, 'shell', inspectCommand], seconds: 12),
  );

  Future<void> pair(String address, String code) async {
    if (!RegExp(r'^\d{6}$').hasMatch(code)) throw const AirError('请填写 6 位配对码');
    final out = await run(['pair', address], code: code, seconds: 40);
    if (!out.contains('Successfully paired')) {
      throw AirError('配对失败，请重新获取配对码和端口', out.replaceAll(code, '******'));
    }
  }

  Future<void> connect(String address) async {
    final out = await run(['connect', address], seconds: 35);
    if (!out.contains('connected to $address')) {
      throw AirError(describeFailure(out), out);
    }
  }

  Future<void> disconnect(String id) async {
    await run(['disconnect', id]);
  }

  Future<void> install(String id, String file) async {
    final out = await run(['-s', id, 'install', '-r', file], seconds: 300);
    if (!RegExp(r'^Success\s*$', multiLine: true).hasMatch(out)) {
      throw AirError('设备未确认安装成功，请检查设备提示', out);
    }
  }
}
