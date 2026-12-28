import 'package:flutter/widgets.dart' show StringCharacters;

/// 节点名拆成的两行。
class NodeName {
  const NodeName(this.primary, [this.secondary]);

  /// 主行：国旗、地区、编号。
  final String primary;

  /// 副行：其余各段用「·」连起来；没有就是 null。
  final String? secondary;
}

/// 显示时不画的旗：每一项是拼成这面旗的两个区域指示符（按字母写）。
const _hiddenFlags = {'TW'};

/// 节点名在界面上显示时的样子：去掉不画的旗（连同它后面多出来的空白）。只用在显示上，不改节点名本身。
///
/// 旗是两个「区域指示符」拼成的。连着的指示符按两个一对来认，不会把前一面旗的后半个和
/// 后一面旗的前半个错拼成一面。
String displayNodeName(String name) {
  const first = 0x1F1E6; // 区域指示符 A
  const last = 0x1F1FF; // 区域指示符 Z
  bool indicator(int r) => r >= first && r <= last;
  final runes = name.runes.toList();
  if (!runes.any(indicator)) return name;
  final out = <int>[];
  var changed = false;
  for (var i = 0; i < runes.length; i++) {
    final r = runes[i];
    if (indicator(r) && i + 1 < runes.length && indicator(runes[i + 1])) {
      final code = String.fromCharCodes([0x41 + r - first, 0x41 + runes[i + 1] - first]);
      i++;
      if (_hiddenFlags.contains(code)) {
        changed = true;
        // 旗后面的空白：前面没有字、或者前面已经是空白时才一起去掉；
        // 否则它是旗前旗后两个词之间唯一的空白，去掉了两个词就并成一个
        if (out.isEmpty || String.fromCharCode(out.last).trim().isEmpty) {
          while (i + 1 < runes.length && String.fromCharCode(runes[i + 1]).trim().isEmpty) {
            i++;
          }
        }
        continue;
      }
      out
        ..add(r)
        ..add(runes[i]);
      continue;
    }
    out.add(r);
  }
  return changed ? String.fromCharCodes(out).trim() : name;
}

/// 把机场常见的「地区 编号 | 说明 | 说明」拆成主行和副行。
///
/// 只认「|」这一种分隔符。拆分只用在显示上，不改节点名本身。
NodeName splitNodeName(String raw) {
  final name = displayNodeName(raw);
  final parts = name.split('|').map((e) => e.trim()).toList();
  // 第一段是去掉旗以后才空出来的：主行取第一个非空的段，不以分隔符开头
  if (parts.first.isEmpty && !raw.trimLeft().startsWith('|')) {
    final kept = parts.where((e) => e.isNotEmpty).toList();
    if (kept.isNotEmpty) return NodeName(kept.first, kept.length < 2 ? null : kept.skip(1).join(' · '));
  }
  if (parts.length < 2 || parts.first.isEmpty) return NodeName(name.trim());
  final rest = parts.skip(1).where((e) => e.isNotEmpty).toList();
  return NodeName(parts.first, rest.isEmpty ? null : rest.join(' · '));
}

/// 名字开头的那一面国旗单独拿出来：返回（国旗，其余的字）。开头没有国旗、或者去掉以后没有字的，
/// 国旗是 null，名字原样。传进来的是已经去掉不画的旗的名字（见 [displayNodeName]）。
(String?, String) splitFlag(String name) {
  bool indicator(int r) => r >= 0x1F1E6 && r <= 0x1F1FF;
  final runes = name.runes.toList();
  if (runes.length < 3 || !indicator(runes[0]) || !indicator(runes[1])) return (null, name);
  final rest = String.fromCharCodes(runes.skip(2)).trimLeft();
  return rest.isEmpty ? (null, name) : (String.fromCharCodes(runes.take(2)), rest);
}

/// [names] 里有没有别的名字主行（「|」前面的部分）和 [name] 的一样。
/// 例如「香港 | IEPL」和「香港 | 流媒体」：只写主行时分不开。
bool sharesPrimaryName(Iterable<String> names, String name) {
  final primary = splitNodeName(name).primary;
  return names.any((other) => other != name && splitNodeName(other).primary == primary);
}

/// 确认框里写的订阅名：名字是外部给的，没有长度限制，太长时截断，不把两颗按钮挤出屏幕。
/// 只截名字，后面的半句话要留着。长度限制和 `firstLineOf` 一样是 80 个码元；在字和字之间截，
/// 由几个码元拼成的一个字（例如国旗）不从中间断开，断开的半个字画不出来。
String shortName(String name) {
  final line = name.replaceAll(RegExp(r'[\n\r\v\f\u0085\u2028\u2029]+'), ' ');
  if (line.length <= 80) return line;
  final kept = StringBuffer();
  for (final char in line.characters) {
    if (kept.length + char.length > 80) break;
    kept.write(char);
  }
  return '$kept…';
}
