import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_zh.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of S
/// returned by `S.of(context)`.
///
/// Applications need to include `S.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'generated/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: S.localizationsDelegates,
///   supportedLocales: S.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the S.supportedLocales
/// property.
abstract class S {
  S(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static S of(BuildContext context) {
    return Localizations.of<S>(context, S)!;
  }

  static const LocalizationsDelegate<S> delegate = _SDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('zh'),
    Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'),
  ];

  /// No description provided for @appTitle.
  ///
  /// In zh, this message translates to:
  /// **'Clash Sing'**
  String get appTitle;

  /// No description provided for @homepage.
  ///
  /// In zh, this message translates to:
  /// **'主页'**
  String get homepage;

  /// No description provided for @subscriptions.
  ///
  /// In zh, this message translates to:
  /// **'订阅'**
  String get subscriptions;

  /// No description provided for @settings.
  ///
  /// In zh, this message translates to:
  /// **'设置'**
  String get settings;

  /// No description provided for @addSubscription.
  ///
  /// In zh, this message translates to:
  /// **'添加订阅'**
  String get addSubscription;

  /// No description provided for @editSubscription.
  ///
  /// In zh, this message translates to:
  /// **'编辑订阅'**
  String get editSubscription;

  /// No description provided for @subscriptionName.
  ///
  /// In zh, this message translates to:
  /// **'订阅名称'**
  String get subscriptionName;

  /// No description provided for @subscriptionLink.
  ///
  /// In zh, this message translates to:
  /// **'订阅链接'**
  String get subscriptionLink;

  /// No description provided for @updateInterval.
  ///
  /// In zh, this message translates to:
  /// **'更新周期'**
  String get updateInterval;

  /// No description provided for @pleaseEnterSubscriptionLink.
  ///
  /// In zh, this message translates to:
  /// **'请输入订阅链接'**
  String get pleaseEnterSubscriptionLink;

  /// No description provided for @subscriptionLinkError.
  ///
  /// In zh, this message translates to:
  /// **'订阅链接错误'**
  String get subscriptionLinkError;

  /// No description provided for @minutes.
  ///
  /// In zh, this message translates to:
  /// **'分钟'**
  String get minutes;

  /// No description provided for @updateIntervalError.
  ///
  /// In zh, this message translates to:
  /// **'至少 15 分钟'**
  String get updateIntervalError;

  /// No description provided for @disabled.
  ///
  /// In zh, this message translates to:
  /// **'已禁用'**
  String get disabled;

  /// No description provided for @subscriptionUpdating.
  ///
  /// In zh, this message translates to:
  /// **'正在更新订阅…'**
  String get subscriptionUpdating;

  /// No description provided for @scanQRCode.
  ///
  /// In zh, this message translates to:
  /// **'扫描二维码'**
  String get scanQRCode;

  /// No description provided for @selectFile.
  ///
  /// In zh, this message translates to:
  /// **'选择文件'**
  String get selectFile;

  /// No description provided for @newSubscription.
  ///
  /// In zh, this message translates to:
  /// **'新订阅'**
  String get newSubscription;

  /// No description provided for @addSubscriptionLinkHint.
  ///
  /// In zh, this message translates to:
  /// **'http(s):// 或 file://'**
  String get addSubscriptionLinkHint;

  /// No description provided for @requestNotificationPermissionError.
  ///
  /// In zh, this message translates to:
  /// **'请求通知权限出错。'**
  String get requestNotificationPermissionError;

  /// No description provided for @deniedNotificationPermissionTip.
  ///
  /// In zh, this message translates to:
  /// **'为确保代理服务正常运行，我们需要您的通知权限。'**
  String get deniedNotificationPermissionTip;

  /// No description provided for @permanentlyDeniedNotificationPermissionTip.
  ///
  /// In zh, this message translates to:
  /// **'通知权限已被永久拒绝。您需要前往手机的：\n「设置」>「应用」>「ClashSing」>「权限」中手动开启通知，以便代理服务正常运行。'**
  String get permanentlyDeniedNotificationPermissionTip;

  /// No description provided for @ok.
  ///
  /// In zh, this message translates to:
  /// **'确定'**
  String get ok;

  /// No description provided for @rule.
  ///
  /// In zh, this message translates to:
  /// **'规则'**
  String get rule;

  /// No description provided for @direct.
  ///
  /// In zh, this message translates to:
  /// **'直连'**
  String get direct;

