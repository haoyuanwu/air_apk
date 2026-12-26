import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'connections.dart';
import 'console.dart';
import 'dialogs.dart';
import 'session.dart';
import 'style.dart';
import 'workspace.dart';

void main(List<String> args) => runApp(
  AirApp(
    initialFile: args
        .where((p) => p.toLowerCase().endsWith('.apk'))
        .firstOrNull,
  ),
);

class AirApp extends StatelessWidget {
  const AirApp({super.key, this.session, this.initialFile});
  final Session? session;
  final String? initialFile;
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'AirAPK',
    theme: appTheme,
    home: Home(session: session, initialFile: initialFile),
  );
}

class Home extends StatefulWidget {
  const Home({super.key, this.session, this.initialFile});
  final Session? session;
  final String? initialFile;
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  late final Session s = widget.session ?? Session();
  final connectionKey = GlobalKey();
  bool consoleOpen = true;
  @override
  void initState() {
    super.initState();
    if (widget.session == null) {
      s.start().then((_) {
        if (mounted && widget.initialFile != null) s.open(widget.initialFile!);
      });
    }
  }

  @override
  void dispose() {
    if (widget.session == null) s.dispose();
    super.dispose();
  }

  Widget top(bool narrow) => Container(
    height: 70,
    padding: EdgeInsets.symmetric(horizontal: narrow ? 16 : 28),
    decoration: const BoxDecoration(
      color: Colors.white,
      border: Border(bottom: BorderSide(color: line)),
    ),
    child: Row(
      children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(11),
            gradient: const LinearGradient(
              colors: [Color(0xff0aab94), accent],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          child: const Icon(
            Icons.wifi_tethering_rounded,
            color: Colors.white,
            size: 26,
          ),
        ),
        const SizedBox(width: 11),
        const Text(
          'AirAPK',
          style: TextStyle(
            fontFamily: 'Segoe UI',
            fontWeight: FontWeight.w800,
            fontSize: 23,
            letterSpacing: -.7,
            color: ink,
          ),
        ),
        if (!narrow) ...[
          const SizedBox(width: 16),
          const SizedBox(height: 18, child: VerticalDivider(width: 1)),
          const SizedBox(width: 16),
          const Text('无线安装助手', style: TextStyle(color: muted, fontSize: 14)),
        ],
        const Spacer(),
        Tooltip(
          message: s.ready ? 'ADB ${s.version}\n${s.path}' : '点击设置选择 ADB',
          child: Row(
            children: [
              dot(s.ready ? accent : Colors.orange),
              const SizedBox(width: 7),
              Text(
                s.ready
                    ? 'ADB 就绪'
                    : s.busy != null
                    ? '检测中'
                    : '未配置',
                style: note,
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        IconButton(
          tooltip: consoleOpen ? '隐藏控制台' : '显示控制台',
          onPressed: () => setState(() => consoleOpen = !consoleOpen),
          icon: Icon(
            Icons.terminal_rounded,
            color: consoleOpen ? accent : muted,
            size: 21,
          ),
        ),
        IconButton(
          tooltip: '连接指南',
          onPressed: () => explain(context),
          icon: const Icon(Icons.help_outline_rounded, color: muted, size: 21),
        ),
        IconButton(
          tooltip: 'ADB 设置',
          onPressed: s.idle ? () => settings(context, s) : null,
          icon: const Icon(Icons.settings_outlined, color: muted, size: 21),
        ),
      ],
    ),
  );

  Widget bottom() {
    final entry = s.entries.firstOrNull;
    final error = entry?.error == true;
    return Material(
      color: Colors.white,
      child: InkWell(
        onTap: () => history(context, s),
        child: Container(
          height: 46,
          padding: const EdgeInsets.symmetric(horizontal: 22),
          decoration: const BoxDecoration(
            border: Border(top: BorderSide(color: line)),
          ),
          child: Row(
            children: [
              if (!s.idle)
                const SizedBox.square(
                  dimension: 15,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else
                Icon(
                  error
                      ? Icons.error_outline_rounded
                      : Icons.check_circle_outline_rounded,
                  color: error ? errorColor : accent,
                  size: 17,
                ),
              const SizedBox(width: 9),
              Expanded(
                child: label(
                  s.busy ?? entry?.message ?? '正在启动',
                  style: note.copyWith(
                    color: error && s.idle ? errorColor : muted,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              const Icon(Icons.history_rounded, color: muted, size: 17),
              const SizedBox(width: 7),
              const Text('操作记录', style: note),
              const Icon(Icons.chevron_right_rounded, color: muted, size: 17),
            ],
          ),
        ),
      ),
    );
  }

  Widget content(BoxConstraints box) {
    final narrow = box.maxWidth < 840;
    final height = narrow ? 548.0 : (box.maxHeight - 48).clamp(536.0, 700.0);
    final connection = Connections(s, key: connectionKey);
    final workspace = Column(
      children: [
        SizedBox(height: 208, child: Overview(s)),
        const SizedBox(height: 18),
        Expanded(child: Installer(s)),
      ],
    );
    return SingleChildScrollView(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1200),
          child: Padding(
            padding: EdgeInsets.all(narrow ? 16 : 24),
            child: narrow
                ? Column(
                    children: [
                      SizedBox(height: 480, child: connection),
                      gap,
                      SizedBox(height: height, child: workspace),
                    ],
                  )
                : SizedBox(
                    height: height,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(
                          width: math.min(
                            410,
                            math.max(332, box.maxWidth * .365),
                          ),
                          child: connection,
                        ),
                        const SizedBox(width: 20),
                        Expanded(child: workspace),
                      ],
                    ),
                  ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: s,
    builder: (_, _) => Scaffold(
      body: Column(
        children: [
          top(MediaQuery.sizeOf(context).width < 640),
          Expanded(child: LayoutBuilder(builder: (_, box) => content(box))),
          if (consoleOpen)
            SizedBox(
              height: 280,
              child: ShellConsole(
                adbPath: s.ready ? s.path : null,
                deviceId: s.target?.id,
                onClose: () => setState(() => consoleOpen = false),
              ),
            ),
          bottom(),
        ],
      ),
    ),
  );
}
