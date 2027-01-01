import 'dart:io' show Platform;

import 'package:clash_sing_app/src/desktop/desktop_shortcuts.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 桌面的键盘命令：换页、添加订阅、搜节点、测速、连接或断开、看日志。
void main() {
  group('按键对应哪个命令', () {
    test('主修饰键加数字：换页', () {
      expect(desktopCommandFor(LogicalKeyboardKey.digit1, primary: true), DesktopCommand.home);
      expect(desktopCommandFor(LogicalKeyboardKey.digit2, primary: true), DesktopCommand.proxies);
      expect(desktopCommandFor(LogicalKeyboardKey.digit5, primary: true), DesktopCommand.settings);
      expect(desktopCommandFor(LogicalKeyboardKey.comma, primary: true), DesktopCommand.settings);
      expect(DesktopCommand.proxies.branch, 1);
      expect(DesktopCommand.settings.branch, 4);
      expect(DesktopCommand.openLogs.branch, isNull);
    });

    test('主修饰键加字母、回车', () {
      expect(desktopCommandFor(LogicalKeyboardKey.keyN, primary: true), DesktopCommand.addSubscription);
      expect(desktopCommandFor(LogicalKeyboardKey.keyF, primary: true), DesktopCommand.search);
      expect(desktopCommandFor(LogicalKeyboardKey.keyL, primary: true), DesktopCommand.openLogs);
      // 日志是侧栏的第六项：6 也认
      expect(desktopCommandFor(LogicalKeyboardKey.digit6, primary: true), DesktopCommand.openLogs);
      expect(desktopCommandFor(LogicalKeyboardKey.enter, primary: true), DesktopCommand.togglePower);
    });

    test('F5 不用修饰键；别的键不带主修饰键不是命令（打字不受影响）', () {
      expect(desktopCommandFor(LogicalKeyboardKey.f5, primary: false), DesktopCommand.testLatency);
      expect(desktopCommandFor(LogicalKeyboardKey.digit1, primary: false), isNull);
      expect(desktopCommandFor(LogicalKeyboardKey.keyF, primary: false), isNull);
      expect(desktopCommandFor(LogicalKeyboardKey.enter, primary: false), isNull);
    });

    test('带 Shift、Alt 的组合不认', () {
      expect(desktopCommandFor(LogicalKeyboardKey.keyN, primary: true, shift: true), isNull);
      expect(desktopCommandFor(LogicalKeyboardKey.digit1, primary: true, alt: true), isNull);
      expect(desktopCommandFor(LogicalKeyboardKey.f5, primary: false, shift: true), isNull);
    });

    test('写法：Windows 是 Ctrl+，macOS 是 ⌘', () {
      expect(desktopShortcutLabel(DesktopCommand.proxies, macOS: false), 'Ctrl+2');
      expect(desktopShortcutLabel(DesktopCommand.proxies, macOS: true), '⌘2');
      expect(desktopShortcutLabel(DesktopCommand.testLatency, macOS: false), 'F5');
    });

    // Mac 键盘上 F5 默认是系统功能键，要先按住 fn；⌘R 是 Mac 上「重新来一次」的习惯
    test('测延迟：macOS 用 ⌘R（F5 照样认），Windows 只有 F5', () {
      expect(desktopCommandFor(LogicalKeyboardKey.keyR, primary: true, macOS: true), DesktopCommand.testLatency);
      expect(desktopCommandFor(LogicalKeyboardKey.f5, primary: false, macOS: true), DesktopCommand.testLatency);
      expect(desktopCommandFor(LogicalKeyboardKey.keyR, primary: true, macOS: false), isNull);
      expect(desktopShortcutLabel(DesktopCommand.testLatency, macOS: true), '⌘R');
    });

    test('回车键：Windows 写 Enter，macOS 写 ⏎（↩ 会落到 emoji 字体，画成彩色的图）', () {
      expect(desktopShortcutLabel(DesktopCommand.togglePower, macOS: false), 'Ctrl+Enter');
      expect(desktopShortcutLabel(DesktopCommand.togglePower, macOS: true), '⌘⏎');
    });

    test('设置：macOS 写系统通用的 ⌘,；Windows 写 Ctrl+5', () {
      expect(desktopShortcutLabel(DesktopCommand.settings, macOS: true), '⌘,');
      expect(desktopShortcutLabel(DesktopCommand.settings, macOS: false), 'Ctrl+5');
    });

    test('返回上一页：macOS 上 ⌘. 也行', () {
      expect(backShortcutLabel(macOS: true), 'Esc / ⌘.');
      expect(backShortcutLabel(macOS: false), 'Esc');
    });
  });

  test('打开右键菜单（右键菜单那一层响应 Shift+F10）：Windows 写 Shift+F10，macOS 写 ⇧F10', () {
    expect(contextMenuShortcutLabel(macOS: false), 'Shift+F10');
    expect(contextMenuShortcutLabel(macOS: true), '⇧F10');
  });

  test('日志是侧栏的第六项：写法接着前五个（Ctrl+6），不写成另一个字母', () {
    expect(desktopShortcutLabel(DesktopCommand.openLogs, macOS: false), 'Ctrl+6');
    expect(desktopShortcutLabel(DesktopCommand.openLogs, macOS: true), '⌘6');
  });

  group('在主框架上听键', () {
    Future<List<DesktopCommand>> pump(WidgetTester tester) async {
      final got = <DesktopCommand>[];
      await tester.pumpWidget(
        MaterialApp(
          home: DesktopShortcuts(
            macOS: false,
            onCommand: got.add,
            child: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => showDialog<void>(context: context, builder: (_) => const AlertDialog(title: Text('dialog'))),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      );
      return got;
    }

    Future<void> ctrl(WidgetTester tester, LogicalKeyboardKey key) async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(key);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    }

    testWidgets('Ctrl+2、F5：回调对应的命令', (tester) async {
      final got = await pump(tester);
      await ctrl(tester, LogicalKeyboardKey.digit2);
      await tester.sendKeyEvent(LogicalKeyboardKey.f5);
      expect(got, [DesktopCommand.proxies, DesktopCommand.testLatency]);
    });

    testWidgets('开着对话框时不响应', (tester) async {
      final got = await pump(tester);
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await ctrl(tester, LogicalKeyboardKey.digit2);
      expect(got, isEmpty);
    });

    // ⌃⌘F 是系统的「进入全屏幕」：不拿来搜索，把键留给菜单栏
    testWidgets('macOS：⌘ 加上 ⌃ 的组合不响应，键也不吞掉', (tester) async {
      final got = <DesktopCommand>[];
      await tester.pumpWidget(
        MaterialApp(
          home: DesktopShortcuts(macOS: true, onCommand: got.add, child: const Scaffold()),
        ),
      );
      await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      expect(await tester.sendKeyDownEvent(LogicalKeyboardKey.keyF), isFalse);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.keyF);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      expect(got, isEmpty);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
      expect(got, [DesktopCommand.search]);
    });

    testWidgets('焦点在输入框里：Ctrl+Enter 不连接、不断开；别的命令照常', (tester) async {
      final got = <DesktopCommand>[];
      await tester.pumpWidget(
        MaterialApp(
          home: DesktopShortcuts(
            macOS: false,
            onCommand: got.add,
            child: const Scaffold(body: TextField(autofocus: true)),
          ),
        ),
      );
      await tester.pump();
      await ctrl(tester, LogicalKeyboardKey.enter);
      expect(got, isEmpty);
      await ctrl(tester, LogicalKeyboardKey.digit2);
      expect(got, [DesktopCommand.proxies]);
    });

    testWidgets('现在做不了的命令：不响应，键也不吞掉', (tester) async {
      final got = <DesktopCommand>[];
      await tester.pumpWidget(
        MaterialApp(
          home: DesktopShortcuts(
            macOS: false,
            unavailable: const {DesktopCommand.testLatency},
            onCommand: got.add,
            child: const Scaffold(),
          ),
        ),
      );
      expect(await tester.sendKeyEvent(LogicalKeyboardKey.f5), isFalse);
      desktopMenuCommands.add(DesktopCommand.testLatency);
      await tester.pump();
      await ctrl(tester, LogicalKeyboardKey.digit2);
      expect(got, [DesktopCommand.proxies]);
    });

    testWidgets('Mac 菜单栏里点的：和按键一样回调；开着对话框时不响应', (tester) async {
      final got = await pump(tester);
      desktopMenuCommands.add(DesktopCommand.togglePower);
      await tester.pump();
      expect(got, [DesktopCommand.togglePower]);
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      desktopMenuCommands.add(DesktopCommand.togglePower);
      await tester.pump();
      expect(got, hasLength(1));
    });

    // 窗口藏着的时候不出帧：连接状态变了，界面还没跟上，菜单的命令要按显示出来以后的状态做
    testWidgets('Mac 菜单栏里点的：等界面跟上最新的状态再执行', (tester) async {
      final got = <String>[];
      late StateSetter change;
      var phase = '连着';
      await tester.pumpWidget(
        MaterialApp(
          home: StatefulBuilder(
            builder: (context, setState) {
              change = setState;
              final now = phase;
              return DesktopShortcuts(macOS: false, onCommand: (_) => got.add(now), child: const Scaffold());
            },
          ),
        ),
      );
      change(() => phase = '断开');
      desktopMenuCommands.add(DesktopCommand.togglePower);
      await tester.pump();
      expect(got, ['断开']);
    });

    testWidgets('Mac 菜单栏里哪些能点：开着对话框时都不能，关掉以后恢复，做不了的一直不能', (tester) async {
      final messenger = tester.binding.defaultBinaryMessenger;
      const wire = MethodChannel('com.clashsing.desktop');
      final sent = <List<Object?>>[];
      messenger.setMockMethodCallHandler(wire, (call) async {
        if (call.method == 'setMenuCommands') sent.add(call.arguments as List<Object?>);
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(wire, null));
      await tester.pumpWidget(
        MaterialApp(
          home: DesktopShortcuts(
            macOS: true,
            unavailable: const {DesktopCommand.testLatency},
            onCommand: (_) {},
            child: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => showDialog<void>(context: context, builder: (_) => const AlertDialog(title: Text('dialog'))),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      );
      final all = [for (final c in DesktopCommand.values) if (c != DesktopCommand.testLatency) c.name];
      expect(sent.last, all);
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(sent.last, isEmpty);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(sent.last, all);
    }, skip: !Platform.isMacOS);

    testWidgets('部件撤掉以后不再听键', (tester) async {
      final got = await pump(tester);
      await tester.pumpWidget(const SizedBox());
      await ctrl(tester, LogicalKeyboardKey.digit2);
      expect(got, isEmpty);
    });
  });
}