  /// No description provided for @global.
  ///
  /// In zh, this message translates to:
  /// **'全局'**
  String get global;

  /// No description provided for @block.
  ///
  /// In zh, this message translates to:
  /// **'阻断'**
  String get block;

  /// No description provided for @download.
  ///
  /// In zh, this message translates to:
  /// **'下载'**
  String get download;

  /// No description provided for @upload.
  ///
  /// In zh, this message translates to:
  /// **'上传'**
  String get upload;

  /// No description provided for @logs.
  ///
  /// In zh, this message translates to:
  /// **'日志'**
  String get logs;

  /// No description provided for @theme.
  ///
  /// In zh, this message translates to:
  /// **'主题'**
  String get theme;

  /// No description provided for @appTheme.
  ///
  /// In zh, this message translates to:
  /// **'应用主题'**
  String get appTheme;

  /// No description provided for @chooseTheme.
  ///
  /// In zh, this message translates to:
  /// **'选择主题'**
  String get chooseTheme;

  /// No description provided for @systemDefault.
  ///
  /// In zh, this message translates to:
  /// **'系统默认'**
  String get systemDefault;

  /// No description provided for @themeLight.
  ///
  /// In zh, this message translates to:
  /// **'浅色'**
  String get themeLight;

  /// No description provided for @themeDark.
  ///
  /// In zh, this message translates to:
  /// **'深色'**
  String get themeDark;

  /// No description provided for @language.
  ///
  /// In zh, this message translates to:
  /// **'语言'**
  String get language;

  /// No description provided for @appLanguage.
  ///
  /// In zh, this message translates to:
  /// **'应用语言'**
  String get appLanguage;

  /// No description provided for @chooseLanguage.
  ///
  /// In zh, this message translates to:
  /// **'选择语言'**
  String get chooseLanguage;

  /// No description provided for @english.
  ///
  /// In zh, this message translates to:
  /// **'English'**
  String get english;

  /// No description provided for @simplifiedChinese.
  ///
  /// In zh, this message translates to:
  /// **'简体中文'**
  String get simplifiedChinese;

  /// No description provided for @traditionalChinese.
  ///
  /// In zh, this message translates to:
  /// **'繁體中文'**
  String get traditionalChinese;

  /// No description provided for @about.
  ///
  /// In zh, this message translates to:
  /// **'关于'**
  String get about;

  /// No description provided for @repositoryUrl.
  ///
  /// In zh, this message translates to:
  /// **'代码仓库'**
  String get repositoryUrl;

  /// No description provided for @projectHomepage.
  ///
  /// In zh, this message translates to:
  /// **'项目主页'**
  String get projectHomepage;

  /// No description provided for @version.
  ///
  /// In zh, this message translates to:
  /// **'版本'**
  String get version;

  /// No description provided for @confirmDelete.
  ///
  /// In zh, this message translates to:
  /// **'确认删除'**
  String get confirmDelete;

  /// No description provided for @confirmDeleteMsg.
  ///
  /// In zh, this message translates to:
  /// **'确定要删除订阅 \"{profileName}\" 吗？此操作不可撤销。'**
  String confirmDeleteMsg(String profileName);

  /// No description provided for @cancel.
  ///
  /// In zh, this message translates to:
  /// **'取消'**
  String get cancel;

  /// No description provided for @delete.
  ///
  /// In zh, this message translates to:
  /// **'删除'**
  String get delete;

  /// No description provided for @serviceNotRunning.
  ///
  /// In zh, this message translates to:
  /// **'服务未运行'**
  String get serviceNotRunning;

  /// No description provided for @advancedConfiguration.
  ///
  /// In zh, this message translates to:
  /// **'进阶配置'**
  String get advancedConfiguration;

  /// No description provided for @globalSettings.
  ///
  /// In zh, this message translates to:
  /// **'全局设置'**
  String get globalSettings;

  /// No description provided for @logLevel.
  ///
  /// In zh, this message translates to:
  /// **'日志等级'**
  String get logLevel;

  /// No description provided for @userAgent.
  ///
  /// In zh, this message translates to:
  /// **'User-Agent'**
  String get userAgent;

  /// No description provided for @testUrl.
  ///
  /// In zh, this message translates to:
  /// **'测试 URL'**
  String get testUrl;

