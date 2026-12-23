import 'dart:async';

import 'package:flutter/foundation.dart';
import 'adb.dart';
import 'apk.dart';
import 'devices.dart';

typedef Entry = ({DateTime time, String message, String detail, bool error});

class Session extends ChangeNotifier {
  Session({Adb? backend}) : _adb = backend;
  Adb? _adb;
  Adb get adb => _adb!;
  String get path => _adb?.path ?? '';
  String? version;
  List<Device> devices = [];
  List<Nearby> nearby = [];
  Device? target;
  DeviceInfo? info;
  Apk? apk;
  String? busy;
  String? discoveryError;
  final entries = <Entry>[];
  bool _disposed = false;
  bool _polling = false;
  int _revision = 0;
  Timer? _timer;
  bool get ready => version != null;
  bool get idle => busy == null;
  bool get canInstall => idle && ready && target != null && apk != null;
  String get name =>
      target == null ? '未连接设备' : info?.title(target!) ?? target!.model;

  Nearby? serviceFor(String id) =>
      nearby.where((e) => e.matches(id)).firstOrNull;
  String? portFor(String host, {bool pairing = false}) {
    final service = nearby.where((n) => n.host == host.trim()).firstOrNull;
    return (pairing ? service?.pairing : service?.address)?.split(':').last;
  }

  String addressFor(String id) => validAddress(id) ?? serviceFor(id)?.tls ?? id;
  bool wireless(String id) =>
      validAddress(id) != null ||
      id.contains('._adb-tls-connect._tcp') ||
      serviceFor(id) != null;
  List<Nearby> get candidates =>
      nearby.where((e) => !devices.any((d) => e.matches(d.id))).toList();

  void _update() {
    if (!_disposed) notifyListeners();
  }

  void log(String message, {String detail = '', bool error = false}) {
    entries.insert(0, (
      time: DateTime.now(),
      message: message,
      detail: detail,
      error: error,
    ));
    if (entries.length > 80) entries.removeLast();
    _update();
  }

  void failure(Object e) {
    if (e is AirError) {
      log(e.message, detail: e.detail, error: true);
    } else {
      log('操作失败，点击查看详情', detail: e.toString(), error: true);
    }
  }

  Future<bool> _perform(String label, Future<void> Function() operation) async {
    if (!idle || _disposed) return false;
    _revision++;
    busy = label;
    _update();
    try {
      await operation();
      return true;
    } catch (e) {
      failure(e);
      return false;
    } finally {
      busy = null;
      _update();
    }
  }

  Future<bool> start({String? file, bool auto = false}) =>
      _perform('正在检测 ADB', () async {
        final next = auto
            ? Adb(locate(useSaved: false))
            : file != null
            ? Adb(file)
            : _adb ?? Adb(locate());
        final v = await next.version();
        if (file != null) {
          await config.parent.create(recursive: true);
          await config.writeAsString(file);
        } else if (auto && await config.exists()) {
          await config.delete();
        }
        _adb = next;
        version = v;
        _timer ??= Timer.periodic(const Duration(seconds: 12), (_) => poll());
        await _refresh(discover: true, chooseOnly: true);
        if (apk == null && target != null) {
          log('已连接 $name');
        } else {
          log('ADB 已就绪，发现 ${nearby.length} 台局域网设备');
        }
      });

  Future<void> _search() async {
    discoveryError = null;
    try {
      nearby = await adb.discover();
      if (nearby.isEmpty) {
        await Future<void>.delayed(const Duration(milliseconds: 850));
        nearby = await adb.discover();
      }
    } catch (e) {
      nearby = [];
      discoveryError = '局域网搜索不可用，可手动输入 IP 和端口';
      log(
        discoveryError!,
        detail: e is AirError ? e.detail : e.toString(),
        error: true,
      );
    }
  }

  void _select(Device? device) {
    if (target?.id != device?.id) info = null;
    target = device;
  }

  Future<void> _details() async {
    final selected = target;
    if (selected == null) return;
    _update();
    try {
      info = await adb.inspect(selected.id);
    } catch (e) {
      info = null;
      log('设备信息读取失败，请尝试刷新', detail: e.toString(), error: true);
    }
  }

  Future<void> _refresh({
    bool discover = false,
    bool chooseOnly = false,
  }) async {
    final list = await adb.devices();
    devices = list;
    _select(list.where((d) => d.id == target?.id).firstOrNull);
    if (chooseOnly && list.length == 1) _select(list.single);
    if (discover) await _search();
    await _details();
  }

