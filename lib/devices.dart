import 'dart:convert';
import 'dart:io';

class AirError implements Exception {
  const AirError(this.message, [this.detail = '']);
  final String message;
  final String detail;
  @override
  String toString() => message;
}

String endpoint(String host, String port) {
  final ip = InternetAddress.tryParse(host.trim());
  final n = int.tryParse(port.trim(), radix: 10) ?? 0;
  if (ip?.type != InternetAddressType.IPv4 ||
      ip!.isMulticast ||
      ip.address == '0.0.0.0' ||
      ip.address == '255.255.255.255' ||
      !RegExp(r'^\d{1,5}$').hasMatch(port.trim()) ||
      n < 1 ||
      n > 65535) {
    throw const AirError('请检查 IPv4 地址和端口（1–65535）');
  }
  return '${ip.address}:$n';
}

String? validAddress(String value) {
  final parts = value.trim().split(':');
  if (parts.length != 2) return null;
  try {
    return endpoint(parts.first, parts.last);
  } on AirError {
    return null;
  }
}

typedef Device = ({String id, String model});

List<Device> parseDevices(String output) => [
  for (final line in const LineSplitter().convert(output))
    if (RegExp(r'^\S+\s+device(?:\s|$)').hasMatch(line))
      (
        id: line.split(RegExp(r'\s+')).first,
        model:
            RegExp(
              r'\bmodel:(\S+)',
            ).firstMatch(line)?.group(1)?.replaceAll('_', ' ') ??
            'Android',
      ),
];

class Nearby {
  Nearby(this.host);
  final String host;
  String? pairing;
  String? tls;
  String? legacy;
  String? instance;
  String? get address => tls ?? legacy;

  bool matches(String id) =>
      id == tls ||
      id == legacy ||
      (instance != null &&
          (id == instance || id.startsWith('$instance._adb-tls-connect._tcp')));
}

// Wireless debugging and the legacy TCP listener can be on the same device.
// Never present a pairing port as a connection port.
List<Nearby> parseServices(String output) {
  final hosts = <String, Nearby>{};
  final service = RegExp(
    r'^(.+?)\s+_adb(-tls-pairing|-tls-connect)?\._tcp(?:\.local)?\.?\s+(\S+)$',
  );
  for (final line in const LineSplitter().convert(output)) {
    final match = service.firstMatch(line.trim());
    if (match == null) continue;
    final address = validAddress(match[3]!);
    if (address == null) continue;
    final host = address.split(':').first;
    final entry = hosts.putIfAbsent(host, () => Nearby(host));
    switch (match[2]) {
      case '-tls-pairing':
        entry.pairing = address;
      case '-tls-connect':
        entry.tls = address;
        entry.instance = match[1];
      default:
        entry.legacy = address;
    }
  }
  return hosts.values.toList();
}

class DeviceInfo {
  DeviceInfo(this.data);
  final Map<String, String> data;
  String operator [](String key) => data[key] ?? '—';
  String title(Device device) => data['name'] ?? data['model'] ?? device.model;
  bool get isWatch => this['form'].contains('watch');
  bool get isTablet => this['form'].contains('tablet');

  factory DeviceInfo.parse(String output) {
    final data = <String, String>{};
    for (final line in const LineSplitter().convert(output)) {
      final split = line.indexOf('=');
      if (split < 1) continue;
      final value = line.substring(split + 1).trim();
      if (value.isNotEmpty) data[line.substring(0, split)] = value;
    }
    final level = int.tryParse(data['level'] ?? '');
    final scale = int.tryParse(data['scale'] ?? '100') ?? 100;
    if (level != null && scale > 0 && level >= 0 && level <= scale) {
      data['battery'] = '${(level * 100 / scale).round()}%';
    }
    final free = int.tryParse(data['free'] ?? '');
    if (free != null && free >= 0) {
      data['storage'] = free >= 1048576
          ? '${(free / 1048576).toStringAsFixed(1)} GiB'
          : '${(free / 1024).round()} MiB';
    }
    return DeviceInfo(data);
  }
}

// Static Android shell code only. No user or network values are interpolated.
const inspectCommand = r'''
echo "name=$(getprop ro.product.marketname)"
echo "brand=$(getprop ro.product.manufacturer)"
echo "model=$(getprop ro.product.model)"
echo "form=$(getprop ro.build.characteristics)"
echo "release=$(getprop ro.build.version.release)"
echo "sdk=$(getprop ro.build.version.sdk)"
echo "abi=$(getprop ro.product.cpu.abi)"
dumpsys battery 2>/dev/null | awk '/^ *level:/ {print "level="$2} /^ *scale:/ {print "scale="$2}'
df -k /data 2>/dev/null | awk 'NR==2 {print "free="$4}'
wm size 2>/dev/null | awk '/size:/ {print "resolution="$NF}'
''';