  /// No description provided for @outbounds.
  ///
  /// In zh, this message translates to:
  /// **'节点'**
  String get outbounds;

  /// No description provided for @appendRules.
  ///
  /// In zh, this message translates to:
  /// **'附加规则'**
  String get appendRules;

  /// No description provided for @addRule.
  ///
  /// In zh, this message translates to:
  /// **'添加规则'**
  String get addRule;

  /// No description provided for @pleaseInputRule.
  ///
  /// In zh, this message translates to:
  /// **'请输入规则'**
  String get pleaseInputRule;

  /// No description provided for @ruleFormatError.
  ///
  /// In zh, this message translates to:
  /// **'规则格式错误'**
  String get ruleFormatError;

  /// No description provided for @applyAppendRulesToast.
  ///
  /// In zh, this message translates to:
  /// **'附加规则已生效。'**
  String get applyAppendRulesToast;

  /// No description provided for @confirmDeleteRule.
  ///
  /// In zh, this message translates to:
  /// **'确认删除已选规则吗？'**
  String get confirmDeleteRule;

  /// No description provided for @ruleLabelDomain.
  ///
  /// In zh, this message translates to:
  /// **'域名'**
  String get ruleLabelDomain;

  /// No description provided for @ruleDescDomain.
  ///
  /// In zh, this message translates to:
  /// **'匹配完整域名。'**
  String get ruleDescDomain;

  /// No description provided for @ruleLabelDomainSuffix.
  ///
  /// In zh, this message translates to:
  /// **'域名后缀'**
  String get ruleLabelDomainSuffix;

  /// No description provided for @ruleDescDomainSuffix.
  ///
  /// In zh, this message translates to:
  /// **'匹配域名后缀。'**
  String get ruleDescDomainSuffix;

  /// No description provided for @ruleLabelDomainKeyword.
  ///
  /// In zh, this message translates to:
  /// **'域名关键字'**
  String get ruleLabelDomainKeyword;

  /// No description provided for @ruleDescDomainKeyword.
  ///
  /// In zh, this message translates to:
  /// **'匹配域名关键字。'**
  String get ruleDescDomainKeyword;

  /// No description provided for @ruleLabelDomainRegex.
  ///
  /// In zh, this message translates to:
  /// **'域名正则表达式'**
  String get ruleLabelDomainRegex;

  /// No description provided for @ruleDescDomainRegex.
  ///
  /// In zh, this message translates to:
  /// **'匹配域名正则表达式。'**
  String get ruleDescDomainRegex;

  /// No description provided for @ruleLabelPackageName.
  ///
  /// In zh, this message translates to:
  /// **'包名'**
  String get ruleLabelPackageName;

  /// No description provided for @ruleDescPackageName.
  ///
  /// In zh, this message translates to:
  /// **'匹配 Android 应用包名。'**
  String get ruleDescPackageName;

  /// No description provided for @ruleLabelIpCidr.
  ///
  /// In zh, this message translates to:
  /// **'IP 地址 / CIDR 网段'**
  String get ruleLabelIpCidr;

  /// No description provided for @ruleDescIpCidr.
  ///
  /// In zh, this message translates to:
  /// **'匹配目标 IP 地址或 CIDR 网段。'**
  String get ruleDescIpCidr;

  /// No description provided for @ruleLabelSourceIpCidr.
  ///
  /// In zh, this message translates to:
  /// **'源 IP 地址 / CIDR 网段'**
  String get ruleLabelSourceIpCidr;

  /// No description provided for @ruleDescSourceIpCidr.
  ///
  /// In zh, this message translates to:
  /// **'匹配源 IP 地址或 CIDR 网段。'**
  String get ruleDescSourceIpCidr;

  /// No description provided for @ruleLabelPort.
  ///
  /// In zh, this message translates to:
  /// **'端口'**
  String get ruleLabelPort;

  /// No description provided for @ruleDescPort.
  ///
  /// In zh, this message translates to:
  /// **'匹配端口号。'**
  String get ruleDescPort;

  /// No description provided for @ruleLabelPortRange.
  ///
  /// In zh, this message translates to:
  /// **'端口范围'**
  String get ruleLabelPortRange;

  /// No description provided for @ruleDescPortRange.
  ///
  /// In zh, this message translates to:
  /// **'匹配端口范围。'**
  String get ruleDescPortRange;

