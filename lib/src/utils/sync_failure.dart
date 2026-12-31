import 'package:flutter_sing_box/flutter_sing_box.dart' show ConfigRejectedException, SelectedNodeRejectedException, ProfileService;
import 'dart:async';
import 'dart:io';

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/utils/node_name.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;

/// 订阅更新为什么失败，归成几类。
///
/// 界面上写的是类别（「更新失败：超时」），不是抓到的原文：原文多半是英文的
/// `SocketException: Failed host lookup …`，普通用户读不懂，也来不及读。原文进日志。
enum SyncFailure {
  /// 连不上服务器（域名解析不了、连接被拒、没有网络、握手被中断、下载到一半断了）。
  unreachable,

  /// 超时。
  timeout,

  /// 链接失效：服务器明确拒绝了（4xx）。
  linkInvalid,

  /// 服务器出错（5xx）。
  serverError,

  /// 请求太频繁，服务器暂时不给（429）。
  tooManyRequests,

  /// 证书问题（证书校验没过：证书链不完整、过期、不受信任）。
  certificate,

  /// 拿到了内容，但不是订阅（解析失败）。
  notSubscription,

  /// 文件读不了（本地文件订阅：文件不在了、没有权限）。
  fileUnreadable,

  /// 订阅里的节点内核都用不了：导入时全被跳过，没有剩下能用的节点。
  noUsableNodes,

  /// 订阅里有内核用不了的节点，而配置别处（分流规则、默认出站、转发等）离不开它们，
  /// 不能只跳过这些节点。节点名见 [rejectedNodesOf]。
  nodesRejected,

  /// 内核检查订阅的配置时拒收，又不是跳过某个节点能解决的。
  configRejected,

  /// 用户选着的节点配置有错，跳过它以后，这个代理组的流量会改走直连。换一个节点以后就能更新。
  selectedNodeRejected,

  /// 填的是单个节点的分享链接（ss://、vmess:// 等），不是订阅链接。只在添加订阅时认，
  /// 不去下载。
  nodeLink,

  /// 别的原因。
  other,
}

/// 把抓到的错误归类。
SyncFailure classifySyncFailure(Object error) {
  if (error is DioException) {
    switch (error.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.transformTimeout:
        return SyncFailure.timeout;
      case DioExceptionType.badCertificate:
        return SyncFailure.certificate;
      case DioExceptionType.badResponse:
        final status = error.response?.statusCode ?? 0;
        // 链接没有失效，过一会儿再试就行
        if (status == 429) return SyncFailure.tooManyRequests;
        if (status >= 500) return SyncFailure.serverError;
        if (status >= 400) return SyncFailure.linkInvalid;
        return SyncFailure.other;
      case DioExceptionType.cancel:
        return SyncFailure.other;
      case DioExceptionType.connectionError:
      case DioExceptionType.unknown:
        // 握手失败、域名解析失败等都包在里面：看包着的是什么
        final inner = error.error;
        if (inner == null) {
          return error.type == DioExceptionType.connectionError ? SyncFailure.unreachable : SyncFailure.other;
        }
        final kind = classifySyncFailure(inner);
        // 连接错误里包着认不出的东西：仍然是连不上
        return kind == SyncFailure.other && error.type == DioExceptionType.connectionError
            ? SyncFailure.unreachable
            : kind;
    }
  }
  if (error is TlsException) {
    // 只有「证书校验没过」才是证书问题。握手被中断（域名被干扰、连接被重置）也是
    // HandshakeException，那是连不上：写成「证书问题」，人会去开「允许不安全连接」，没有用
    return isCertificateVerifyFailure(error) ? SyncFailure.certificate : SyncFailure.unreachable;
  }
  if (isConnectionLost(error)) return SyncFailure.unreachable;
  // 本地文件订阅：文件不在了、没有权限。插件对不存在的文件抛的是普通的
  // `Exception('File not exists')`，只能认它的文案（插件改了这一句，这里要跟着改）
  if (error is FileSystemException) return SyncFailure.fileUnreadable;
  if (error is Exception && error.toString().contains('File not exists')) return SyncFailure.fileUnreadable;
  if (error is TimeoutException) return SyncFailure.timeout;
  if (error is SelectedNodeRejectedException) return SyncFailure.selectedNodeRejected;
  if (error is ConfigRejectedException) return SyncFailure.configRejected;
  // 坏节点：要在「内容不是订阅」之前认，插件把这两种也包成普通的 Exception
  if (_isNoUsableNodes(error)) return SyncFailure.noUsableNodes;
  if (_isNodesRejected(error)) return SyncFailure.nodesRejected;
  // 内容拿到了但读不懂：JSON / YAML 解析失败
  if (error is FormatException) return SyncFailure.notSubscription;
  if (_isParseFailureFromPlugin(error)) return SyncFailure.notSubscription;
  return SyncFailure.other;
}

