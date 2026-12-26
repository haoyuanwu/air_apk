import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'console_io.dart';
import 'style.dart';

/// Cross-platform embedded shell console (macOS / Windows).
class ShellConsole extends StatefulWidget {
  const ShellConsole({super.key, this.adbPath, this.deviceId, this.onClose});
  final String? adbPath;
  final String? deviceId;
  final VoidCallback? onClose;
  @override
  State<ShellConsole> createState() => _ShellConsoleState();
}

class _ShellConsoleState extends State<ShellConsole> {
  final input = TextEditingController();
  final scroll = ScrollController();
  final focus = FocusNode();
  final inputFocus = FocusNode();
  final lines = <_Line>[];
  final histories = <String?, List<String>>{};
  String? device;
  bool get remote => device != null;
  bool get available => widget.adbPath != null && widget.deviceId != null;
  bool get stale => remote && (!available || widget.deviceId != device);
  List<String> get history => histories.putIfAbsent(device, () => []);
  int historyIndex = -1;
  int generation = 0;
  Process? process;
  StreamSubscription<String>? outSub;
  StreamSubscription<String>? errSub;
  int exitCode = 0;
  bool running = false;
  late String cwd = _defaultCwd();

  static String _defaultCwd() {
    final home =
        Platform.environment[Platform.isWindows ? 'USERPROFILE' : 'HOME'];
    if (home != null && Directory(home).existsSync()) return home;
    return Directory.current.path;
  }

  String get shellLabel => Platform.isWindows ? 'cmd.exe' : '/bin/sh';

  @override
  void dispose() {
    _kill();
    input.dispose();
    scroll.dispose();
    focus.dispose();
    inputFocus.dispose();
    super.dispose();
  }

