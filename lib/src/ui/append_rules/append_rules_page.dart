import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/append_rules/append_rules_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../desktop/desktop_platform.dart';
import '../main/mobile/connection_phase.dart';
import '../widgets/responsive_layout.dart';
import 'desktop/append_rules_page_desktop.dart';
import 'mobile/append_rules_page_mobile.dart';

class AppendRulesPage extends StatefulWidget {
  const AppendRulesPage({super.key, this.profileId, this.inShell = false, this.switchScope = false});

  /// 数据域：null = 全局规则页，否则为对应订阅的规则页。
  final int? profileId;

  /// 是不是主框架里的那一页（底色由主框架画；手机的主框架底部有悬浮栏，桌面的侧栏没有）。
  /// 它可以切换范围。
  final bool inShell;

  /// 页面里能不能在「全局规则 / 本订阅规则」之间切换。从设置页进来的那一页可以；
  /// 从订阅编辑页进来的那一页只看那一个订阅，不能切。
  final bool switchScope;

  @override
  State<AppendRulesPage> createState() => _AppendRulesPageState();
}

class _AppendRulesPageState extends State<AppendRulesPage> {
  late int? _scope = widget.profileId;

  /// 页面级 Cubit：进入页面时读取本域规则与订阅原始规则，退出时 close。
  /// 换数据域时换一个新的（页面本身不重建，范围切换的滑动和列表的淡入才连得上）。
  late AppendRulesCubit _cubit = AppendRulesCubit(profileId: _scope);

  void _setScope(int? scope) {
    if (scope == _scope) return;
    final old = _cubit;
    setState(() {
      _scope = scope;
      _cubit = AppendRulesCubit(profileId: scope);
    });
    old.close();
  }

  @override
  void didUpdateWidget(AppendRulesPage old) {
    super.didUpdateWidget(old);
    if (old.profileId != widget.profileId) _setScope(widget.profileId);
  }

  @override
  void dispose() {
    _cubit.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final canSwitch = widget.inShell || widget.switchScope;
    Widget page = BlocProvider.value(
      value: _cubit,
      child: ResponsiveLayout(
        // 鼠标操作的平台不看窗口宽窄，都是工具行加表格
        mobileUI: isDesktopPlatform
            ? AppendRulesPageDesktop(
                profileId: _scope,
                inShell: widget.inShell,
                onScopeChanged: canSwitch ? _setScope : null,
              )
            : AppendRulesPageMobile(
                profileId: _scope,
                inShell: widget.inShell,
                onScopeChanged: canSwitch ? _setScope : null,
              ),
        desktopUI: null,
      ),
    );
    // 平板：框架把整个页面区都给这一页，规则是单列的，自己限宽。
    // 别的框架里不限宽，但也包着这一层：窗口变宽变窄换主框架时层级不变，下面的子树不重建，
    // 展开的表单、输了一半的内容和多选状态才留得住
    if (widget.inShell) {
      page = Align(
        alignment: AlignmentDirectional.topStart,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: touchShellOf(context) ? shellColumnMaxWidth : double.infinity),
          child: page,
        ),
      );
    }
    // 从订阅编辑页进来的那一页只看那一个订阅，不跟着换
    if (!canSwitch) return page;
    // 能切范围的那一页：「本订阅规则」指的是当前订阅。当前订阅在别处换了（桌面侧栏会留着
    // 这一页的状态），就跟着换过去；没有当前订阅了就回到全局规则
    return BlocListener<ProfileCubit, ProfileState>(
      listenWhen: (a, b) => a.profileId != b.profileId,
      listener: (context, state) {
        if (_scope == null) return;
        _setScope(state.profileId > 0 ? state.profileId : null);
      },
      child: page,
    );
  }
}
