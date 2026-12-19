import 'dart:async';

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/global_settings/global_settings_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/db/append_rule_repository.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:drift/native.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/ui/append_rules/mobile/add_rule_inline.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/field_frame.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/noop_flutter_sing_box.dart';

final class _PickedFile extends PlatformFile {
  _PickedFile(this.path);

  @override
  final String path;

  @override
  String get name => path.split(r'\').last;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Settings extends GlobalSettingsCubit {
  _Settings() : super(vpnBloc: VpnBloc(singBox: NoopFlutterSingBox()), defaultUserAgentLoader: () async => '');

  void use(ProxyMode mode) => emit(state.copyWith(proxyMode: mode));
}

/// 系统的文件选择框：选中 [path]，为 null 是取消。
class _FakePicker extends FilePickerPlatform {
  String? path;
  List<String>? extensions;
  bool? locksWindow;
  String? title;
  int opened = 0;

  /// 给了就等它完成才返回：选择框还开着。
  Completer<void>? showing;

  @override
  Future<PlatformFile?> pickFile({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    int compressionQuality = 0,
    AndroidOptions androidOptions = const AndroidOptions(),
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async {
    extensions = allowedExtensions;
    title = dialogTitle;
    locksWindow = windowsOptions.lockParentWindow;
    opened++;
    await showing?.future;
    final picked = path;
    return picked == null ? null : _PickedFile(picked);
  }
}

/// 深蓝只留给「选中」，每页最多一个深蓝的动作。
Widget _app({ValueChanged<bool>? onOpenChanged, ValueChanged<AppendRuleEntry>? onAdded}) => BlocProvider<GlobalSettingsCubit>(
  create: (_) => _Settings(),
  child: MaterialApp(
  theme: lightTheme,
  localizationsDelegates: [S.delegate, ...GlobalMaterialLocalizations.delegates],
  supportedLocales: S.supportedLocales,
  locale: const Locale('zh'),
  home: Scaffold(
    body: SingleChildScrollView(
      child: AddRuleInline(profileId: null, joinBottom: false, onAdded: onAdded ?? (_) {}, onOpenChanged: onOpenChanged),
    ),
  ),
  ),
);

void main() {
  final opened = <AppDatabase>[];
  tearDown(() async {
    sl.reset();
    for (final db in opened) {
      await db.close();
    }
    opened.clear();
  });

  Future<void> pump(WidgetTester tester) async {
    // 添加规则的表单要一个规则仓库：给它一个内存库（建库要在真实事件循环里）
    await tester.runAsync(() async {
      final db = AppDatabase(NativeDatabase.memory());
      final rules = AppendRuleRepository(db: db);
      await rules.ready;
      sl.registerSingleton<AppendRuleRepository>(rules);
      opened.add(db);
    });
    await tester.pumpWidget(_app());
  }

  Future<void> typeRule(WidgetTester tester, String value) async {
    await tester.tap(find.byKey(const ValueKey('add-rule')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('rule-value')), value);
    await tester.pump();
  }

  testWidgets('规则落库以后页面已经不在了（保存完成前切了范围或离开）：仍然通知上层，配置才会更新', (tester) async {
    final added = <AppendRuleEntry>[];
    await pump(tester);
    await tester.pumpWidget(_app(onAdded: added.add));
    await typeRule(tester, 'example.com');
    final l10n = S.of(tester.element(find.byType(AddRuleInline)));
    await tester.tap(find.text(l10n.add).last);
    // 写库还没回来，这块表单就被撤掉了
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await tester.pump();
    expect(added, hasLength(1));
  });

  testWidgets('写库期间又提交了一次（按钮和键盘的完成键）：只写一条', (tester) async {
    final added = <AppendRuleEntry>[];
    await pump(tester);
    await tester.pumpWidget(_app(onAdded: added.add));
    await typeRule(tester, 'example.com');
    final l10n = S.of(tester.element(find.byType(AddRuleInline)));
    await tester.tap(find.text(l10n.add).last);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await tester.pump();
    expect(added, hasLength(1));
    expect(sl<AppendRuleRepository>().globalRules(), hasLength(1));
  });

  group('按程序的规则', () {
    final windows = TargetPlatformVariant.only(TargetPlatform.windows);
    final macOS = TargetPlatformVariant.only(TargetPlatform.macOS);
    final pick = find.byKey(const ValueKey('pick-program'));
    final note = find.byKey(const ValueKey('process-rule-note'));

    setUp(() {
      SettingsStorage.mockInit();
      CsSettingsStorage.mockInit();
    });

    Future<void> choose(WidgetTester tester, String type) async {
      await tester.ensureVisible(find.text(type));
      await tester.pumpAndSettle();
      await tester.tap(find.text(type));
      await tester.pumpAndSettle();
    }

    Future<void> open(WidgetTester tester, String type) async {
      await pump(tester);
      await tester.tap(find.byKey(const ValueKey('add-rule')));
      await tester.pumpAndSettle();
      await choose(tester, type);
    }

    String value(WidgetTester tester) =>
        tester.widget<TextField>(find.byKey(const ValueKey('rule-value'))).controller!.text;

    Future<List<String>> save(WidgetTester tester, String text) async {
      await tester.enterText(find.byKey(const ValueKey('rule-value')), text);
      await tester.tap(find.byKey(const ValueKey('rule-confirm')));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
      await tester.pumpAndSettle();
      return [for (final r in sl<AppendRuleRepository>().globalRules()) '${r.ruleType}=${r.value}'];
    }

    testWidgets('Windows：「选择程序」按类型填文件名或完整路径，取消时不改', (tester) async {
      final picker = _FakePicker();
      final old = FilePickerPlatform.instance;
      FilePickerPlatform.instance = picker;
      addTearDown(() => FilePickerPlatform.instance = old);
      await open(tester, '进程名');

      // 先留下一条错误提示：选完就没了
      await tester.tap(find.byKey(const ValueKey('rule-confirm')));
      await tester.pumpAndSettle();
      expect(tester.widget<FieldFrame>(find.byType(FieldFrame)).error, isTrue);
      picker.path = r'C:\Program Files\Example\example.exe';
      await tester.tap(pick);
      await tester.pumpAndSettle();
      expect(picker.extensions, ['exe']);
      // 不给标题时系统的选择框写英文
      expect(picker.title, '选择程序');
      // 选择框开着时不能回到窗口里切换类型
      expect(picker.locksWindow, isTrue);
      expect(value(tester), 'example.exe');
      // 接着打字是接在后面
      expect(tester.widget<TextField>(find.byKey(const ValueKey('rule-value'))).controller!.selection.baseOffset, 11);
      expect(tester.widget<FieldFrame>(find.byType(FieldFrame)).error, isFalse);

      await choose(tester, '进程路径');
      await tester.tap(pick);
      await tester.pumpAndSettle();
      expect(value(tester), r'C:\Program Files\Example\example.exe');

      picker.path = null;
      await tester.tap(pick);
      await tester.pumpAndSettle();
      expect(value(tester), r'C:\Program Files\Example\example.exe');

      // 换成「进程名」：只留文件名，不用重选（粘贴来的路径可能带着引号）
      await tester.enterText(find.byKey(const ValueKey('rule-value')), r'"C:\Program Files\Example\example.exe"');
      await choose(tester, '进程名');
      expect(value(tester), 'example.exe');

      await choose(tester, '域名');
      expect(pick, findsNothing);
    }, variant: windows);

    testWidgets('Windows：双击「选择程序」只开一个选择框，关掉后还能再开', (tester) async {
      final picker = _FakePicker()..showing = Completer<void>();
      final old = FilePickerPlatform.instance;
      FilePickerPlatform.instance = picker;
      addTearDown(() => FilePickerPlatform.instance = old);
      await open(tester, '进程名');

      await tester.tap(pick);
      await tester.tap(pick);
      await tester.pump();
      expect(picker.opened, 1);

      picker.showing!.complete();
      await tester.pumpAndSettle();
      await tester.tap(pick);
      await tester.pumpAndSettle();
      expect(picker.opened, 2);
    }, variant: windows);

    testWidgets('macOS：没有「选择程序」', (tester) async {
      await open(tester, '进程路径');
      expect(pick, findsNothing);
    }, variant: macOS);

    testWidgets('macOS：进程路径带着终端的反斜杠转义，换成「进程名」时是程序真正的名字', (tester) async {
      await open(tester, '进程路径');
      await tester.enterText(
        find.byKey(const ValueKey('rule-value')),
        r'/Applications/Google\ Chrome.app/Contents/MacOS/Google\ Chrome',
      );
      await choose(tester, '进程名');
      expect(value(tester), 'Google Chrome');
    }, variant: macOS);

    testWidgets('Windows 保存：去引号、补 .exe', (tester) async {
      await open(tester, '进程名');
      expect(await save(tester, ' "example" '), ['process_name=example.exe']);
    }, variant: windows);

    testWidgets('只有一对引号：按没填处理', (tester) async {
      await open(tester, '进程名');
      expect(await save(tester, '""'), isEmpty);
      expect(find.text(S.of(tester.element(find.byType(AddRuleInline))).pleaseInputRule), findsOneWidget);
    }, variant: windows);

    testWidgets('进程路径只写了文件名：报格式错误，不存', (tester) async {
      await open(tester, '进程路径');
      expect(await save(tester, 'example.exe'), isEmpty);
      expect(find.text(S.of(tester.element(find.byType(AddRuleInline))).ruleFormatError), findsOneWidget);
    }, variant: windows);

    testWidgets('系统代理模式：这两种类型下面写明只对使用系统代理的程序有效；TUN 模式和别的类型不写', (tester) async {
      await open(tester, '进程名');
      expect(note, findsNothing);
      // 表单开着时在设置里改了模式：跟着变
      final settings = tester.element(find.byType(AddRuleInline)).read<GlobalSettingsCubit>() as _Settings;
      settings.use(ProxyMode.systemProxy);
      await tester.pumpAndSettle();
      expect(note, findsOneWidget);
      await choose(tester, '域名');
      expect(note, findsNothing);

      settings.use(ProxyMode.tun);
      await choose(tester, '进程路径');
      expect(note, findsNothing);
    }, variant: windows);
  });

  Color circleColor(WidgetTester tester) {
    final box = tester.widget<Container>(find.byKey(const ValueKey('add-rule-mark')));
    return (box.decoration as BoxDecoration).color!;
  }

  testWidgets('收起时「+」是深蓝（这一页唯一的主要动作）；展开后它变成「×」，退成中性色，深蓝让给「添加」', (tester) async {
    await pump(tester);
    final tone = AppTone.resolve(Brightness.light, connected: false);
    expect(circleColor(tester), tone.sel);

    await tester.tap(find.byKey(const ValueKey('add-rule')));
    await tester.pumpAndSettle();
    expect(circleColor(tester), isNot(tone.sel));
    expect(circleColor(tester), tone.page);
    // 「添加」还是深蓝
    final l10n = S.of(tester.element(find.byType(AddRuleInline)));
    final add = tester.widget<Text>(find.text(l10n.add).last);
    expect(add.style?.color, tone.onSel);
  });

  testWidgets('规则值输入框：聚焦时是整块一圈的框，不是底边一条线；值不合规时是红框', (tester) async {
    await pump(tester);
    await tester.tap(find.byKey(const ValueKey('add-rule')));
    await tester.pumpAndSettle();
    final input = find.byKey(const ValueKey('rule-value'));
    final d = tester.widget<TextField>(input).decoration!;
    for (final b in [d.border, d.enabledBorder, d.focusedBorder]) {
      expect(b!.borderSide, BorderSide.none, reason: '$b 画了线');
    }
    final frame = find.ancestor(of: input, matching: find.byType(FieldFrame));
    expect(frame, findsOneWidget);
    // 圆角和这一块自己的一样（组里中间的一块：四个角都是小圆角）
    expect(tester.widget<FieldFrame>(frame).radius, const BorderRadius.all(Radius.circular(Tiles.inner)));
    expect(tester.widget<FieldFrame>(frame).error, isFalse);

    // 空着就点「添加」：不合规
    await tester.tap(find.byKey(const ValueKey('rule-confirm')));
    await tester.pump();
    expect(tester.widget<FieldFrame>(frame).error, isTrue);
    await tester.pumpAndSettle();
  });

  testWidgets('「取消」「添加」是胶囊（动作），上面的去向三格是拼块（选中）：形状分得开', (tester) async {
    await pump(tester);
    await tester.tap(find.byKey(const ValueKey('add-rule')));
    await tester.pumpAndSettle();
    final tone = AppTone.of(tester.element(find.byType(AddRuleInline)));
    ShapeDecoration capsule(String key) => tester
        .widgetList<DecoratedBox>(find.descendant(of: find.byKey(ValueKey(key)), matching: find.byType(DecoratedBox)))
        .map((box) => box.decoration)
        .whereType<ShapeDecoration>()
        .single;
    // 全圆的胶囊：「添加」深蓝，「取消」面板色
    expect(capsule('rule-confirm').shape, isA<StadiumBorder>());
    expect(capsule('rule-confirm').color, tone.sel);
    expect(capsule('rule-cancel').shape, isA<StadiumBorder>());
    expect(capsule('rule-cancel').color, tone.card);

    final cancel = tester.getRect(find.byKey(const ValueKey('rule-cancel')));
    final confirm = tester.getRect(find.byKey(const ValueKey('rule-confirm')));
    final target = tester.getRect(find.byKey(const ValueKey('rule-target')));
    expect(cancel.height, 48);
    expect(confirm.height, 48);
    // 两颗各占一半，中间的缝 8；和上面的拼块之间也是 8（拼块之间是 4）
    expect(confirm.left - cancel.right, 8);
    expect(cancel.width, closeTo(confirm.width, 0.5));
    expect(cancel.top - target.bottom, 8);
  });

  testWidgets('去向三格是这一组拼块的最后一行：下边是这一组的收尾圆角（左下、右下是大圆角，中间和上边是小的）', (tester) async {
    await pump(tester);
    await tester.tap(find.byKey(const ValueKey('add-rule')));
    await tester.pumpAndSettle();
    final tone = AppTone.of(tester.element(find.byType(AddRuleInline)));
    // 三格各自的底：按从左到右取它们实际画出来的圆角
    final cells = tester
        .widgetList<DecoratedBox>(
          find.descendant(of: find.byKey(const ValueKey('rule-target')), matching: find.byType(DecoratedBox)),
        )
        .map((box) => box.decoration)
        .whereType<BoxDecoration>()
        .where((d) => d.color == tone.card)
        .map((d) => d.borderRadius! as BorderRadius)
        .toList();
    expect(cells, hasLength(3));
    const outer = Radius.circular(Tiles.outer), inner = Radius.circular(Tiles.inner);
    // 上边接着输入框：都是小圆角
    for (final r in cells) {
      expect(r.topLeft, inner);
      expect(r.topRight, inner);
    }
    // 下边是这一组的收尾：最左一格的左下、最右一格的右下是大圆角
    expect(cells.first.bottomLeft, outer);
    expect(cells.last.bottomRight, outer);
    expect(cells.first.bottomRight, inner);
    expect(cells[1].bottomLeft, inner);
    expect(cells[1].bottomRight, inner);
    expect(cells.last.bottomLeft, inner);
  });

  testWidgets('展开、收起时都告诉外面表单现在是开着还是收着', (tester) async {
    final seen = <bool>[];
    await pump(tester);
    await tester.pumpWidget(_app(onOpenChanged: seen.add));
    await tester.tap(find.byKey(const ValueKey('add-rule')));
    await tester.pumpAndSettle();
    expect(seen, [true]);
    await tester.tap(find.byKey(const ValueKey('rule-cancel')));
    await tester.pumpAndSettle();
    expect(seen, [true, false]);
  });

  testWidgets('「取消」「添加」和去向三格的可点高度不小于 48', (tester) async {
    await pump(tester);
    await tester.tap(find.byKey(const ValueKey('add-rule')));
    await tester.pumpAndSettle();
    final l10n = S.of(tester.element(find.byType(AddRuleInline)));
    for (final label in [l10n.cancel, l10n.add, l10n.direct, l10n.block, l10n.ruleTargetProxy]) {
      final box = find.ancestor(of: find.text(label).last, matching: find.byType(Pressable)).first;
      expect(tester.getSize(box).height, greaterThanOrEqualTo(48), reason: label);
    }
  });

  testWidgets('规则类型一排：点了靠边露出一半的那一项，它滚到这一排的中间，整个看得见', (tester) async {
    tester.view.devicePixelRatio = 1;
    // 屏矮：整页能上下滚（表单比屏高）
    tester.view.physicalSize = const Size(390, 240);
    addTearDown(tester.view.reset);
    await pump(tester);
    await tester.tap(find.byKey(const ValueKey('add-rule')));
    await tester.pumpAndSettle();
    final strip = find.byKey(const ValueKey('rule-types'));
    final page = tester.state<ScrollableState>(find.byType(Scrollable).first).position;
    expect(page.maxScrollExtent, greaterThan(0));
    // 整页先往下滚一点（这一排还在屏幕里）：要是连整页一起滚，它会被拉回去
    page.jumpTo(20);
    await tester.pump();
    final top = tester.getTopLeft(strip).dy;
    final labels = find.descendant(of: strip, matching: find.byType(Text));
    // 右边被切掉的第一项：左边在屏幕里，右边出了屏幕
    Finder? cut;
    for (var i = 0; i < labels.evaluate().length; i++) {
      final one = labels.at(i);
      if (tester.getTopLeft(one).dx < 380 && tester.getTopRight(one).dx > 390) {
        cut = one;
        break;
      }
      if (tester.getTopLeft(one).dx >= 380) {
        // 没有正好被切的：用刚出屏幕的前一项（贴着右边）
        cut = labels.at(i - 1);
        break;
      }
    }
    expect(cut, isNotNull, reason: '规则类型放得下一屏，这条测试要换个宽度');
    final text = tester.widget<Text>(cut!).data!;
    await tester.tapAt(tester.getTopLeft(cut) + const Offset(4, 4));
    await tester.pumpAndSettle();
    final now = find.descendant(of: strip, matching: find.text(text));
    expect(tester.getTopLeft(now).dx, greaterThan(40));
    expect(tester.getTopRight(now).dx, lessThan(350));
    // 只横着滚这一排：整页不跟着上下动
    expect(tester.getTopLeft(strip).dy, top);
    expect(page.pixels, 20);
  });
}