  /// No description provided for @ruleLabelSourcePort.
  ///
  /// In zh, this message translates to:
  /// **'源端口'**
  String get ruleLabelSourcePort;

  /// No description provided for @ruleDescSourcePort.
  ///
  /// In zh, this message translates to:
  /// **'匹配源端口号。'**
  String get ruleDescSourcePort;

  /// No description provided for @ruleLabelSourcePortRange.
  ///
  /// In zh, this message translates to:
  /// **'源端口范围'**
  String get ruleLabelSourcePortRange;

  /// No description provided for @ruleDescSourcePortRange.
  ///
  /// In zh, this message translates to:
  /// **'匹配源端口范围。'**
  String get ruleDescSourcePortRange;

  /// No description provided for @splitTunneling.
  ///
  /// In zh, this message translates to:
  /// **'分应用代理'**
  String get splitTunneling;

  /// No description provided for @off.
  ///
  /// In zh, this message translates to:
  /// **'关闭'**
  String get off;

  /// No description provided for @whitelist.
  ///
  /// In zh, this message translates to:
  /// **'白名单'**
  String get whitelist;

  /// No description provided for @whitelistDesc.
  ///
  /// In zh, this message translates to:
  /// **'仅所选应用通过代理访问网络'**
  String get whitelistDesc;

  /// No description provided for @blacklist.
  ///
  /// In zh, this message translates to:
  /// **'黑名单'**
  String get blacklist;

  /// No description provided for @blacklistDesc.
  ///
  /// In zh, this message translates to:
  /// **'所选应用不通过代理访问网络'**
  String get blacklistDesc;

  /// No description provided for @selected.
  ///
  /// In zh, this message translates to:
  /// **'已选'**
  String get selected;

  /// No description provided for @activeSubscription.
  ///
  /// In zh, this message translates to:
  /// **'当前订阅'**
  String get activeSubscription;

  /// No description provided for @proxyCount.
  ///
  /// In zh, this message translates to:
  /// **'节点数'**
  String get proxyCount;

  /// No description provided for @used.
  ///
  /// In zh, this message translates to:
  /// **'已用'**
  String get used;

  /// No description provided for @total.
  ///
  /// In zh, this message translates to:
  /// **'总量'**
  String get total;

  /// No description provided for @expiryTime.
  ///
  /// In zh, this message translates to:
  /// **'到期时间'**
  String get expiryTime;

  /// No description provided for @lastUpdated.
  ///
  /// In zh, this message translates to:
  /// **'上次更新'**
  String get lastUpdated;

  /// No description provided for @tapToConnect.
  ///
  /// In zh, this message translates to:
  /// **'点击连接'**
  String get tapToConnect;

  /// No description provided for @connecting.
  ///
  /// In zh, this message translates to:
  /// **'连接中'**
  String get connecting;

  /// No description provided for @connected.
  ///
  /// In zh, this message translates to:
  /// **'已连接'**
  String get connected;

  /// No description provided for @disconnecting.
  ///
  /// In zh, this message translates to:
  /// **'断开连接'**
  String get disconnecting;

  /// No description provided for @pleaseWait.
  ///
  /// In zh, this message translates to:
  /// **'请稍候...'**
  String get pleaseWait;

  /// No description provided for @selectedProxy.
  ///
  /// In zh, this message translates to:
  /// **'当前节点'**
  String get selectedProxy;

  /// No description provided for @allProxies.
  ///
  /// In zh, this message translates to:
  /// **'全部节点'**
  String get allProxies;

  /// No description provided for @proxyGroup.
  ///
  /// In zh, this message translates to:
  /// **'代理组'**
  String get proxyGroup;

  /// No description provided for @proxyManagement.
  ///
  /// In zh, this message translates to:
  /// **'节点管理'**
  String get proxyManagement;

  /// No description provided for @expandAll.
  ///
  /// In zh, this message translates to:
  /// **'全部展开'**
  String get expandAll;

  /// No description provided for @collapseAll.
  ///
  /// In zh, this message translates to:
  /// **'全部折叠'**
  String get collapseAll;

  /// No description provided for @subscriptionManagement.
  ///
  /// In zh, this message translates to:
  /// **'订阅管理'**
  String get subscriptionManagement;

  /// No description provided for @proxyLogs.
  ///
  /// In zh, this message translates to:
  /// **'代理日志'**
  String get proxyLogs;

