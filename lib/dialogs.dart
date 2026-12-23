import 'dart:io';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'adb.dart';
import 'apk.dart';
import 'devices.dart';
import 'session.dart';
import 'style.dart';

Future<void> explain(BuildContext context) => showDialog<void>(
  context: context,
  builder: (ctx) => AlertDialog(
    title: const Text('无线连接指南', style: heading),
    scrollable: true,
    content: const SizedBox(
      width: 450,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('1   开启无线调试', style: TextStyle(fontWeight: FontWeight.bold)),
          SizedBox(height: 6),
          Text(
            '将电脑和设备接入同一 Wi-Fi。在 Android 的开发者选项中开启「无线调试」，按设备提示允许当前网络。',
            style: note,
          ),
          gap,
          Text('2   首次使用时配对', style: TextStyle(fontWeight: FontWeight.bold)),
          SizedBox(height: 6),
          Text(
            '点开「使用配对码配对设备」，保持弹窗打开。在 AirAPK 点击「配对设备」，输入弹窗内的 IP、配对端口和 6 位配对码。',
            style: note,
          ),
          gap,
          Text('3   连接并选择 APK', style: TextStyle(fontWeight: FontWeight.bold)),
          SizedBox(height: 6),
          Text(
            '搜索局域网并点击「连接」，或手动填写无线调试主页的 IP 和连接端口。连接端口与配对端口通常不同。确认目标后拖入 APK 安装。',
            style: note,
          ),
          gap,
          Text(
            '搜不到设备时，请检查局域网权限、访客网络隔离或 VPN。仅连接你信任的设备，使用后可关闭无线调试。',
            style: note,
          ),
        ],
      ),
    ),
    actions: [
      FilledButton(
        onPressed: () => Navigator.pop(ctx),
        child: const Text('知道了'),
      ),
    ],
  ),
);

Future<void> history(BuildContext context, Session s) => showDialog<void>(
  context: context,
  builder: (ctx) => AlertDialog(
    title: const Text('操作记录', style: heading),
    content: SizedBox(
      width: 540,
      height: 360,
      child: ListenableBuilder(
        listenable: s,
        builder: (_, _) => ListView.separated(
          itemCount: s.entries.length,
          separatorBuilder: (_, _) => const Divider(height: 24),
          itemBuilder: (_, i) {
            final item = s.entries[i];
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(item.time.toString().substring(11, 19), style: note),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SelectableText(
                        item.message,
                        style: TextStyle(
                          color: item.error ? errorColor : ink,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (item.detail.isNotEmpty)
                        SelectableText(item.detail, style: note),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('关闭')),
    ],
  ),
);

Future<void> settings(BuildContext context, Session s) async {
  String? failure;
  await showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, rebuild) {
        Future<void> choose(bool auto) async {
          try {
            final file = auto
                ? null
                : await openFile(
                    acceptedTypeGroups: Platform.isWindows
                        ? [
                            const XTypeGroup(label: 'ADB', extensions: ['exe']),
                          ]
                        : const [],
                  );
            if (!auto && file == null) return;
            if (file != null && file.name.toLowerCase() != binary) {
              throw AirError('请选择 $binary');
            }
            if (!ctx.mounted) return;
            final ok = await s.start(file: file?.path, auto: auto);
            if (!ctx.mounted) return;
            if (ok) {
              Navigator.pop(ctx);
            } else {
              rebuild(() => failure = s.entries.first.message);
            }
          } catch (e) {
            if (ctx.mounted) rebuild(() => failure = e.toString());
          }
        }

        return ListenableBuilder(
          listenable: s,
          builder: (_, _) => AlertDialog(
            scrollable: true,
            title: const Text('ADB 设置', style: heading),
            content: SizedBox(
              width: 440,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.ready
                        ? 'Android SDK Platform-Tools   ${s.version}'
                        : '尚未检测到 ADB',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  if (s.path.isNotEmpty) SelectableText(s.path, style: note),
                  gap,
                  Text(
                    '如需手动配置，请下载并解压官方 Platform-Tools，选择其中的 $binary 文件。',
                    style: note,
                  ),
                  TextButton.icon(
                    onPressed: () async {
                      final url = Uri.https(
                        'developer.android.com',
                        '/tools/releases/platform-tools',
                      );
                      try {
                        if (await launchUrl(url)) return;
                      } catch (_) {}
                      if (ctx.mounted) rebuild(() => failure = '请在浏览器打开 $url');
                    },
                    icon: const Icon(Icons.open_in_new, size: 16),
                    label: const Text('打开官方下载页'),
                  ),
                  if (failure != null)
                    Text(failure!, style: const TextStyle(color: errorColor)),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: s.idle ? () => Navigator.pop(ctx) : null,
                child: const Text('关闭'),
              ),
              OutlinedButton(
                onPressed: s.idle ? () => choose(true) : null,
                child: const Text('自动检测'),
              ),
              FilledButton(
                onPressed: s.idle ? () => choose(false) : null,
                child: const Text('选择 ADB'),
              ),
            ],
          ),
        );
      },
    ),
  );
}

