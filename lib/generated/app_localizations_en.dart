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
  String get addSubscription => 'Add subscription';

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
  String get simplifiedChinese => '简体中文';

  @override
  String get traditionalChinese => '繁體中文';

  @override
  String get about => '关于';

  @override
  String get repositoryUrl => '代码仓库';

  @override
  String get projectHomepage => '项目主页';

  @override
  String get version => '版本';

  @override
  String get confirmDelete => '确认删除';

  @override
  String confirmDeleteMsg(String profileName) {
    return '确定要删除 \"$profileName\" 吗？';
  }

  @override
  String get cancel => '取消';

  @override
  String get delete => '删除';

  @override
  String get serviceNotRunning => '服务未运行';
}