  /// No description provided for @defaultValue.
  ///
  /// In zh, this message translates to:
  /// **'默认'**
  String get defaultValue;

  /// No description provided for @noSubscriptions.
  ///
  /// In zh, this message translates to:
  /// **'暂无订阅'**
  String get noSubscriptions;

  /// No description provided for @importSubscriptionTip.
  ///
  /// In zh, this message translates to:
  /// **'点击导入订阅以开始使用'**
  String get importSubscriptionTip;

  /// No description provided for @serviceNotInstalledTitle.
  ///
  /// In zh, this message translates to:
  /// **'未检测到系统服务'**
  String get serviceNotInstalledTitle;

  /// No description provided for @serviceNotInstalledMessage.
  ///
  /// In zh, this message translates to:
  /// **'代理功能依赖的 clash_sing_service 尚未安装。'**
  String get serviceNotInstalledMessage;

  /// No description provided for @desktopSection.
  ///
  /// In zh, this message translates to:
  /// **'桌面'**
  String get desktopSection;

  /// No description provided for @minimizeToTrayTitle.
  ///
  /// In zh, this message translates to:
  /// **'关闭时最小化到托盘'**
  String get minimizeToTrayTitle;

  /// No description provided for @minimizeToTraySubtitle.
  ///
  /// In zh, this message translates to:
  /// **'关闭窗口时隐藏到系统托盘,后台继续运行'**
  String get minimizeToTraySubtitle;

  /// No description provided for @allowInsecureTitle.
  ///
  /// In zh, this message translates to:
  /// **'允许不安全连接（全局默认）'**
  String get allowInsecureTitle;

  /// No description provided for @allowInsecureSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'下载订阅时跳过 HTTPS 证书校验。仅当订阅站点证书异常时临时开启,存在被窃听风险'**
  String get allowInsecureSubtitle;

  /// No description provided for @errCertVerifyFailed.
  ///
  /// In zh, this message translates to:
  /// **'{host} 的证书校验失败:站点证书链可能不完整或不受信任。若确认可信,可在 设置 → 进阶配置 中开启「允许不安全连接」'**
  String errCertVerifyFailed(String host);

  /// No description provided for @launchAtLoginTitle.
  ///
  /// In zh, this message translates to:
  /// **'开机自启'**
  String get launchAtLoginTitle;

  /// No description provided for @launchAtLoginSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'登录 Windows 时自动启动本应用'**
  String get launchAtLoginSubtitle;

  /// No description provided for @keepProxyOnExitTitle.
  ///
  /// In zh, this message translates to:
  /// **'退出程序时保持代理开启'**
  String get keepProxyOnExitTitle;

  /// No description provided for @keepProxyOnExitSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'开启后，退出应用时代理继续在后台运行；默认关闭，退出时会一并停止代理'**
  String get keepProxyOnExitSubtitle;

  /// No description provided for @trayShowWindow.
  ///
  /// In zh, this message translates to:
  /// **'显示主窗口'**
  String get trayShowWindow;

  /// No description provided for @trayExit.
  ///
  /// In zh, this message translates to:
  /// **'退出'**
  String get trayExit;

  /// No description provided for @optionalInput.
  ///
  /// In zh, this message translates to:
  /// **'（选填）'**
  String get optionalInput;

  /// No description provided for @proxyMode.
  ///
  /// In zh, this message translates to:
  /// **'代理模式'**
  String get proxyMode;

  /// No description provided for @proxyModeTun.
  ///
  /// In zh, this message translates to:
  /// **'Tun 模式'**
  String get proxyModeTun;

  /// No description provided for @proxyModeSystemProxy.
  ///
  /// In zh, this message translates to:
  /// **'系统代理'**
  String get proxyModeSystemProxy;

  /// No description provided for @systemProxyPort.
  ///
  /// In zh, this message translates to:
  /// **'系统代理端口'**
  String get systemProxyPort;

  /// No description provided for @systemProxyModeTip.
  ///
  /// In zh, this message translates to:
  /// **'系统代理仅覆盖遵守系统代理设置的应用（如浏览器），命令行工具/UWP 应用可能不走代理。'**
  String get systemProxyModeTip;

  /// No description provided for @sortBy.
  ///
  /// In zh, this message translates to:
  /// **'排序'**
  String get sortBy;

  /// No description provided for @sortDefault.
  ///
  /// In zh, this message translates to:
  /// **'默认'**
  String get sortDefault;

