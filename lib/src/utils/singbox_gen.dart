/// 插件 sing-box 模型的统一导入点（Task 8 过渡期临时文件）。
///
/// 插件顶层 barrel 目前仍导出旧拍平模型（Task 9 收口删除），与新生成的
/// sealed 模型存在 4 个重名类（SingBox/Outbound/Inbound/RuleSet）。本文件
/// 对 barrel 做同名 hide 后并入 gen 模型，App 内需要模型类型的文件一律
/// import 这里；Task 9 删除旧模型后，仅改回本文件即可全量还原为顶层 barrel。
library;

/// 插件其余公开 API（ProfileStorage/常量/ProxyState 等），隐藏旧拍平模型重名类
export 'package:flutter_sing_box/flutter_sing_box.dart'
    hide Inbound, Outbound, RuleSet, SingBox;

/// 生成的 sealed 模型（判别族 + 各 Options）
// ignore: implementation_imports
export 'package:flutter_sing_box/src/data/models/singbox/gen/index.dart';
