/// 连接失败属于哪一类。界面按类别给普通用户能看懂的提示。
enum VpnErrorKind {
  /// 系统的 VPN 授权被拒绝（没点「确定」）。
  permissionDenied,

  /// 首次连接下载分流规则集失败。
  ruleSetDownload,

  /// 内核读不到生效配置文件：最常见的是当前订阅的配置文件不在、生效配置没有写出来；
  /// 文件被占用、没有权限也是这一类。原因的文字随系统语言变，不再细分，提示只说「读不到」。
  configMissing,

  /// 其它。
  other,
}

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

  /// 是否是用户在系统的 VPN 授权框里点了拒绝。
  static bool isVpnPermissionDenied(String message) => kindOf(message) == VpnErrorKind.permissionDenied;

  /// 这条错误属于哪一类。
  static VpnErrorKind kindOf(String message) {
    if (message.contains('VPN_PERMISSION_DENIED')) return VpnErrorKind.permissionDenied;
    if (isRuleSetDownloadError(message)) return VpnErrorKind.ruleSetDownload;
    // sing-box 读配置文件失败时以 `read config at <路径>: ...` 退出（内容有错是 `decode config`）；
    // Windows helper 把这一行放在 `recent output:` 后面透出
    if (message.contains('read config at')) return VpnErrorKind.configMissing;
    return VpnErrorKind.other;
  }

  static final _platformException = RegExp(r'^PlatformException\(\s*[A-Z_]+\s*,\s*(.*?)\s*,\s*null\s*,\s*null\s*\)$', dotAll: true);

  /// 可以给人看的原因：去掉 `PlatformException(代码, …, null, null)` 的外壳，
  /// 只留第一行，超过 160 个字符时截断并加「…」。
  static String reasonOf(String message) {
    var text = message.trim();
    final m = _platformException.firstMatch(text);
    if (m != null) text = m.group(1)!.trim();
    final firstLine = text.split('\n').first.trim();
    return firstLine.length > 160 ? '${firstLine.substring(0, 160)}…' : firstLine;
  }
}
