/// 订阅面板「一键导入」发来的链接里带的东西：订阅链接，和面板给的订阅名（可能没有）。
typedef ImportLink = ({String url, String? name});

/// 认得的一键导入链接：scheme 与动作（链接里 `://` 后面那一段）。
///
/// - `clash://install-config?url=<订阅链接>&name=<订阅名>`：Clash 系客户端的写法，
///   面板（如 Xboard 默认主题）的「导入到 Clash」按钮发的就是它；`clashmeta://` 同一格式。
/// - `sing-box://import-remote-profile?url=<订阅链接>#<订阅名>`：sing-box 官方客户端的写法。
const _actions = {
  'clash': 'install-config',
  'clashmeta': 'install-config',
  'sing-box': 'import-remote-profile',
};

/// 控制字符（C0、C1）和 Unicode 的行、段分隔符：单行的名称框里不该有它们
final _controlChars = RegExp(r'[\x00-\x1F\x7F-\x9F\u2028\u2029]+');

/// 从一键导入链接里取出订阅链接和订阅名。认不出来、或者订阅链接不是 http / https 时是 null。
///
/// 只取不存：调用方把结果填进「添加订阅」页，用户点保存才会下载，网页不能不经用户确认就塞进订阅。
ImportLink? parseImportLink(String? link) {
  final uri = Uri.tryParse((link ?? '').trim());
  if (uri == null) return null;
  final action = _actions[uri.scheme.toLowerCase()];
  if (action == null || uri.host.toLowerCase() != action) return null;

  final query = _queryParameters(uri.query);
  // 订阅链接原样下载：解码后带换行等控制字符的不是能用的链接，不往输入框里填。
  // 先查再去首尾空白：trim 会把首尾的换行、制表符一起去掉
  final rawUrl = query['url'] ?? '';
  if (_controlChars.hasMatch(rawUrl)) return null;
  final url = rawUrl.trim();
  final target = Uri.tryParse(url);
  if (target == null || !(target.isScheme('http') || target.isScheme('https')) || target.host.isEmpty) {
    return null;
  }

  // 解不出来（不是合法的 UTF-8）的参数当作没有：name 解不出来只丢名字
  String? name = query['name'];
  if (name == null && uri.hasFragment) {
    try {
      name = Uri.decodeComponent(uri.fragment);
    } on FormatException {
      // 解出来不是合法的 UTF-8（例如 `#%FF`）：名字当作没有，订阅链接照常导入
      name = null;
    } on ArgumentError {
      name = uri.fragment;
    }
  }
  // 名称框是单行的：换行和其他控制字符换成空格（直接填进输入框不经过它的单行过滤）
  name = name?.replaceAll(_controlChars, ' ').trim();
  return (url: url, name: (name == null || name.isEmpty) ? null : name);
}

/// 和 [Uri.queryParameters] 相同的解码（`+` 是空格，同名参数取最后一个），只是逐个解码：
/// 某个参数的百分号编码不是合法的 UTF-8 时只丢掉这一个，不让整条链接作废。
/// 同名参数最后一个的值解不出来时，这个参数当作没有，不退回前面的值。
Map<String, String> _queryParameters(String query) {
  final result = <String, String>{};
  for (final part in query.split('&')) {
    if (part.isEmpty) continue;
    final eq = part.indexOf('=');
    final key = _decodeOrNull(eq < 0 ? part : part.substring(0, eq));
    if (key == null) continue;
    final value = eq < 0 ? '' : _decodeOrNull(part.substring(eq + 1));
    if (value == null) {
      result.remove(key);
    } else {
      result[key] = value;
    }
  }
  return result;
}

String? _decodeOrNull(String component) {
  try {
    return Uri.decodeQueryComponent(component);
  } on FormatException {
    return null;
  } on ArgumentError {
    return null;
  }
}