  void _append(String text, {bool error = false, bool command = false}) {
    if (!mounted) return;
    setState(() {
      lines.add(_Line(text, error: error, command: command));
      if (lines.length > 2000) lines.removeRange(0, lines.length - 2000);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!scroll.hasClients) return;
      scroll.animateTo(
        scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 80),
        curve: Curves.easeOut,
      );
    });
  }

  void _kill() {
    generation++;
    outSub?.cancel();
    errSub?.cancel();
    outSub = null;
    errSub = null;
    process?.kill(ProcessSignal.sigterm);
    process = null;
  }

  void _select(String? id) {
    if (running || id == device) return;
    setState(() {
      device = id;
      historyIndex = -1;
    });
    inputFocus.requestFocus();
  }

  Future<void> run() async {
    final raw = input.text.trim();
    if (raw.isEmpty || running) return;
    if (stale) {
      _append('设备已断开或更换，请重新选择设备 Shell。', error: true);
      return;
    }
    if (remote &&
        RegExp(r'^adb(?:\.exe)?(?:\s|$)', caseSensitive: false).hasMatch(raw)) {
      _append('设备 Shell 直接输入 Android 命令，无需添加 adb shell。', error: true);
      return;
    }
    final current = ++generation;
    final command = consoleCommand(
      raw,
      adbPath: widget.adbPath,
      deviceId: device,
    );
    input.clear();
    history.remove(raw);
    history.insert(0, raw);
    if (history.length > 100) history.removeLast();
    historyIndex = -1;

    _append('[${device ?? shellLabel}] \$ $raw', command: true);
    setState(() => running = true);

    try {
      final proc = await Process.start(
        command.executable,
        command.args,
        workingDirectory: remote ? null : cwd,
        runInShell: false,
      );
      if (!mounted || current != generation) {
        proc.kill();
        return;
      }
      process = proc;
      unawaited(proc.stdin.close().catchError((Object _) {}));
      StreamSubscription<String> listen(Stream<List<int>> stream, bool error) =>
          consoleLines(
            stream,
            localWindows: Platform.isWindows && !remote,
          ).listen((line) {
            if (current == generation) _append(line, error: error);
          });
      outSub = listen(proc.stdout, false);
      errSub = listen(proc.stderr, true);
      final (code, _, _) = await (
        proc.exitCode,
        outSub!.asFuture<void>(),
        errSub!.asFuture<void>(),
      ).wait;
      if (!mounted || current != generation) return;
      outSub = null;
      errSub = null;
      setState(() {
        exitCode = code;
        running = false;
        process = null;
      });
      if (code != 0) {
        _append('进程退出，代码 $code', error: true);
      } else {
        _append('进程退出，代码 0');
      }
    } catch (e) {
      if (!mounted || current != generation) return;
      _kill();
      setState(() => running = false);
      _append('命令执行失败：$e', error: true);
    }
  }

  void _stop() {
    if (!running) return;
    _kill();
    setState(() => running = false);
    _append('已终止当前命令', error: true);
  }

  void _clear() {
    setState(() {
      lines.clear();
      exitCode = 0;
    });
  }

  void _onKey(KeyEvent event) {
    if (event is! KeyDownEvent) return;
    if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
      if (history.isEmpty) return;
      setState(() {
        historyIndex = (historyIndex + 1).clamp(0, history.length - 1);
        input.text = history[historyIndex];
        input.selection = TextSelection.collapsed(offset: input.text.length);
      });
    } else if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
      if (history.isEmpty) return;
      setState(() {
        historyIndex -= 1;
        if (historyIndex < 0) {
          historyIndex = -1;
          input.clear();
        } else {
          input.text = history[historyIndex];
          input.selection = TextSelection.collapsed(offset: input.text.length);
        }
      });
    }
  }

  Future<void> _pickCwd() async {
    final controller = TextEditingController(text: cwd);
    final next = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('工作目录', style: heading),
        content: SizedBox(
          width: 460,
          child: TextField(
            controller: controller,
            autofocus: true,
            decoration: const InputDecoration(
              labelText: '命令在该目录下执行',
              hintText: '/Users/name 或 C:\\Users\\name',
            ),
            onSubmitted: (v) => Navigator.pop(ctx, v.trim()),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('确定'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (next == null || next.isEmpty) return;
    final dir = Directory(next);
    if (!dir.existsSync()) {
      _append('目录不存在：$next', error: true);
      return;
    }
    setState(() => cwd = dir.absolute.path);
    _append('工作目录：$cwd', command: true);
  }

  @override
  Widget build(BuildContext context) {
    final mono = Platform.isWindows ? 'Consolas' : 'Menlo';
    return Container(
      decoration: const BoxDecoration(
        color: Color(0xff0f1c26),
        border: Border(top: BorderSide(color: line)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(builder: (_, box) => _toolbar(box.maxWidth < 675)),
          Expanded(
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
              child: ListView.builder(
                controller: scroll,
                itemCount: lines.length,
                itemBuilder: (_, i) {
                  final line = lines[i];
                  return SelectableText(
                    line.text.isEmpty ? ' ' : line.text,
                    style: TextStyle(
                      fontFamily: mono,
                      fontSize: 12.5,
                      height: 1.45,
                      color: line.command
                          ? const Color(0xff7dffc8)
                          : line.error
                          ? const Color(0xffff8f8a)
                          : const Color(0xffd5e2ea),
                    ),
                  );
                },
              ),
            ),
          ),
          _inputBar(mono),
        ],
      ),
    );
  }

  Widget _toolbar(bool narrow) {
    Widget mode(
      String text,
      String hint,
      bool selected,
      VoidCallback? action,
    ) => Tooltip(
      message: hint,
      child: TextButton(
        onPressed: running ? null : action,
        style: TextButton.styleFrom(
          minimumSize: const Size(0, 29),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          foregroundColor: selected
              ? const Color(0xff7dffc8)
              : const Color(0xffbbceda),
          disabledForegroundColor: const Color(0xff7893a2),
          backgroundColor: selected
              ? const Color(0xff204449)
              : Colors.transparent,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
        ),
        child: Text(text, style: const TextStyle(fontSize: 12)),
      ),
    );
    return Container(
      height: 42,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: const BoxDecoration(
        color: Color(0xff152633),
        border: Border(bottom: BorderSide(color: Color(0xff243846))),
      ),
      child: Row(
        children: [
          if (!narrow) ...[
            const Icon(
              Icons.terminal_rounded,
              size: 18,
              color: Color(0xff7dffc8),
            ),
            const SizedBox(width: 8),
            const Text(
              '命令控制台',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
                fontSize: 13,
              ),
            ),
            const SizedBox(width: 12),
          ],
          mode('本机', '使用 $shellLabel 在电脑上执行', !remote, () => _select(null)),
          mode(
            '设备 Shell',
            available ? '在 ${widget.deviceId} 上执行' : '请先连接并选择设备',
            remote && !stale,
            available ? () => _select(widget.deviceId) : null,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              stale ? '请重新选择设备' : device ?? '$shellLabel  ·  $cwd',
              style: TextStyle(
                color: stale
                    ? const Color(0xffff8f8a)
                    : const Color(0xff9fb6c4),
                fontSize: 11,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (!remote)
            TextButton(
              onPressed: _pickCwd,
              child: const Text(
                '目录',
                style: TextStyle(color: Color(0xff9fded4)),
              ),
            ),
          TextButton(
            onPressed: running ? null : _clear,
            child: const Text('清空', style: TextStyle(color: Color(0xff9fded4))),
          ),
          if (running)
            TextButton.icon(
              onPressed: _stop,
              icon: const Icon(
                Icons.stop_rounded,
                size: 16,
                color: Color(0xffff8f8a),
              ),
              label: const Text(
                '停止',
                style: TextStyle(color: Color(0xffff8f8a)),
              ),
            )
          else if (!narrow)
            TextButton.icon(
              onPressed: stale ? null : run,
              icon: const Icon(
                Icons.play_arrow_rounded,
                size: 16,
                color: Color(0xff7dffc8),
              ),
              label: const Text(
                '运行',
                style: TextStyle(color: Color(0xff7dffc8)),
              ),
            ),
          if (widget.onClose != null)
            IconButton(
              tooltip: '关闭控制台',
              onPressed: widget.onClose,
              icon: const Icon(
                Icons.close_rounded,
                size: 18,
                color: Color(0xff9fb6c4),
              ),
            ),
        ],
      ),
    );
  }

  Widget _inputBar(String mono) {
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
        decoration: const BoxDecoration(
          color: Color(0xff152633),
          border: Border(top: BorderSide(color: Color(0xff243846))),
        ),
        child: KeyboardListener(
          focusNode: focus,
          onKeyEvent: _onKey,
          child: Row(
            children: [
              Text(
                !remote && Platform.isWindows ? '>' : '\$',
                style: TextStyle(
                  fontFamily: mono,
                  color: const Color(0xff7dffc8),
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: input,
                  focusNode: inputFocus,
                  enabled: !running && !stale,
                  autofocus: true,
                  enableSuggestions: false,
                  autocorrect: false,
                  style: TextStyle(
                    fontFamily: mono,
                    color: Colors.white,
                    fontSize: 13.5,
                  ),
                  decoration: InputDecoration(
                    hintText: running
                        ? '命令执行中…'
                        : stale
                        ? '设备已断开或更换，请重新选择设备 Shell'
                        : remote
                        ? '输入 Android 命令，无需 adb shell 前缀'
                        : Platform.isWindows
                        ? '输入 Windows 命令，回车执行'
                        : '输入 shell 命令，回车执行',
                    hintStyle: const TextStyle(
                      color: Color(0xff6d8798),
                      fontSize: 13,
                    ),
                    filled: true,
                    fillColor: const Color(0xff0f1c26),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 12,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: Color(0xff2b4252)),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: Color(0xff2b4252)),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: accent),
                    ),
                  ),
                  onSubmitted: (_) => run(),
                ),
              ),
              const SizedBox(width: 10),
              FilledButton(
                onPressed: running
                    ? _stop
                    : stale
                    ? null
                    : run,
                style: FilledButton.styleFrom(
                  backgroundColor: running ? errorColor : accent,
                  minimumSize: const Size(88, 42),
                ),
                child: Text(running ? '停止' : '执行'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Line {
  const _Line(this.text, {this.error = false, this.command = false});
  final String text;
  final bool error;
  final bool command;
}
