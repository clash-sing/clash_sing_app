/// 插件 sing-box 模型的统一导入点。
///
/// 插件 3.0.0 起旧拍平模型已删除，gen 生成的 sealed 模型（判别族 + 各
/// Options）直接经顶层 barrel 导出，本文件收敛为单一再导出，App 内需要
/// 模型类型的文件 import 路径保持不变。
library;

export 'package:flutter_sing_box/flutter_sing_box.dart';
