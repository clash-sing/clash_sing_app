import 'package:clash_sing_app/src/common/rule_definition.dart';
import 'package:clash_sing_app/src/constants/append_rule_target.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/db/append_rule_repository.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:clash_sing_app/src/utils/rule_target.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

part 'add_rule_state.dart';

/// 添加规则中枢：只持有表单数据态；`GlobalKey<FormState>` 由对话框持有。
/// [profileId] 决定保存层：null = 全局层，否则为对应订阅层。
class AddRuleCubit extends Cubit<AddRuleState> {
  /// 数据域归属：null = 全局层，否则为对应订阅层。
  final int? profileId;

  final AppendRuleRepository _repository;

  AddRuleCubit({this.profileId, AppendRuleRepository? repository})
    // 经全局服务定位器取仓库（与生产装配一致，Task 15 断链清零后回退）；
    // 测试仍可注入独立实例
    : _repository = repository ?? sl<AppendRuleRepository>(),
      super(
        AddRuleState(
          target: AppendRuleTarget.direct,
          inputConfig: RuleRegistry.rules[RuleRegistry.domain]!,
        ),
      );

  void updateTarget(AppendRuleTarget target) {
    emit(state.copyWith(target: target));
  }

  /// 去向是代理时走哪个代理组；null 是默认代理组。
  void updateGroup(String? group) {
    emit(state.copyWith(group: () => group));
  }

  void updateRuleConfig(RuleConfig inputConfig) {
    emit(state.copyWith(inputConfig: inputConfig));
  }

  void updateRuleValue(String ruleValue) {
    emit(state.copyWith(ruleValue: ruleValue));
  }

  /// 保存规则到所属数据域；调用方需先完成表单校验与 save（写入 ruleValue）。
  /// 值为空返回 null；成功返回落库后的完整行。
  Future<AppendRuleEntry?> submit() async {
    final raw = state.ruleValue?.trim();
    if (raw == null || raw.isEmpty) return null;
    dynamic value = raw;
    if (state.inputConfig.type == RuleInputType.number) {
      value = int.parse(raw);
    } else if (state.inputConfig.type == RuleInputType.boolean) {
      value = raw == 'true';
    }
    return _repository.add(
      profileId: profileId,
      // 枚举自带的 name 字段是展示名（DIRECT），库表合法值为小写常量名
      target: switch (state.target) {
        AppendRuleTarget.direct => 'direct',
        AppendRuleTarget.reject => 'reject',
        AppendRuleTarget.match => proxyRuleTarget(state.group),
      },
      ruleType: state.inputConfig.name,
      value: value,
    );
  }
}