  Future<bool> search() => _perform('正在搜索局域网', () async {
    await _refresh(discover: true, chooseOnly: target == null);
    if (discoveryError == null) log('搜索完成，发现 ${nearby.length} 台局域网设备');
  });

  Future<bool> select(Device d) => _perform('正在读取设备信息', () async {
    if (!(await adb.devices()).any((e) => e.id == d.id)) {
      await _refresh();
      throw const AirError('设备已离线，请重新连接');
    }
    _select(d);
    await _details();
    if (info != null) log('已选中 $name');
  });

  // A poll never changes the installation target to a different device.
  Future<void> poll() async {
    if (!ready || !idle || _disposed || _polling) return;
    _polling = true;
    final revision = _revision;
    try {
      final list = await adb.devices();
      if (revision != _revision || _disposed) return;
      if (target != null && !list.any((e) => e.id == target!.id)) {
        _select(null);
        log('设备连接已断开，请重新连接', error: true);
      }
      if (!listEquals(devices, list)) {
        devices = list;
        _update();
      }
    } catch (e) {
      if (revision == _revision && target != null) {
        _select(null);
        devices = [];
        failure(e);
      }
    } finally {
      _polling = false;
    }
  }

  Future<void> _connect(String address) async {
    final entry = serviceFor(address);
    bool matches(Device d) =>
        d.id == address ||
        (entry?.tls == address && entry!.matches(d.id) && d.id != entry.legacy);
    devices = await adb.devices();
    if (!devices.contains(target)) _select(null);
    if (!devices.any(matches)) await adb.connect(address);
    for (int i = 0; i < 7; i++) {
      devices = await adb.devices();
      final connected = devices.where(matches).firstOrNull;
      if (connected != null) {
        _select(connected);
        await _details();
        log('已连接 $name', detail: address);
        return;
      }
      await Future<void>.delayed(const Duration(milliseconds: 450));
    }
    throw const AirError('设备尚未授权，请检查设备提示或先配对，再刷新');
  }

  Future<bool> connect(String host, String port) =>
      _perform('正在连接设备', () async {
        final resolved = port.trim().isEmpty ? portFor(host) : port;
        if (resolved == null) {
          throw const AirError('未发现该 IP 的连接端口，请填写无线调试主页显示的端口');
        }
        final address = endpoint(host, resolved);
        if (nearby.any((n) => n.pairing == address && n.tls != address)) {
          throw const AirError('这是配对端口，请使用「配对设备」或填写连接端口');
        }
        await _connect(address);
      });

  Future<bool> pair(String host, String port, String code) =>
      _perform('正在配对', () async {
        final address = endpoint(host, port);
        await adb.pair(address, code);
        _select(null);
        log('配对成功', detail: address);
        busy = '正在查找连接端口';
        _update();
        await _search();
        final tls = nearby.where((n) => n.host == host.trim()).firstOrNull?.tls;
        if (tls != null && tls != address) {
          try {
            await _connect(tls);
            return;
          } catch (e) {
            failure(e);
          }
        }
        log('配对成功，请使用无线调试主页的连接端口连接');
      });

  Future<bool> disconnect() => _perform('正在断开连接', () async {
    final selected = target;
    if (selected == null || !wireless(selected.id)) return;
    await adb.disconnect(selected.id);
    _select(null);
    devices = await adb.devices();
    if (devices.any((d) => d.id == selected.id)) {
      throw const AirError('设备仍在线，请检查 ADB 是否自动重连');
    }
    log('已断开连接');
  });

  Future<bool> open(String path) => _perform('正在读取 APK', () async {
    apk = null;
    apk = await Apk.read(path);
    log('已选择 ${apk!.name}', detail: apk!.package);
  });

  void clearFile() {
    if (idle) {
      apk = null;
      _update();
    }
  }

  Future<bool> install(Device selected, Apk file) =>
      _perform('正在安装，请留意设备提示', () async {
        if (target != selected || apk != file) {
          throw const AirError('目标设备或文件发生变化，请重新确认');
        }
        devices = await adb.devices();
        if (!devices.contains(selected)) {
          _select(null);
          throw const AirError('目标设备已离线，安装已取消');
        }
        file.verify();
        await adb.install(selected.id, file.path);
        log(
          '${file.name} 已成功安装到 $name',
          detail: '${file.package} · ${file.version}\n${selected.id}',
        );
      });

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    super.dispose();
  }
}
