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
  String get homepage => 'Homepage';

  @override
  String get subscriptions => 'Subscriptions';

  @override
  String get settings => 'Settings';

  @override
  String get addSubscription => 'Add subscription';

  @override
  String get editSubscription => 'Edit subscription';

  @override
  String get subscriptionName => 'Subscription name';

  @override
  String get subscriptionLink => 'Subscription link';

  @override
  String get updateInterval => 'Update interval';

  @override
  String get pleaseEnterSubscriptionLink => 'Please enter subscription link';

  @override
  String get subscriptionLinkError => 'Invalid subscription link';

  @override
  String get minutes => 'minutes';

  @override
  String get updateIntervalError => 'At least 15 minutes';

  @override
  String get disabled => 'Disabled';

  @override
  String get scanQRCode => 'Scan QR code';

  @override
  String get selectFile => 'Select file';

  @override
  String get newSubscription => 'New subscription';

  @override
  String get addSubscriptionLinkHint => 'http(s):// or file://';

  @override
  String get expirationDate => 'Expiration date';

  @override
  String get lastUpdatedDate => 'Last updated';

  @override
  String get dataUsed => 'Data used';

  @override
  String get totalData => 'Total data';

  @override
  String get requestNotificationPermissionError =>
      'Error requesting notification permission.';

  @override
  String get deniedNotificationPermissionTip =>
      'To ensure the proxy service runs correctly, we need your notification permission.';

  @override
  String get permanentlyDeniedNotificationPermissionTip =>
      'Notification permission has been permanently denied. You need to go to your phone\'s:\n\'Settings\' > \'Apps\' > \'ClashSing\' > \'Permissions\' to manually enable notifications for the proxy service to run correctly.';

  @override
  String get ok => 'OK';

  @override
  String get rule => '规则';

  @override
  String get direct => '直连';

  @override
  String get global => '全局';

  @override
  String get block => '阻断';

  @override
  String get speed => 'Speed';

  @override
  String get download => 'Download';

  @override
  String get upload => 'Upload';

  @override
  String get connections => 'Connections';

  @override
  String get connectionIn => 'Inbound';

  @override
  String get connectionOut => 'Outbound';

  @override
  String get status => 'Status';

  @override
  String get memory => 'Memory';

  @override
  String get threads => 'Threads';

  @override
  String get testing => 'Testing';

  @override
  String get logs => 'Logs';

  @override
  String get theme => 'Theme';

  @override
  String get appTheme => 'App theme';

  @override
  String get chooseTheme => 'Choose theme';

  @override
  String get systemDefault => 'System default';

  @override
  String get themeLight => 'Light';

  @override
  String get themeDark => 'Dark';

  @override
  String get language => 'Language';

  @override
  String get appLanguage => 'App language';

  @override
  String get chooseLanguage => 'Choose language';

  @override
  String get english => 'English';

  @override
  String get simplifiedChinese => 'Simplified Chinese';

  @override
  String get traditionalChinese => 'Traditional Chinese';

  @override
  String get about => 'About';

  @override
  String get repositoryUrl => 'Repository URL';

  @override
  String get projectHomepage => 'Project homepage';

  @override
  String get version => 'Version';

  @override
  String get confirmDelete => 'Confirm delete';

  @override
  String confirmDeleteMsg(String profileName) {
    return 'Are you sure you want to delete \"$profileName\"?';
  }

  @override
  String get cancel => 'Cancel';

  @override
  String get delete => 'Delete';

  @override
  String get serviceNotRunning => 'Service not running';

  @override
  String get advancedConfiguration => '进阶配置';

  @override
  String get globalSettings => '全局设置';

  @override
  String get globalRulesDefinition => '全局规则定义';

  @override
  String get singBoxOverwrite => 'sing-box 覆写';

  @override
  String get logLevel => '日志等级';

  @override
  String get userAgent => 'User-Agent';

  @override
  String get testUrl => '测试 URL';

  @override
  String get allowLan => '局域网代理';

  @override
  String get lowMemoryMode => '低内存模式';

  @override
  String get outbounds => '节点';

  @override
  String get appendRules => '附加规则';

  @override
  String get addRule => '添加规则';

  @override
  String get confirmDeleteRule => '确认删除已选规则吗？';
}