/// 连不上，或下载到一半断了（HttpException）。一直在重定向也是 HttpException，那是连上了的，不算。
bool isConnectionLost(Object? error) =>
    error is SocketException || (error is HttpException && error is! RedirectException);

/// 是不是「证书校验没过」（证书链不完整、过期、不受信任）。
bool isCertificateVerifyFailure(Object error) {
  if (error is CertificateException) return true;
  if (error is TlsException) {
    return '${error.message} ${error.osError?.message ?? ''}'.contains('CERTIFICATE_VERIFY_FAILED');
  }
  return false;
}

/// 插件（flutter_sing_box 的 `SingBoxConfigProvider.provide`）解析订阅内容失败时抛出的东西。
///
/// 抓取和解析在插件的同一个函数里，App 这边分不出是哪一步失败的；插件又把解析时的各种
/// 错误（包括类型对不上）一律包成普通的 `Exception`。所以只能认它的文案：
/// `Exception: Error: …`（包过的 Error）、`Invalid base64 string`（解析出来一个节点都没有，
/// 机场返回登录页、报错文本、空内容时都是这个）、`Invalid content`。
/// **这依赖插件的文案**：插件改了这几句，这里要跟着改（有测试走真实的解析器守着）。
/// 不用 `TypeError` 判断：它也可能来自更新流程里别处的代码，那时写「内容不是订阅」是错的。
bool _isParseFailureFromPlugin(Object error) {
  if (error is! Exception) return false;
  final text = error.toString();
  return text.startsWith('Exception: Error:') ||
      text.contains('Invalid base64 string') ||
      text.contains('Invalid content');
}

/// 插件跳过内核用不了的节点以后，不能导入时的报错开头（flutter_sing_box 4.2.0 起）：
/// `Invalid nodes cannot be skipped: <原因> (skipped: <节点> (<类型>): <原因>; …)`。
/// **这依赖插件的文案**：插件改了这一句，这里要跟着改（有测试走真实的解析器守着）。
const _nodesRejectedPrefix = 'Invalid nodes cannot be skipped: ';

/// 节点全被跳过：只认插件明确报出的「no usable proxy outbound left」，而且要紧跟在前缀后面：
/// 后面的原因里带着订阅里的值（例如 uuid），可能恰好含这几个词。
bool _isNoUsableNodes(Object error) =>
    error is Exception && error.toString().contains('${_nodesRejectedPrefix}no usable proxy outbound left (skipped: ');

bool _isNodesRejected(Object error) => error is Exception && error.toString().contains(_nodesRejectedPrefix);

/// 不能导入时，插件报错末尾列出的、内核用不了的节点名（按插件给的顺序）。认不出时是空列表。
///
/// 每一项是 `<节点名> (<类型>): <原因>`，项之间用 `; ` 隔开。有一项认不出时整个返回空列表：
/// 只写认出的几个，个数会写少。节点名本身带 ` (` 或 `; ` 时可能拆错，拆出的项认不出时返回空列表，
/// 认得出时只影响提示里写的名字。
///
/// 选着的节点有错时（[SelectedNodeRejectedException]）是选着它的那个代理组的名字：用户要去那里换。
List<String> rejectedNodesOf(Object error) {
  if (error is SelectedNodeRejectedException) return [error.group];
  if (!_isNodesRejected(error)) return const [];
  final text = error.toString();
  final start = text.lastIndexOf('(skipped: ');
  if (start < 0 || !text.endsWith(')')) return const [];
  final list = text.substring(start + '(skipped: '.length, text.length - 1);
  final names = <String>[];
  for (final item in list.split('; ')) {
    // 节点名是订阅里的任意字符串，可能带换行
    // 类型是插件照抄的出站 type，可以带大写字母和点号
    final match = RegExp(r'^(.+?) \([^()]+\): ', dotAll: true).firstMatch(item);
    if (match == null) return const [];
    names.add(match.group(1)!);
  }
  return names;
}

/// 更新失败以后，条目里那一行右边给的下一步。
enum SyncFailureAction {
  /// 再更新一次。
  retry,

  /// 打开这个订阅的编辑页（去改链接）。
  edit,

