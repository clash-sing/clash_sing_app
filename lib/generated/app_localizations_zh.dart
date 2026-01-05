// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Chinese (`zh`).
class SZh extends S {
  SZh([String locale = 'zh']) : super(locale);

  @override
  String get appName => 'ClashSing';

  @override
  String get homePage => '首页';

  @override
  String get subscription => '订阅';

  @override
  String get settings => '设置';

  @override
  String get addSubscription => '添加订阅';

  @override
  String get editSubscription => '编辑订阅';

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
  String get totalData => '总量';

  @override
  String get requestNotificationPermissionError => '请求通知权限出错。';

  @override
  String get deniedNotificationPermissionTip => '为确保代理服务正常运行，我们需要您的通知权限。';

  @override
  String get permanentlyDeniedNotificationPermissionTip =>
      '通知权限已被永久拒绝。您需要前往手机的：\n「设置」>「应用」>「ClashSing」>「权限」中手动开启通知，以便代理服务正常运行。';

  @override
  String get ok => '确定';

  @override
  String get clashModeRule => '规则';

  @override
  String get clashModeDirect => '直连';

  @override
  String get clashModeGlobal => '全局';

  @override
  String get clashModeBlock => '阻断';

  @override
  String get speed => '速率';

  @override
  String get download => '下载';

  @override
  String get upload => '上传';

  @override
  String get connections => '连接数';

  @override
  String get connectionIn => '入站';

  @override
  String get connectionOut => '出站';

  @override
  String get status => '状态';

  @override
  String get memory => '内存';

  @override
  String get threads => '线程';

  @override
  String get testing => '测试中';

  @override
  String get logs => '日志';

  @override
  String get theme => '主题';

  @override
  String get appTheme => '应用主题';

  @override
  String get chooseTheme => '选择主题';

  @override
  String get systemDefault => '系统默认';

  @override
  String get themeLight => '浅色';

  @override
  String get themeDark => '深色';

  @override
  String get language => '语言';

  @override
  String get appLanguage => '应用语言';

  @override
  String get chooseLanguage => '选择语言';

  @override
  String get english => 'English';

  @override
  String get simplifiedChinese => '简体中文';
}