Widget addressFields(
  TextEditingController ip,
  TextEditingController port, {
  required bool enabled,
  bool pairing = false,
  String? Function(String host)? lookup,
}) {
  return Row(
    children: [
      Expanded(
        flex: 7,
        child: TextField(
          controller: ip,
          enabled: enabled,
          style: const TextStyle(fontSize: 14),
          decoration: const InputDecoration(
            labelText: 'IP 地址',
            hintText: '192.168.1.100',
          ),
          onChanged: (raw) {
            final address = validAddress(raw);
            if (address == null) {
              if (lookup != null) port.text = lookup(raw) ?? '';
              return;
            }
            ip.text = address.split(':').first;
            port.text = address.split(':').last;
          },
        ),
      ),
      const SizedBox(width: 10),
      Expanded(
        flex: 4,
        child: TextField(
          controller: port,
          enabled: enabled,
          style: const TextStyle(fontSize: 14),
          keyboardType: TextInputType.number,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(5),
          ],
          decoration: InputDecoration(
            labelText: pairing ? '配对端口' : '连接端口',
            hintText: pairing ? '37125' : '40261',
          ),
        ),
      ),
    ],
  );
}

class PairDialog extends StatefulWidget {
  const PairDialog({
    super.key,
    required this.session,
    required this.host,
    required this.port,
  });
  final Session session;
  final String host, port;
  @override
  State<PairDialog> createState() => _PairDialogState();
}

class _PairDialogState extends State<PairDialog> {
  late final ip = TextEditingController(text: widget.host);
  late final port = TextEditingController(text: widget.port);
  final code = TextEditingController();
  String? error;
  bool hidden = true;
  @override
  void dispose() {
    ip.dispose();
    port.dispose();
    code.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    final s = widget.session;
    if (!s.idle) return;
    final success = await s.pair(ip.text, port.text, code.text);
    if (!mounted) return;
    code.clear();
    if (success) {
      Navigator.pop(context, ip.text.trim());
    } else {
      setState(() => error = s.entries.first.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.session;
    return ListenableBuilder(
      listenable: s,
      builder: (_, _) => PopScope(
        canPop: s.idle,
        child: AlertDialog(
          scrollable: true,
          title: const Text('配对设备', style: heading),
          content: SizedBox(
            width: 390,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '在「无线调试」中点开「使用配对码配对设备」，填写弹窗中的地址、端口和配对码。请保持弹窗打开。',
                  style: note,
                ),
                const SizedBox(height: 24),
                addressFields(
                  ip,
                  port,
                  enabled: s.idle,
                  pairing: true,
                  lookup: (host) => s.portFor(host, pairing: true),
                ),
                gap,
                TextField(
                  controller: code,
                  enabled: s.idle,
                  obscureText: hidden,
                  autofocus: widget.port.isNotEmpty,
                  enableSuggestions: false,
                  autocorrect: false,
                  keyboardType: TextInputType.number,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(6),
                  ],
                  decoration: InputDecoration(
                    labelText: '6 位配对码',
                    suffixIcon: IconButton(
                      tooltip: hidden ? '显示' : '隐藏',
                      onPressed: () => setState(() => hidden = !hidden),
                      icon: Icon(
                        hidden
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                      ),
                    ),
                  ),
                  onSubmitted: (_) => submit(),
                ),
                if (error != null) ...[
                  gap,
                  Text(error!, style: const TextStyle(color: errorColor)),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: s.idle ? () => Navigator.pop(context) : null,
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: s.idle ? submit : null,
              child: Text(s.busy ?? '开始配对'),
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> confirmInstall(
  BuildContext context,
  Session s,
  Device device,
  Apk apk,
) async {
  final requiredSdk = int.tryParse(apk.meta['minSdkVersion'] ?? '');
  final sdk = int.tryParse(s.info?['sdk'] ?? '');
  final unsupported = sdk != null && requiredSdk != null && sdk < requiredSdk;
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      scrollable: true,
      title: const Text('确认安装', style: heading),
      content: SizedBox(
        width: 410,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(s.name, style: heading),
            Text(s.addressFor(device.id), style: note),
            const Divider(height: 30),
            Text(apk.name),
            SelectableText(
              '${apk.package}\n版本 ${apk.version}  ·  ${apk.displaySize}',
              style: note,
            ),
            gap,
            Text(
              unsupported
                  ? '此应用要求 API $requiredSdk 或更高版本，设备为 API $sdk。'
                  : '如设备已安装同签名应用，将尝试覆盖更新。请确认安装包来源可信。',
              style: unsupported ? const TextStyle(color: errorColor) : note,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: unsupported ? null : () => Navigator.pop(ctx, true),
          child: const Text('确认安装'),
        ),
      ],
    ),
  );
  if (confirmed == true && context.mounted) await s.install(device, apk);
}

Future<void> deviceDetails(BuildContext context, Session s, Device device) {
  final info = s.info;
  final fields = <String, String>{
    '设备名称': s.name,
    '厂商': info?['brand'] ?? '—',
    '型号': info?.data['model'] ?? device.model,
    '连接地址': s.addressFor(device.id),
    'Android 版本': info?['release'] ?? '—',
    'API 级别': info?['sdk'] ?? '—',
    '处理器架构': info?['abi'] ?? '—',
    '屏幕分辨率': info?['resolution'] ?? '—',
    '剩余电量': info?['battery'] ?? '—',
    '可用空间': info?['storage'] ?? '—',
  };
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      scrollable: true,
      title: const Text('设备详情', style: heading),
      content: SizedBox(
        width: 390,
        child: Column(
          children: [
            for (final field in fields.entries)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(width: 110, child: Text(field.key, style: note)),
                    Expanded(
                      child: SelectableText(
                        field.value,
                        style: const TextStyle(fontSize: 14),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('关闭'),
        ),
      ],
    ),
  );
}
