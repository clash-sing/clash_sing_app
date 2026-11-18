/// 内核错误文本的识别与归类。
abstract final class VpnErrorText {
  /// sing-box 首次启动时同步下载远程规则集失败的标志性文本。
  ///
  /// 内核在「无缓存且没有可读的 initial_path」时同步下载规则集，失败会以
  /// `initial rule-set: <tag>: Get "...": ...` 终止整份配置。Android 的
  /// libbox 异常与 Windows helper 透出的 FATAL 日志都包含这同一段文本。
  static bool isRuleSetDownloadError(String message) {
    return message.toLowerCase().contains('initial rule-set');
  }

  /// Android 上用户在系统弹窗里拒绝 VPN 授权时，插件抛出的错误码。
  ///
  /// 插件以 `PlatformException(VPN_PERMISSION_DENIED, ...)` 报错，message 是写死的中文；
  /// 按错误码识别，界面改用本地化提示。
  static bool isVpnPermissionDenied(String message) {
    return message.contains('VPN_PERMISSION_DENIED');
  }
}
