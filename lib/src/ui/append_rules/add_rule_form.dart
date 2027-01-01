import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/append_rules/add_rule_cubit.dart';
import 'package:clash_sing_app/src/common/rule_definition.dart';
import 'package:clash_sing_app/src/desktop/desktop_platform.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:clash_sing_app/src/utils/process_rule.dart';
import 'package:clash_sing_app/src/utils/rule_guess.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/semantics.dart';
import 'package:material_ui/material_ui.dart';

/// 填一条规则：输入的内容、匹配方式、校验和保存。
///
/// 触控平台的表单（AddRuleInline）和鼠标操作的平台的工具行（RuleToolRow）长得不一样，
/// 怎么认、怎么存是同一份。
mixin AddRuleForm<T extends StatefulWidget> on State<T> {
  /// 数据域：null = 保存到全局层，否则保存到对应订阅层。
  int? get formProfileId;

  late AddRuleCubit formCubit = AddRuleCubit(profileId: formProfileId);
  final ruleText = TextEditingController();
  final ruleFocus = FocusNode();

  /// 没填对时响一次：输入框抖一下。
  final ruleInvalid = ValueNotifier<int>(0);

  /// 自己选的匹配方式；null 是跟着内容自动认。
  String? chosenType;
  String? ruleError;
  bool _submitting = false;

  /// 换了数据域：填的内容、匹配方式和去向都留着，存到新的那一层。代理组是原来那个订阅里的，换回默认。
  @override
  void didUpdateWidget(T oldWidget) {
    super.didUpdateWidget(oldWidget);
    final old = formCubit;
    if (old.profileId == formProfileId) return;
    formCubit = AddRuleCubit(profileId: formProfileId)..updateTarget(old.state.target);
    old.close();
  }

  @override
  void dispose() {
    formCubit.close();
    ruleText.dispose();
    ruleFocus.dispose();
    ruleInvalid.dispose();
    super.dispose();
  }

  /// 内容认不出、要自己选匹配方式时写的原因。
  String unknownTypeError(S l10n) => l10n.ruleMatchUnknown;

  /// 现在按什么匹配，以及会存下来的值；认不出是 null。
  ({String type, String value})? get ruleMatch {
    final raw = ruleText.text.trim();
    final chosen = chosenType;
    final guess = guessRule(raw);
    if (chosen == null) return guess;
    // 选的类型和认出来的是同一种内容（域名、地址、端口范围）：网址、通配这些写法照样只取有用的部分
    final sameKind = switch (guess?.type) {
      RuleRegistry.domainSuffix => const [RuleRegistry.domainSuffix, RuleRegistry.domain, RuleRegistry.domainKeyword],
      RuleRegistry.ipCidr => const [RuleRegistry.ipCidr, RuleRegistry.sourceIpCidr],
      RuleRegistry.portRange => const [RuleRegistry.portRange, RuleRegistry.sourcePortRange],
      _ => const <String>[],
    };
    // `.cn` 按关键字匹配时，开头的点是关键字的一部分
    final dotted = chosen == RuleRegistry.domainKeyword && raw.startsWith('.');
    if (guess != null && sameKind.contains(chosen) && !dotted) return (type: chosen, value: guess.value);
    final value = switch (chosen) {
      RuleRegistry.processName || RuleRegistry.processPath => tidyProcessRule(chosen, raw),
      // 内核拿小写的域名来比
      RuleRegistry.domain || RuleRegistry.domainSuffix || RuleRegistry.domainKeyword => raw.toLowerCase(),
      _ => raw,
    };
    return (type: chosen, value: value);
  }

  /// 校验并保存；没填对（写出原因）、正在保存、没存成时返回 null。
  ///
  /// 存好时这块表单可能已经不在了（切了范围、离开了页面）：规则已经落库，
  /// 调用方不管还在不在都要告诉上层，配置才会更新。
  Future<AppendRuleEntry?> submitRule() async {
    final l10n = S.of(context);
    final match = ruleMatch;
    final config = RuleRegistry.rules[match?.type];
    final error = match == null
        ? (ruleText.text.trim().isEmpty ? l10n.pleaseInputRule : unknownTypeError(l10n))
        : match.value.isEmpty
        ? l10n.pleaseInputRule
        : (config!.accepts(match.value) ? null : l10n.ruleFormatError);
    if (match == null || config == null || error != null) {
      // 没填对：输入框抖一下，写出原因
      setState(() => ruleError = error);
      ruleInvalid.value++;
      // 抖一下和变红只有看得见的人能收到：读屏播报原因
      SemanticsService.sendAnnouncement(View.of(context), error!, Directionality.of(context));
      return null;
    }
    // 写库期间不接第二次提交（「添加」和键盘的完成键可以先后按到）
    if (_submitting) return null;
    _submitting = true;
    formCubit.updateRuleConfig(config);
    formCubit.updateRuleValue(match.value);
    try {
      return await formCubit.submit();
    } finally {
      _submitting = false;
    }
  }

  /// 输入框里的提示：列出认得出的几种。
  String ruleInputHint(BuildContext context) {
    if (defaultTargetPlatform == TargetPlatform.macOS) {
      return S.of(context).ruleInputHintNoApp;
    }
    final app = switch (defaultTargetPlatform) {
      _ when !isDesktopPlatform => RuleRegistry.packageName,
      TargetPlatform.windows => RuleRegistry.processName,
      _ => RuleRegistry.processPath,
    };
    return S.of(context).ruleInputHint(RuleRegistry.rules[app]!.getLabel(context).toLowerCase());
  }
}