  /// 打开这个订阅的编辑页，去它自己的「允许不安全连接」那里。
  certificate,
}

/// 这一类失败的下一步是什么。重试有用的才给「重试」：
/// - 连不上、超时、服务器出错、请求太频繁、文件读不了、原因不明：多半是一时的，再试一次
///   （本地文件订阅不能改链接，文件放回去以后再试就行）。
/// - 节点用不了（没有能用的节点、配置离不开用不了的节点）、配置有错：链接没错，改链接没用；
///   要等订阅那边改好，再试一次。
/// - 链接失效、内容不是订阅：链接本身不对，重试多少次都一样，去改链接。
/// - 证书校验没过：去这个订阅自己的「允许不安全连接」。不指向设置里的全局开关：全局开关会
///   影响所有订阅，而且订阅自己设成「关」时全局开关不起作用。
///
/// [localFile]：本地文件订阅。它的链接改不了，编辑页帮不上忙；把文件改好以后再读一次就行，
/// 所以这两类也给「重试」。
SyncFailureAction syncFailureActionFor(SyncFailure? failure, {bool localFile = false}) => switch (failure) {
  SyncFailure.linkInvalid || SyncFailure.notSubscription =>
    localFile ? SyncFailureAction.retry : SyncFailureAction.edit,
  SyncFailure.certificate => SyncFailureAction.certificate,
  _ => SyncFailureAction.retry,
};

/// 下一步的叫法。
String syncFailureActionLabel(S l10n, SyncFailureAction action) => switch (action) {
  SyncFailureAction.retry => l10n.retry,
  SyncFailureAction.edit => l10n.syncActionEdit,
  SyncFailureAction.certificate => l10n.syncActionCertificate,
};

/// 类别的叫法。[nodes]：用不了的节点名（见 [rejectedNodesOf]），只用于
/// [SyncFailure.nodesRejected] 和 [SyncFailure.selectedNodeRejected]（代理组的名字）；按界面上节点名的
/// 样子写（[displayNodeName]），认不出名字时写不带名字的一句。
String syncFailureLabel(S l10n, SyncFailure failure, {List<String> nodes = const []}) => switch (failure) {
  SyncFailure.unreachable => l10n.syncFailureUnreachable,
  SyncFailure.timeout => l10n.syncFailureTimeout,
  SyncFailure.linkInvalid => l10n.syncFailureLinkInvalid,
  SyncFailure.serverError => l10n.syncFailureServerError,
  SyncFailure.tooManyRequests => l10n.syncFailureTooManyRequests,
  SyncFailure.certificate => l10n.syncFailureCertificate,
  SyncFailure.notSubscription => l10n.syncFailureNotSubscription,
  SyncFailure.fileUnreadable => l10n.syncFailureFileUnreadable,
  SyncFailure.noUsableNodes => l10n.syncFailureNoUsableNodes,
  SyncFailure.nodesRejected => _nodesRejectedLabel(l10n, nodes.map(displayNodeName).toList()),
  SyncFailure.configRejected => l10n.syncFailureConfigRejected,
  SyncFailure.selectedNodeRejected when nodes.isNotEmpty =>
    l10n.syncFailureSelectedNodeRejectedIn(displayNodeName(nodes.first)),
  SyncFailure.selectedNodeRejected => l10n.syncFailureSelectedNodeRejected,
  SyncFailure.nodeLink => l10n.syncFailureNodeLink,
  SyncFailure.other => l10n.syncFailureOther,
};

// 有显示出来是空的名字时写不带名字的一句：去掉空名字再按剩下的写，个数会写少
String _nodesRejectedLabel(S l10n, List<String> names) => switch (names.length) {
  _ when names.any((name) => name.trim().isEmpty) => l10n.syncFailureNodesRejectedUnnamed,
  0 => l10n.syncFailureNodesRejectedUnnamed,
  1 => l10n.syncFailureNodeRejected(names.single),
  2 => l10n.syncFailureNodesRejected(names.join(l10n.nodeNameSeparator)),
  // 多了写前两个和总数
  _ => l10n.syncFailureNodesRejectedMore(names.take(2).join(l10n.nodeNameSeparator), names.length),
};

/// 订阅自己有错的几类：用户改不了，要找服务商。
bool syncFailureNeedsProvider(SyncFailure? failure) =>
    failure == SyncFailure.noUsableNodes ||
    failure == SyncFailure.nodesRejected ||
    failure == SyncFailure.configRejected;

