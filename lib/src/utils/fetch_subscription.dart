import 'package:clash_sing_app/src/utils/merge_singbox_config.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';

/// 下载、解析一份订阅，并让内核检查一遍（平台支持时）。添加、更新和电视的网页导入都经过这里。
///
/// 配置有错、跳过坏节点也不行时抛 [ConfigRejectedException]。更新已有的订阅时传 [selected]（见
/// `selectedOutboundsFor`）：选着的节点有错、跳过以后流量会改走直连的，抛 [SelectedNodeRejectedException]。
Future<SubscriptionFetchResult> fetchSubscription({
  required Uri link,
  String? name,
  String? userAgent,
  Map<String, String> selected = const {},
}) async {
  final result = await ProfileService().fetchAndParse(
    link: link,
    name: name,
    userAgent: userAgent,
    kernelInput: await MergeSingboxConfig.kernelInput(),
    selected: selected,
  );
  // 和插件跳过坏节点以后一个都不剩时的报错写法一样，`classifySyncFailure` 按它归类
  if (MergeSingboxConfig.noUsableNodes(result)) {
    throw Exception(
      'Invalid nodes cannot be skipped: no usable proxy outbound left (skipped: ${MergeSingboxConfig.skippedNodes(result).join('; ')})',
    );
  }
  return result;
}
