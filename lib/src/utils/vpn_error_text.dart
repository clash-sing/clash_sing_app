import 'package:clash_sing_app/src/desktop/desktop_platform.dart';
import 'package:clash_sing_app/generated/app_localizations.dart';

/// 连接失败属于哪一类。界面按类别给普通用户能看懂的提示。
enum VpnErrorKind {
  /// 系统的 VPN 授权被拒绝（没点「确定」）。
  permissionDenied,

  /// 首次连接下载分流规则集失败。
  ruleSetDownload,

  /// 内核读不到生效配置文件：最常见的是当前订阅的配置文件不在、生效配置没有写出来；
  /// 文件被占用、没有权限也是这一类。原因的文字随系统语言变，不再细分，提示只说「读不到」。
  configMissing,

  /// Windows：连不上系统服务。它没有安装、停着没有启动，或者刚启动还没准备好。
  serviceNotRunning,

  /// Windows：启动 App 时内核或服务程序的文件写不进磁盘（磁盘满、文件被占用、目录不可写）。
  kernelFiles,

  /// 其它。
  other,
}

/// 归到「其它」的失败里，常见、能说得明白的几种（只在界面上多写一句，不改归类）。
enum VpnErrorHint {
  /// 本机端口被别的程序占用（内核起不来入站）。
  portInUse,

  /// 订阅的配置内核读不了：整份读不了（decode config），或某个节点的设置有误（initialize outbound）；
  /// 连接前核对时没有要用的入口（见 `MergeSingboxConfig.missingInbound`）也是这一种，同样先更新订阅。
  badConfig,

  /// Windows：系统服务有回应，启动内核时出错（没能拉起来，或者启动以后自己退出），又不是上面两种。
  kernelNotStarted,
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
    // Windows 上启动内核要请系统服务来做：没装过服务时没有它的配置；服务停着时请求连不上
    if (message.contains('Helper config not found') ||
        message.contains('DioException [connection error]') ||
        message.contains('DioException [connection timeout]')) {
      return VpnErrorKind.serviceNotRunning;
    }
    // 插件的 `kernelFilesError`，后面是文件名
    if (message.contains('kernel files not written')) return VpnErrorKind.kernelFiles;
    return VpnErrorKind.other;
  }

  static final _platformException = RegExp(r'^PlatformException\(\s*[A-Z_]+\s*,\s*(.*?)\s*,\s*null\s*,\s*null\s*\)$', dotAll: true);

  /// 可以给人看的原因：去掉 `PlatformException(代码, …, null, null)` 的外壳，
  /// 只留第一行，超过 160 个字符时截断并加「…」。
  ///
  /// [truncate] 为 false 时不截断：要留着这一行、之后再识别（[hintOf]）的地方用，
  /// 识别的特征可能在 160 个字符以后；显示它的地方自己限制行数。
  static String reasonOf(String message, {bool truncate = true}) {
    var text = message.trim();
    final m = _platformException.firstMatch(text);
    if (m != null) text = m.group(1)!.trim();
    final firstLine = text.split('\n').first.trim();
    return truncate && firstLine.length > 160 ? '${firstLine.substring(0, 160)}…' : firstLine;
  }

  /// [message] 是不是能多写一句「怎么办」的那几种；认不出时返回 null。
  static VpnErrorHint? hintOf(String message) {
    final m = message.toLowerCase();
    // 端口被占用：Linux、macOS 写 address already in use；Windows 是系统的说法（WSAEADDRINUSE），
    // 系统里没有英文资源时是系统语言（简体中文、繁体中文 Windows 各一种写法）
    if (m.contains('bind:') &&
        (m.contains('address already in use') ||
            m.contains('only one usage of each socket address') ||
            m.contains('只允许使用一次') ||
            m.contains('一次只能用一個通訊端位址'))) {
      return VpnErrorHint.portInUse;
    }
    if (m.contains('decode config') ||
        m.contains('initialize outbound') ||
        m.contains('inbound in the config')) {
      return VpnErrorHint.badConfig;
    }
    if (m.contains('start failed:')) return VpnErrorHint.kernelNotStarted;
    return null;
  }

  static final _boundPort = RegExp(r':(\d+): bind:');

  /// 本机端口被占用的那一句：[reason] 里认得出是哪个端口时写出来。
  static String portInUse(S l10n, String reason) => switch (_boundPort.firstMatch(reason)?.group(1)) {
    final port? => l10n.connectFailPortInUseAt(port),
    null => l10n.connectFailPortInUseCloseApp,
  };

  /// 归到「其它」的连接失败，在只写一句话的地方（提示条、托盘提示）怎么写：端口被占用、
  /// Windows 上启动内核时出错各有一句；认不出时是 null，由调用的地方写原文。
  static String? sentenceOf(S l10n, String reason) => switch (hintOf(reason)) {
    VpnErrorHint.portInUse => portInUse(l10n, reason),
    // 鼠标操作的平台主页上写得更细，还带着原文；路由规则里有人自己加的，不说成订阅的问题
    VpnErrorHint.badConfig when !isDesktopPlatform && !reason.contains('route.rules') => l10n.connectFailBadConfigTouch,
    _ when reason.contains('start failed:') => l10n.connectFailKernel,
    _ => null,
  };
}
