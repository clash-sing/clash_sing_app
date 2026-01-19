extension NumUtil on num {
  /// 获取数字的位数
  String get toGB {
    return (toDouble() / 1024.0 / 1024.0 / 1024.0).toStringAsFixed(2);
  }
}