  /// No description provided for @sortByName.
  ///
  /// In zh, this message translates to:
  /// **'名称'**
  String get sortByName;

  /// No description provided for @sortByDelay.
  ///
  /// In zh, this message translates to:
  /// **'延迟'**
  String get sortByDelay;

  /// No description provided for @checkUpdate.
  ///
  /// In zh, this message translates to:
  /// **'检查更新'**
  String get checkUpdate;

  /// No description provided for @autoCheckUpdateTitle.
  ///
  /// In zh, this message translates to:
  /// **'自动检查更新'**
  String get autoCheckUpdateTitle;

  /// No description provided for @autoCheckUpdateSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'启动时检查新版本，有更新时提醒'**
  String get autoCheckUpdateSubtitle;

  /// No description provided for @checkingUpdate.
  ///
  /// In zh, this message translates to:
  /// **'正在检查更新…'**
  String get checkingUpdate;

  /// No description provided for @updateAvailableTitle.
  ///
  /// In zh, this message translates to:
  /// **'发现新版本'**
  String get updateAvailableTitle;

  /// No description provided for @updateAvailableMessage.
  ///
  /// In zh, this message translates to:
  /// **'最新版本 {latest}，当前版本 {current}'**
  String updateAvailableMessage(String latest, String current);

  /// No description provided for @alreadyLatest.
  ///
  /// In zh, this message translates to:
  /// **'已是最新版本'**
  String get alreadyLatest;

  /// No description provided for @checkUpdateFailed.
  ///
  /// In zh, this message translates to:
  /// **'检查更新失败，请稍后重试'**
  String get checkUpdateFailed;

  /// No description provided for @goToDownload.
  ///
  /// In zh, this message translates to:
  /// **'前往下载'**
  String get goToDownload;

  /// No description provided for @webImport.
  ///
  /// In zh, this message translates to:
  /// **'Web 导入'**
  String get webImport;

  /// No description provided for @webImportTip.
  ///
  /// In zh, this message translates to:
  /// **'用手机相机扫描下方二维码，或在浏览器打开以下地址，粘贴订阅链接发送到 TV'**
  String get webImportTip;

  /// No description provided for @webImportWaiting.
  ///
  /// In zh, this message translates to:
  /// **'等待手机提交…'**
  String get webImportWaiting;

  /// No description provided for @webImportSuccess.
  ///
  /// In zh, this message translates to:
  /// **'导入成功'**
  String get webImportSuccess;

  /// No description provided for @webImportFailed.
  ///
  /// In zh, this message translates to:
  /// **'导入失败'**
  String get webImportFailed;

  /// No description provided for @webImportTimeout.
  ///
  /// In zh, this message translates to:
  /// **'等待超时，请重试'**
  String get webImportTimeout;

  /// No description provided for @setAsCurrent.
  ///
  /// In zh, this message translates to:
  /// **'设为当前订阅'**
  String get setAsCurrent;

  /// No description provided for @syncSubscription.
  ///
  /// In zh, this message translates to:
  /// **'更新订阅'**
  String get syncSubscription;

  /// No description provided for @deleteSubscription.
  ///
  /// In zh, this message translates to:
  /// **'删除订阅'**
  String get deleteSubscription;

  /// No description provided for @clashMode.
  ///
  /// In zh, this message translates to:
  /// **'Clash 模式'**
  String get clashMode;

  /// No description provided for @port.
  ///
  /// In zh, this message translates to:
  /// **'端口'**
  String get port;

  /// No description provided for @helperUpdateDialogTitle.
  ///
  /// In zh, this message translates to:
  /// **'发现服务组件新版本'**
  String get helperUpdateDialogTitle;

  /// No description provided for @helperUpdateDialogMessage.
  ///
  /// In zh, this message translates to:
  /// **'Clash Sing 服务需要重启后才能应用新版本，期间将短暂请求管理员权限。'**
  String get helperUpdateDialogMessage;

  /// No description provided for @helperUpdateRestartNow.
  ///
  /// In zh, this message translates to:
  /// **'立即重启'**
  String get helperUpdateRestartNow;

  /// No description provided for @helperUpdateSkip.
  ///
  /// In zh, this message translates to:
  /// **'本次跳过'**
  String get helperUpdateSkip;

