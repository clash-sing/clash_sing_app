import 'dart:io';

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/desktop/desktop_shortcuts.dart';
import 'package:clash_sing_app/src/desktop/mac_desktop_channel.dart';
import 'package:clash_sing_app/src/desktop/mac_menu_titles.dart';
import 'package:clash_sing_app/src/desktop/mac_scrollbars.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Mac 屏幕顶部的菜单：原生文件里有哪几项、每一项在三种界面语言里的写法。
void main() {
  final xib = File('macos/Runner/Base.lproj/MainMenu.xib').readAsStringSync();
  final mainMenu = xib.substring(xib.indexOf('systemMenu="main"'), xib.indexOf('<window '));

  /// 菜单里的项，按出现的先后：文字、快捷键（没有时是空）。
  final items = [
    for (final m in RegExp(r'<menuItem ([^>]*)>').allMatches(mainMenu))
      if (RegExp(r'\btitle="([^"]*)"').firstMatch(m[1]!) case final title?)
        (title[1]!, RegExp(r'keyEquivalent="([^"]*)"').firstMatch(m[1]!)?[1] ?? ''),
  ];
  final titles = [for (final (title, _) in items) title];

  test('菜单的顺序：Clash Sing、文件、编辑、显示、窗口、帮助', () {
    const bar = ['Clash Sing', 'File', 'Edit', 'View', 'Window', 'Help'];
    expect(titles.where(bar.contains), bar);
  });

  test('「文件」里能添加订阅、关窗口，「帮助」里能打开使用帮助', () {
    final file = items.sublist(titles.indexOf('File') + 1, titles.indexOf('Edit'));
    expect(file, [('Add Subscription…', 'n'), ('Connect or Disconnect', '&#13;'), ('Close', 'w')]);
    expect(items.sublist(titles.indexOf('Help') + 1), [('Clash Sing Help', '?')]);
  });

  test('「编辑」里只有用得上的项；⌘F 没有被菜单占走', () {
    final edit = titles.sublist(titles.indexOf('Edit') + 1, titles.indexOf('View'));
    expect(edit, ['Undo', 'Redo', 'Cut', 'Copy', 'Paste', 'Paste and Match Style', 'Delete', 'Select All', 'Search Proxies or Logs']);
    // 进出全屏是 ⌃⌘F，⌘F 只归应用里的搜索
    expect([for (final (title, key) in items) if (key == 'f') title], ['Search Proxies or Logs', 'Enter Full Screen']);
  });

  test('「显示」里能换到每一页、测延迟；键和应用里认的一样', () {
    final view = items.sublist(titles.indexOf('View') + 1, titles.indexOf('Window'));
    expect(view, [
      ('Home', '1'),
      ('Proxies', '2'),
      ('Subscriptions', '3'),
      ('Rules', '4'),
      ('Settings', '5'),
      ('Logs', '6'),
      ('Test Latency', 'r'),
      ('Enter Full Screen', 'f'),
    ]);
  });

  test('菜单里每个应用自己的命令，都是应用认得的', () {
    final names = [
      for (final m in RegExp(r'<menuItem [^>]*identifier="([^"]*)"[^>]*>\s*<connections>\s*<action selector="runCommand:"').allMatches(mainMenu))
        m[1],
    ];
    expect(names, ['togglePower', 'search', 'home', 'proxies', 'subscriptions', 'rules', 'settings', 'openLogs', 'testLatency']);
    expect(RegExp('selector="runCommand:"').allMatches(mainMenu), hasLength(names.length));
    expect(DesktopCommand.values.map((c) => c.name), containsAll(names));
  });

  test('每个菜单项的动作都接得上：AppDelegate 里有，或者是系统的', () {
    final delegate = File('macos/Runner/AppDelegate.swift').readAsStringSync();
    for (final m in RegExp(r'<action selector="([^":]*):" target="Voe-Tx-rLC"').allMatches(mainMenu)) {
      expect(delegate, contains('@IBAction func ${m[1]}('), reason: m[1]);
    }
    for (final name in ['openSettings', 'addSubscription', 'openHelp', 'runCommand']) {
      expect(mainMenu, contains('<action selector="$name:" target="Voe-Tx-rLC"'), reason: name);
    }
  });

  test('写明了支持的语言：系统自己写的那几项（进出全屏、听写、打开文件的窗口）才会是中文', () {
    final plist = File('macos/Runner/Info.plist').readAsStringSync();
    final languages = RegExp(r'<key>CFBundleLocalizations</key>\s*<array>(.*?)</array>', dotAll: true).firstMatch(plist)?[1];
    expect(RegExp('<string>(.*?)</string>').allMatches(languages ?? '').map((m) => m[1]), ['en', 'zh-Hans', 'zh-Hant']);
  });

  group('文字跟着界面语言', () {
    Future<Map<String, String>> of(Locale locale) async => macMenuTitles(await S.delegate.load(locale));

    test('菜单里的每一项都有翻译，没有多出来的；英文和原生文件里写的一样', () async {
      final en = await of(const Locale('en'));
      // 「Clash Sing」是应用名；进出全屏那一项系统自己写；连接那一项跟着连接状态换（见 TrayBinding）
      expect(en.keys.toSet(), titles.toSet()..removeAll(['Clash Sing', 'Enter Full Screen', 'Connect or Disconnect']));
      for (final MapEntry(:key, :value) in en.entries) {
        expect(value, key);
      }
    });

    test('简体、繁体：没有一项还是英文', () async {
      for (final locale in const [Locale('zh'), Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant')]) {
        final all = await of(locale);
        for (final MapEntry(:key, :value) in all.entries) {
          expect(value, matches(RegExp(r'[\u4e00-\u9fff]')), reason: '$locale $key');
        }
      }
      expect((await of(const Locale('zh')))['Add Subscription…'], '添加订阅…');
    });

    test('繁体的省略号用系统菜单里的「⋯」；帮助那一项和它上面的菜单同一个词', () async {
      final hant = await of(const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'));
      expect(hant.values.where((v) => v.contains('…')), isEmpty);
      expect(hant['Settings…'], '設定⋯');
      expect(hant['Clash Sing Help'], 'Clash Sing ${hant['Help']}');
      final zh = await of(const Locale('zh'));
      expect(zh['Clash Sing Help'], 'Clash Sing ${zh['Help']}');
    });
  });

  group('原生侧来的消息', () {
    final channel = MacDesktopChannel.instance;

    test('菜单里点了应用自己的命令：转给界面', () async {
      final got = <DesktopCommand>[];
      channel.attach(
        onOpenSettings: () async {},
        onAddSubscription: () async {},
        onOpenHelp: () async {},
        onMenuCommand: (command) async => got.add(command),
        onPrepareForTerminate: () async => null,
      );
      await channel.handleCall(const MethodCall('onMenuCommand', 'testLatency'));
      expect(got, [DesktopCommand.testLatency]);
    }, skip: !Platform.isMacOS);

    test('系统的「显示滚动条」变了：记下来', () async {
      addTearDown(() => macScrollbarsAlwaysShown.value = false);
      await channel.handleCall(const MethodCall('onScrollbarsAlwaysShown', true));
      expect(macScrollbarsAlwaysShown.value, isTrue);
      await channel.handleCall(const MethodCall('onScrollbarsAlwaysShown', false));
      expect(macScrollbarsAlwaysShown.value, isFalse);
    });
  });

  testWidgets('换菜单文字没换成：下次同样的文字再送一遍；换成以后不重复送', (tester) async {
    const wire = MethodChannel('com.clashsing.desktop');
    final messenger = tester.binding.defaultBinaryMessenger;
    var sent = 0;
    var broken = true;
    messenger.setMockMethodCallHandler(wire, (call) async {
      if (call.method != 'setMenuTitles') return null;
      sent++;
      if (broken) throw PlatformException(code: 'failed');
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(wire, null));
    const titles = {'File': '文件'};
    await MacDesktopChannel.instance.setMenuTitles(titles);
    expect(sent, 1);
    broken = false;
    await MacDesktopChannel.instance.setMenuTitles(titles);
    expect(sent, 2);
    await MacDesktopChannel.instance.setMenuTitles(titles);
    expect(sent, 2);
  }, skip: !Platform.isMacOS);
}
