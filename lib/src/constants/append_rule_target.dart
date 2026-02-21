enum AppendRuleTarget {
  direct('DIRECT'),
  reject('REJECT'),
  match('MATCH');
  const AppendRuleTarget(this.name);
  final String name;
}