  /// No description provided for @helperUpdateRestarting.
  ///
  /// In zh, this message translates to:
  /// **'正在重启服务，请稍候…'**
  String get helperUpdateRestarting;

  /// No description provided for @serviceRestoreDialogTitle.
  ///
  /// In zh, this message translates to:
  /// **'系统服务未运行'**
  String get serviceRestoreDialogTitle;

  /// No description provided for @serviceRestoreDialogMessage.
  ///
  /// In zh, this message translates to:
  /// **'Clash Sing 系统服务已被停止，需要先启动才能连接，期间将短暂请求管理员权限。'**
  String get serviceRestoreDialogMessage;

  /// No description provided for @serviceRestoreStartNow.
  ///
  /// In zh, this message translates to:
  /// **'启动服务'**
  String get serviceRestoreStartNow;

  /// No description provided for @serviceRestoreCancel.
  ///
  /// In zh, this message translates to:
  /// **'取消'**
  String get serviceRestoreCancel;

  /// No description provided for @serviceRestoreStarting.
  ///
  /// In zh, this message translates to:
  /// **'正在启动服务，请稍候…'**
  String get serviceRestoreStarting;

  /// No description provided for @on.
  ///
  /// In zh, this message translates to:
  /// **'开启'**
  String get on;

  /// No description provided for @followGlobalDefault.
  ///
  /// In zh, this message translates to:
  /// **'跟随全局'**
  String get followGlobalDefault;

  /// No description provided for @skipCertificateCheck.
  ///
  /// In zh, this message translates to:
  /// **'跳过证书校验'**
  String get skipCertificateCheck;

  /// No description provided for @subscriptionPersonalizationTitle.
  ///
  /// In zh, this message translates to:
  /// **'个性化设置'**
  String get subscriptionPersonalizationTitle;

  /// No description provided for @subscriptionAppendRules.
  ///
  /// In zh, this message translates to:
  /// **'本订阅的附加规则'**
  String get subscriptionAppendRules;

  /// No description provided for @appendRulesGlobalTitle.
  ///
  /// In zh, this message translates to:
  /// **'全局规则'**
  String get appendRulesGlobalTitle;

  /// No description provided for @appendRulesProfileTitle.
  ///
  /// In zh, this message translates to:
  /// **'本订阅规则'**
  String get appendRulesProfileTitle;

  /// No description provided for @globalSettingsDefaultUserAgent.
  ///
  /// In zh, this message translates to:
  /// **'默认 User-Agent'**
  String get globalSettingsDefaultUserAgent;

  /// No description provided for @globalSettingsDefaultTestUrl.
  ///
  /// In zh, this message translates to:
  /// **'默认测试 URL'**
  String get globalSettingsDefaultTestUrl;

  /// No description provided for @vpnRuleSetDownloadFailed.
  ///
  /// In zh, this message translates to:
  /// **'首次连接需要下载分流规则，下载失败，请检查网络后重试'**
  String get vpnRuleSetDownloadFailed;

  /// No description provided for @testLatency.
  ///
  /// In zh, this message translates to:
  /// **'测试延迟'**
  String get testLatency;

  /// No description provided for @testGroupLatency.
  ///
  /// In zh, this message translates to:
  /// **'测试本组延迟'**
  String get testGroupLatency;

  /// No description provided for @refreshIp.
  ///
  /// In zh, this message translates to:
  /// **'刷新 IP 信息'**
  String get refreshIp;

  /// No description provided for @switchToListView.
  ///
  /// In zh, this message translates to:
  /// **'切换为列表'**
  String get switchToListView;

  /// No description provided for @switchToGridView.
  ///
  /// In zh, this message translates to:
  /// **'切换为网格'**
  String get switchToGridView;

  /// No description provided for @syncAllSubscriptions.
  ///
  /// In zh, this message translates to:
  /// **'更新全部订阅'**
  String get syncAllSubscriptions;

  /// No description provided for @save.
  ///
  /// In zh, this message translates to:
  /// **'保存'**
  String get save;

  /// No description provided for @importSubscription.
  ///
  /// In zh, this message translates to:
  /// **'导入'**
  String get importSubscription;

  /// No description provided for @applyAppendRules.
  ///
  /// In zh, this message translates to:
  /// **'应用规则'**
  String get applyAppendRules;

  /// No description provided for @selectAll.
  ///
  /// In zh, this message translates to:
  /// **'全选'**
  String get selectAll;

