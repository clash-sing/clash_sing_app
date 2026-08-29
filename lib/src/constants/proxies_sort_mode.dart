/// 代理分组内节点的排序方式
enum ProxiesSortMode {
  /// 订阅配置中的原始顺序
  def('default'),

  /// 按节点名称排序(不区分大小写)
  name('name'),

  /// 按延迟升序排序,未测速的节点排在最后
  delay('delay');

  /// 持久化到 SettingsStorage 的标识值
  final String mode;

  const ProxiesSortMode(this.mode);

  /// 从持久化的标识值解析,无法匹配时回退到 [ProxiesSortMode.def]
  static ProxiesSortMode fromString(String? mode) {
    return ProxiesSortMode.values.firstWhere(
      (e) => e.mode == mode,
      orElse: () => ProxiesSortMode.def,
    );
  }
}
