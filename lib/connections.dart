import 'package:flutter/material.dart';
import 'devices.dart';
import 'dialogs.dart';
import 'session.dart';
import 'style.dart';

class Connections extends StatefulWidget {
  const Connections(this.session, {super.key});
  final Session session;
  @override
  State<Connections> createState() => _ConnectionsState();
}

class _ConnectionsState extends State<Connections> {
  final ip = TextEditingController(), port = TextEditingController();
  bool manual = false;
  Session get s => widget.session;
  bool get enabled => s.ready && s.idle;
  @override
  void dispose() {
    ip.dispose();
    port.dispose();
    super.dispose();
  }

  Future<void> pair([Nearby? device]) async {
    final host = device?.host ?? (manual ? ip.text : '');
    final pairingPort = s.portFor(host, pairing: true);
    final result = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (_) =>
          PairDialog(session: s, host: host, port: pairingPort ?? ''),
    );
    if (!mounted || result == null) return;
    ip.text = result;
    if (s.target != null && s.addressFor(s.target!.id).startsWith('$result:')) {
      setState(() => manual = false);
    } else {
      port.text =
          s.nearby
              .where((n) => n.host == result)
              .firstOrNull
              ?.tls
              ?.split(':')
              .last ??
          '';
      setState(() => manual = true);
    }
  }

  Widget tab(bool isManual, String text, IconData icon) {
    final active = isManual == manual;
    return Expanded(
      child: Material(
        color: active ? Colors.white : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        elevation: active ? 1 : 0,
        shadowColor: const Color(0x33002030),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () => setState(() => manual = isManual),
          child: SizedBox(
            height: 36,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 17, color: active ? accent : muted),
                const SizedBox(width: 6),
                Text(
                  text,
                  style: TextStyle(
                    fontWeight: active ? FontWeight.w600 : FontWeight.normal,
                    color: active ? accent : muted,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget row({
    required String title,
    required String subtitle,
    required IconData icon,
    required String action,
    required VoidCallback tap,
    bool selected = false,
  }) {
    return Material(
      color: selected ? mint : Colors.white,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: selected ? const Color(0xff91d4c5) : line),
        borderRadius: BorderRadius.circular(12),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: enabled ? tap : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 15, horizontal: 12),
          child: Row(
            children: [
              Icon(icon, size: 23, color: selected ? accent : muted),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    label(
                      title,
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        color: ink,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 4),
                    label(subtitle, style: note.copyWith(fontSize: 12)),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              if (selected)
                const Icon(Icons.check_circle_rounded, color: accent, size: 20)
              else
                Text(
                  action,
                  style: const TextStyle(
                    color: accent,
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget connected(Device d) {
    final selected = d.id == s.target?.id;
    final watch = selected && s.info?.isWatch == true;
    return row(
      title: selected ? s.name : d.model,
      subtitle: s.addressFor(d.id),
      icon: watch ? Icons.watch_outlined : Icons.devices_rounded,
      selected: selected,
      action: '选用',
      tap: () => s.select(d),
    );
  }

  Widget nearby(Nearby d) {
    final address = d.address;
    final pairing = d.pairing != null;
    return row(
      title: pairing
          ? '等待配对'
          : d.tls != null
          ? '无线调试设备'
          : 'ADB 设备 · TCP',
      subtitle: (pairing ? d.pairing : address)!,
      icon: pairing ? Icons.pin_outlined : Icons.wifi_rounded,
      action: pairing ? '配对' : '连接',
      tap: () {
        if (pairing) {
          pair(d);
        } else {
          s.connect(d.host, address!.split(':').last);
        }
      },
    );
  }

  Widget search() {
    final rows = [...s.devices.map(connected), ...s.candidates.map(nearby)];
    return Column(
      children: [
        Row(
          children: [
            Expanded(child: Text('设备列表  ·  ${rows.length}', style: note)),
            TextButton.icon(
              onPressed: enabled ? s.search : null,
              icon: const Icon(Icons.refresh_rounded, size: 17),
              label: const Text('重新搜索', style: TextStyle(fontSize: 13)),
            ),
          ],
        ),
        Expanded(
          child: !s.ready || rows.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        s.ready ? Icons.radar_rounded : Icons.cable_rounded,
                        size: 46,
                        color: const Color(0xff80aea9),
                      ),
                      gap,
                      Text(
                        s.busy ?? (s.ready ? '没有发现设备' : '需要配置 ADB'),
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 8),
                      if (s.idle)
                        Text(
                          s.ready
                              ? '确认设备已开启无线调试，与电脑在同一网络，或切换到手动输入。'
                              : '请选择 Android SDK 中的 ADB 程序。',
                          textAlign: TextAlign.center,
                          style: note,
                        ),
                      if (!s.ready && s.idle) ...[
                        gap,
                        OutlinedButton(
                          onPressed: () => settings(context, s),
                          child: const Text('配置 ADB'),
                        ),
                      ],
                    ],
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.only(bottom: 8, right: 3),
                  itemCount: rows.length,
                  itemBuilder: (_, i) => rows[i],
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                ),
        ),
        if (s.discoveryError != null)
          Text(s.discoveryError!, style: note.copyWith(color: errorColor)),
      ],
    );
  }

  Widget form() => ListView(
    padding: const EdgeInsets.only(top: 24),
    children: [
      const Text('连接地址', style: TextStyle(fontWeight: FontWeight.w600)),
      const SizedBox(height: 8),
      const Text('输入 IP 后将自动填入已发现的端口。也可以粘贴无线调试主页的 IP:端口。', style: note),
      const SizedBox(height: 24),
      addressFields(
        ip,
        port,
        enabled: enabled,
        lookup: (host) => s.portFor(host),
      ),
      gap,
      FilledButton.icon(
        onPressed: enabled
            ? () async {
                final ok = await s.connect(ip.text, port.text);
                if (ok && mounted) setState(() => manual = false);
              }
            : null,
        icon: const Icon(Icons.link_rounded),
        label: const Text('连接设备'),
      ),
      gap,
      if (!s.ready)
        TextButton(
          onPressed: s.idle ? () => settings(context, s) : null,
          child: const Text('配置 ADB'),
        ),
      if (s.entries.firstOrNull?.error == true)
        Text(s.entries.first.message, style: note.copyWith(color: errorColor)),
    ],
  );

  @override
  Widget build(BuildContext context) {
    return panel(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('设备连接', style: heading),
          gap,
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: pale,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                tab(false, '搜索局域网', Icons.radar_rounded),
                tab(true, '手动输入', Icons.keyboard_alt_outlined),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Expanded(child: manual ? form() : search()),
          const Divider(),
          gap,
          const Text('首次连接？请先使用配对码配对', style: note),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: enabled ? () => pair() : null,
              icon: const Icon(Icons.add_link_rounded, size: 20),
              label: const Text('配对设备'),
            ),
          ),
        ],
      ),
    );
  }
}