  /// No description provided for @deselectAll.
  ///
  /// In zh, this message translates to:
  /// **'取消全选'**
  String get deselectAll;

  /// No description provided for @clearLogs.
  ///
  /// In zh, this message translates to:
  /// **'清空日志'**
  String get clearLogs;

  /// No description provided for @pauseLogs.
  ///
  /// In zh, this message translates to:
  /// **'暂停'**
  String get pauseLogs;

  /// No description provided for @resumeLogs.
  ///
  /// In zh, this message translates to:
  /// **'继续'**
  String get resumeLogs;

  /// No description provided for @filterLogLevel.
  ///
  /// In zh, this message translates to:
  /// **'筛选日志等级'**
  String get filterLogLevel;

  /// No description provided for @paste.
  ///
  /// In zh, this message translates to:
  /// **'粘贴'**
  String get paste;

  /// No description provided for @ipFetchFailed.
  ///
  /// In zh, this message translates to:
  /// **'IP 地址获取失败'**
  String get ipFetchFailed;

  /// No description provided for @noProxies.
  ///
  /// In zh, this message translates to:
  /// **'暂无节点'**
  String get noProxies;

  /// No description provided for @noProxiesTip.
  ///
  /// In zh, this message translates to:
  /// **'导入订阅后，节点显示在这里。'**
  String get noProxiesTip;

  /// No description provided for @vpnPermissionDenied.
  ///
  /// In zh, this message translates to:
  /// **'没有 VPN 权限，无法连接。请再点一次连接，并在系统弹窗里选择允许。'**
  String get vpnPermissionDenied;

  /// No description provided for @errSubscriptionTimeout.
  ///
  /// In zh, this message translates to:
  /// **'连接订阅服务器超时，请检查网络后重试'**
  String get errSubscriptionTimeout;

  /// No description provided for @errSubscriptionReceiveTimeout.
  ///
  /// In zh, this message translates to:
  /// **'订阅服务器长时间没有响应，请稍后重试'**
  String get errSubscriptionReceiveTimeout;

  /// No description provided for @errSubscriptionNetworkUnreachable.
  ///
  /// In zh, this message translates to:
  /// **'无法连接订阅服务器，请检查网络或订阅地址'**
  String get errSubscriptionNetworkUnreachable;

  /// No description provided for @errSubscriptionDownloadFailed.
  ///
  /// In zh, this message translates to:
  /// **'订阅下载失败，请稍后重试'**
  String get errSubscriptionDownloadFailed;

  /// No description provided for @errSubscriptionHttpStatus.
  ///
  /// In zh, this message translates to:
  /// **'订阅下载失败（HTTP {statusCode}），请检查订阅链接是否有效'**
  String errSubscriptionHttpStatus(int statusCode);

  /// No description provided for @splitTunnelingSaved.
  ///
  /// In zh, this message translates to:
  /// **'已保存。已连接时，断开再连接后生效。'**
  String get splitTunnelingSaved;

  /// No description provided for @splitTunnelingOffDesc.
  ///
  /// In zh, this message translates to:
  /// **'全部应用都通过代理访问网络'**
  String get splitTunnelingOffDesc;

  /// No description provided for @noLogs.
  ///
  /// In zh, this message translates to:
  /// **'暂无日志'**
  String get noLogs;

  /// No description provided for @startProxyFirst.
  ///
  /// In zh, this message translates to:
  /// **'请先启动代理服务'**
  String get startProxyFirst;

  /// No description provided for @unsupportedSubscriptionFile.
  ///
  /// In zh, this message translates to:
  /// **'只能选 json、yaml、yml、txt 文件'**
  String get unsupportedSubscriptionFile;
}

class _SDelegate extends LocalizationsDelegate<S> {
  const _SDelegate();

  @override
  Future<S> load(Locale locale) {
    return SynchronousFuture<S>(lookupS(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'zh'].contains(locale.languageCode);

  @override
  bool shouldReload(_SDelegate old) => false;
}

S lookupS(Locale locale) {
  // Lookup logic when language+script codes are specified.
  switch (locale.languageCode) {
    case 'zh':
      {
        switch (locale.scriptCode) {
          case 'Hant':
            return SZhHant();
        }
        break;
      }
  }

  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return SEn();
    case 'zh':
      return SZh();
  }

  throw FlutterError(
    'S.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