/// 这一类的提示要写全，放不下时换行，不截断：要紧的在后半句（节点名后面的原因，或下一步怎么做）。
bool syncFailureWraps(SyncFailure? failure) =>
    failure == SyncFailure.nodesRejected || failure == SyncFailure.selectedNodeRejected;

/// 「更新失败：超时」。类别不明时只写「更新失败」。
String syncFailedText(S l10n, SyncFailure? failure, {List<String> nodes = const []}) =>
    failure == null || failure == SyncFailure.other
    ? l10n.syncFailed
    : l10n.syncFailedBecause(syncFailureLabel(l10n, failure, nodes: nodes));

/// 保存订阅失败时写在链接输入框下面的那一句：「服务器没有回应，检查网络后再试」。
///
/// 它把下面的按钮往下推，所以写得短：常见的几类在 360 宽的手机上是一行，只写发生了什么和下一步，
/// 不带「保存失败」（框是红的）；安卓上更细的在帮助页里。
/// - 证书校验没过：先核对这台设备的日期和时间；服务商说可以不验证书，才打开
///   下面这个订阅自己的「允许不安全连接」——这一页上没有别的地方说。
/// - 连不上、超时：下一步是检查网络。
/// - 内容不是订阅：插件对网页（例如登录页）、没有节点的订阅、节点字段类型不对的订阅报同一类错，
///   分不出来，写事实「返回的内容里读不出节点」加下一步。本地文件（[localFile]）没有服务商可找，
///   仍写类别。
/// - 服务器明确拒绝（[statusCode] 是 4xx）：写出状态码，下一步是重新复制订阅链接；429 是请求
///   太频繁，链接没错，下一步是等一会儿。
/// - 服务器出错（5xx）：写出状态码，下一步是过几分钟再试。
/// - 单个节点链接：说清楚它是什么，要填的是服务商给的订阅链接。
/// - 订阅里没有能用的节点，有不能用的节点，或配置有错：类别后面加「请联系服务商」；本地文件没有服务商可找，不加。
/// - 没有单独一句的类别：「保存失败：文件读不了」。
/// - 原因不明：这一页上没有别的线索，带上原文 [detail] 的第一行（最多 80 个字符）；
///   连原文也没有才只写「保存失败」。订阅条目的更新失败不这样做（见 [syncFailedText]）。
String saveFailedText(
  S l10n,
  SyncFailure? failure, {
  String? detail,
  List<String> nodes = const [],
  int? statusCode,
  bool localFile = false,
}) {
  if (failure == SyncFailure.certificate) {
    final phone = defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS;
    return l10n.saveFailedCertificate(phone ? 'phone' : 'other');
  }
  if (failure == SyncFailure.nodeLink) return l10n.saveFailedNodeLink;
  if (failure == SyncFailure.timeout) return l10n.saveFailedTimeout;
  if (failure == SyncFailure.unreachable) return l10n.saveFailedUnreachable;
  if (failure == SyncFailure.notSubscription && !localFile) return l10n.saveFailedNoNodes;
  final code = statusCode;
  if (code != null && code >= 400 && code < 500) {
    return switch (code) {
      404 => l10n.saveFailedNotFound,
      410 => l10n.saveFailedGone,
      401 || 403 => l10n.saveFailedAccessDenied(code),
      429 => l10n.saveFailedTooManyRequests,
      _ => l10n.saveFailedHttpStatus(code),
    };
  }
  if (code != null && code >= 500 && code < 600) return l10n.saveFailedServerError(code);
  if (failure != null && failure != SyncFailure.other) {
    final label = syncFailureLabel(l10n, failure, nodes: nodes);
    return syncFailureNeedsProvider(failure) && !localFile ? l10n.saveFailedBecauseAskProvider(label) : l10n.saveFailedBecause(label);
  }
  final line = firstLineOf(detail);
  return line.isEmpty ? l10n.saveFailed : l10n.saveFailedBecause(line);
}

/// 原文的第一行，去掉两头的空白；超过 [max] 个字符时截断并加「…」。
String firstLineOf(String? text, {int max = 80}) {
  final line = (text ?? '').trim().split('\n').first.trim();
  return line.length <= max ? line : '${line.substring(0, max)}…';
}

/// 订阅的链接是不是本地文件。和编辑页用同一个解析（`file:` 地址、Windows 盘符路径都算）；
/// 解析不了的按「不是」。
bool isLocalFileSubscription(String url) {
  try {
    return ProfileService.parseSubscribeLink(url).isScheme('file');
  } catch (_) {
    return false;
  }
}
