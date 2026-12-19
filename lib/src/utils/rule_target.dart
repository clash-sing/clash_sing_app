import 'package:clash_sing_app/src/utils/sing_box_ext.dart';
import 'package:clash_sing_app/src/utils/singbox_gen.dart';
import 'package:equatable/equatable.dart';

/// 附加规则去向的存储值：`direct`、`reject`、`match`（默认代理组），
/// 或者 `match:<组名>`（订阅里的某个代理组）。
const _groupPrefix = 'match:';

/// 指定代理组 [group] 的存储值；null 是默认代理组。
String proxyRuleTarget(String? group) => group == null ? 'match' : '$_groupPrefix$group';

/// 去向里指定的代理组；没有指定（含默认代理组、直连、阻断）是 null。
String? ruleTargetGroup(String target) =>
    target.length > _groupPrefix.length && target.startsWith(_groupPrefix)
    ? target.substring(_groupPrefix.length)
    : null;

/// 一个订阅里规则可以选的代理组。
final class RuleGroups extends Equatable {
  const RuleGroups({required this.defaultGroup, required this.others});

  /// 配置里没有带成员的代理组时返回 null。
  static RuleGroups? of(SingBox singBox) {
    final tags = singBox.usableGroupTags;
    final defaultGroup = singBox.ruleDefaultGroup;
    if (tags.isEmpty || defaultGroup == null) return null;
    return RuleGroups(
      defaultGroup: defaultGroup,
      others: [for (final tag in tags) if (tag != defaultGroup) tag],
    );
  }

  /// 没有指定组的规则走的组。
  final String defaultGroup;

  /// 其余的组，按订阅里的顺序。
  final List<String> others;

  /// 订阅里有没有 [group] 这个组，默认代理组也算；null 是没有指定组，返回 false。
  bool contains(String? group) => group == defaultGroup || others.contains(group);

  @override
  List<Object?> get props => [defaultGroup, others];
}
