import 'package:desktop_drop/desktop_drop.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';

import 'dialogs.dart';
import 'session.dart';
import 'style.dart';

class Overview extends StatelessWidget {
  const Overview(this.s, {super.key});
  final Session s;

  Widget metric(IconData icon, String title, String value) => Expanded(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 15, color: const Color(0xff91c4c7)),
            const SizedBox(width: 6),
            Flexible(
              child: label(
                title,
                style: const TextStyle(fontSize: 12, color: Color(0xffb6ced4)),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        label(
          value,
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: Colors.white,
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final device = s.target;
    final active = device != null;
    final info = s.info;
    final address = active ? s.addressFor(device.id) : '';
    final model = info?.data['model'];
    final sdk = info?.data['sdk'];
    final sub = active
        ? [if (model != null && s.name != model) model, address].join('  ·  ')
        : '在设备列表中选择或连接一台设备';
    final fg = active ? const Color(0xff88efd3) : const Color(0xffc2d8de);
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: const LinearGradient(
          colors: [Color(0xff142b40), Color(0xff104650)],
          begin: Alignment.bottomLeft,
          end: Alignment.topRight,
        ),
      ),
      child: Stack(
        children: [
          Positioned(
            top: 14,
            right: 16,
            child: CustomPaint(
              size: const Size(110, 104),
              painter: DeviceArt(
                info?.isWatch == true,
                active,
                tablet: info?.isTablet == true,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 14, 22, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    dot(fg),
                    const SizedBox(width: 8),
                    Text(
                      active ? '已连接' : '等待连接',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: fg,
                      ),
                    ),
                    if (active) ...[
                      const SizedBox(width: 8),
                      IconButton(
                        tooltip: '刷新设备信息',
                        onPressed: s.idle ? () => s.select(device) : null,
                        icon: const Icon(Icons.refresh_rounded, size: 17),
                        color: Colors.white70,
                        constraints: const BoxConstraints.tightFor(
                          width: 32,
                          height: 32,
                        ),
                        padding: EdgeInsets.zero,
                        visualDensity: VisualDensity.compact,
                      ),
                      TextButton(
                        onPressed: () => deviceDetails(context, s, device),
                        style: TextButton.styleFrom(
                          foregroundColor: Colors.white70,
                          minimumSize: const Size(44, 30),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                        ),
                        child: const Text('详情', style: TextStyle(fontSize: 12)),
                      ),
                      if (s.wireless(device.id))
                        TextButton(
                          onPressed: s.idle ? s.disconnect : null,
                          style: TextButton.styleFrom(
                            foregroundColor: Colors.white70,
                            minimumSize: const Size(44, 30),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                          ),
                          child: const Text(
                            '断开',
                            style: TextStyle(fontSize: 12),
                          ),
                        ),
                    ] else
                      const SizedBox(height: 32),
                  ],
                ),
                const SizedBox(height: 5),
                Padding(
                  padding: const EdgeInsets.only(right: 92),
                  child: label(
                    s.name,
                    style: const TextStyle(
                      fontSize: 24,
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Padding(
                  padding: const EdgeInsets.only(right: 86),
                  child: label(
                    sub,
                    style: const TextStyle(
                      color: Color(0xffc0d7dc),
                      fontSize: 13,
                    ),
                  ),
                ),
                const Spacer(),
                const Divider(color: Color(0x33ffffff)),
                gap,
                Row(
                  children: [
                    metric(
                      Icons.android_rounded,
                      'Android',
                      sdk == null
                          ? (info?['release'] ?? '—')
                          : '${info?['release']} · API $sdk',
                    ),
                    metric(
                      Icons.battery_charging_full_rounded,
                      '电量',
                      info?['battery'] ?? '—',
                    ),
                    metric(
                      Icons.storage_rounded,
                      '可用空间',
                      info?['storage'] ?? '—',
                    ),
                    metric(Icons.memory_rounded, 'CPU 架构', info?['abi'] ?? '—'),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class Installer extends StatefulWidget {
  const Installer(this.session, {super.key});
  final Session session;
  @override
  State<Installer> createState() => _InstallerState();
}

class _InstallerState extends State<Installer> {
  bool hovering = false;
  Session get s => widget.session;
  Future<void> browse() async {
    try {
      final file = await openFile(
        acceptedTypeGroups: [
          const XTypeGroup(label: 'Android APK', extensions: ['apk']),
        ],
      );
      if (file != null && mounted) await s.open(file.path);
    } catch (e) {
      s.failure(e);
    }
  }

  Widget dropZone() {
    final apk = s.apk;
    return DropTarget(
      enable: s.idle,
      onDragEntered: (_) => setState(() => hovering = true),
      onDragExited: (_) => setState(() => hovering = false),
      onDragDone: (event) {
        setState(() => hovering = false);
        if (event.files.length != 1) {
          s.log('请一次拖入一个 APK 文件', error: true);
          return;
        }
        s.open(event.files.single.path);
      },
      child: CustomPaint(
        foregroundPainter: DashBorder(hovering),
        child: Material(
          color: hovering ? mint : const Color(0xfff7fafb),
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: s.idle ? browse : null,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: apk == null
                    ? Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 54,
                            height: 54,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(16),
                              color: mint,
                            ),
                            child: const Icon(
                              Icons.file_upload_outlined,
                              size: 32,
                              color: accent,
                            ),
                          ),
                          const SizedBox(height: 13),
                          const Text(
                            '拖放 APK 文件到这里',
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 16,
                            ),
                          ),
                          const SizedBox(height: 6),
                          const Text.rich(
                            TextSpan(
                              text: '或点击 ',
                              style: note,
                              children: [
                                TextSpan(
                                  text: '选择文件',
                                  style: TextStyle(
                                    color: accent,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      )
                    : Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.android_rounded,
                            size: 34,
                            color: accent,
                          ),
                          const SizedBox(height: 6),
                          label(
                            apk.name,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 4),
                          label(apk.package, style: note),
                          label(
                            '版本 ${apk.version}  ·  ${apk.displaySize}',
                            style: note,
                          ),
                        ],
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final selected = s.apk != null;
    return panel(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(child: Text('安装 APK', style: heading)),
              if (selected)
                TextButton.icon(
                  onPressed: s.idle ? s.clearFile : null,
                  icon: const Icon(Icons.close_rounded, size: 16),
                  label: const Text('移除'),
                  style: TextButton.styleFrom(
                    minimumSize: const Size(48, 26),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                )
              else
                const Text('单文件 .apk', style: note),
            ],
          ),
          gap,
          Expanded(child: dropZone()),
          gap,
          FilledButton.icon(
            onPressed: s.canInstall
                ? () => confirmInstall(context, s, s.target!, s.apk!)
                : null,
            style: FilledButton.styleFrom(
              minimumSize: const Size(100, 46),
              disabledBackgroundColor: const Color(0xffe4eaee),
              disabledForegroundColor: const Color(0xff758798),
            ),
            icon: const Icon(Icons.install_mobile_rounded, size: 20),
            label: Text(s.busy?.startsWith('正在安装') == true ? '安装中…' : '安装到设备'),
          ),
        ],
      ),
    );
  }
}
