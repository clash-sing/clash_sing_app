// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class SEn extends S {
  SEn([String locale = 'en']) : super(locale);

  @override
  String get appName => 'ClashSing';

  @override
  String get homePage => 'Home';

  @override
  String get subscription => 'Subs';

  @override
  String get settings => 'Settings';

  @override
  String get addSubscription => 'Add Subscription';

  @override
  String get subscriptionName => '订阅名称';

  @override
  String get subscriptionLink => '订阅链接';

  @override
  String get updateInterval => '更新周期';

  @override
  String get pleaseEnterSubscriptionLink => '请输入订阅链接';

  @override
  String get subscriptionLinkError => '订阅链接错误';

  @override
  String get minutes => '分钟';

  @override
  String get updateIntervalError => '至少 15 分钟';

  @override
  String get disabled => '已禁用';

  @override
  String get scanQRCode => '扫描二维码';

  @override
  String get selectFile => '选择文件';

  @override
  String get newSubscription => '新订阅';

  @override
  String get addSubscriptionLinkHint => 'http(s):// 或 file://';

  @override
  String get expirationDate => '到期时间';

  @override
  String get lastUpdatedDate => '最后更新';

  @override
  String get dataUsed => '已使用';

  @override
  String get totalData => '总流量';

  @override
  String get testing => '测试';
}
