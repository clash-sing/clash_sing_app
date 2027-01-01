import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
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
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        ...GlobalMaterialLocalizations.delegates,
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
  /// **'项目主页'**
  String get homepage;

  /// No description provided for @subscriptions.
  ///
  /// In zh, this message translates to:
  /// **'订阅'**
  String get subscriptions;

  /// No description provided for @subscriptionLabel.
  ///
  /// In zh, this message translates to:
  /// **'订阅'**
  String get subscriptionLabel;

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

  /// No description provided for @minutes.
  ///
  /// In zh, this message translates to:
  /// **'分钟'**
  String get minutes;

  /// No description provided for @intervalInDays.
  ///
  /// In zh, this message translates to:
  /// **'= {days} 天'**
  String intervalInDays(int days);

  /// No description provided for @intervalInHours.
  ///
  /// In zh, this message translates to:
  /// **'= {hours} 小时'**
  String intervalInHours(int hours);

  /// No description provided for @updateIntervalError.
  ///
  /// In zh, this message translates to:
  /// **'至少 15 分钟'**
  String get updateIntervalError;

  /// No description provided for @disabled.
  ///
  /// In zh, this message translates to:
  /// **'不自动更新'**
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
  /// **'粘贴订阅链接'**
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

  /// No description provided for @deniedLocalNetworkPermissionTip.
  ///
  /// In zh, this message translates to:
  /// **'没有本地网络权限：开着 VPN 时，连不上路由器、NAS 等局域网设备。'**
  String get deniedLocalNetworkPermissionTip;

  /// No description provided for @permanentlyDeniedLocalNetworkPermissionTip.
  ///
  /// In zh, this message translates to:
  /// **'本地网络权限已关闭：开着 VPN 时，连不上路由器、NAS 等局域网设备。在「权限」>「附近的设备」中允许。'**
  String get permanentlyDeniedLocalNetworkPermissionTip;

  /// No description provided for @goToSettings.
  ///
  /// In zh, this message translates to:
  /// **'去设置'**
  String get goToSettings;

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

  /// 删除一个订阅前的确认框：标题写着删哪一个，说明接 cannotUndo
  ///
  /// In zh, this message translates to:
  /// **'删除「{name}」？'**
  String deleteNamedTitle(String name);

  /// 确认框的说明：标题已经写了删什么
  ///
  /// In zh, this message translates to:
  /// **'此操作不可撤销。'**
  String get cannotUndo;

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
  /// **'日志级别'**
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

  /// No description provided for @ruleInputHint.
  ///
  /// In zh, this message translates to:
  /// **'域名、IP、端口或{app}'**
  String ruleInputHint(String app);

  /// 不支持按应用/进程匹配规则的平台（如 macOS）输入框占位提示
  ///
  /// In zh, this message translates to:
  /// **'域名、IP 或端口'**
  String get ruleInputHintNoApp;

  /// No description provided for @ruleMatchBy.
  ///
  /// In zh, this message translates to:
  /// **'匹配方式'**
  String get ruleMatchBy;

  /// No description provided for @ruleMatchAuto.
  ///
  /// In zh, this message translates to:
  /// **'自动识别'**
  String get ruleMatchAuto;

  /// No description provided for @ruleMatchPick.
  ///
  /// In zh, this message translates to:
  /// **'请选择'**
  String get ruleMatchPick;

  /// No description provided for @ruleMatchUnknown.
  ///
  /// In zh, this message translates to:
  /// **'请选择匹配方式'**
  String get ruleMatchUnknown;

  /// 桌面规则页：内容认不出、要自己选匹配方式时的说明和报错
  ///
  /// In zh, this message translates to:
  /// **'认不出这是什么，选一个匹配方式'**
  String get ruleTypeNeeded;

  /// No description provided for @ruleGroupSites.
  ///
  /// In zh, this message translates to:
  /// **'网站'**
  String get ruleGroupSites;

  /// No description provided for @ruleGroupApps.
  ///
  /// In zh, this message translates to:
  /// **'应用'**
  String get ruleGroupApps;

  /// No description provided for @ruleGroupAddresses.
  ///
  /// In zh, this message translates to:
  /// **'地址'**
  String get ruleGroupAddresses;

  /// No description provided for @ruleGroupSources.
  ///
  /// In zh, this message translates to:
  /// **'来源'**
  String get ruleGroupSources;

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

  /// No description provided for @ruleToolHint.
  ///
  /// In zh, this message translates to:
  /// **'按 Enter 添加。可以直接粘贴网址。'**
  String get ruleToolHint;

  /// No description provided for @ruleToolHintMac.
  ///
  /// In zh, this message translates to:
  /// **'按 Return 添加。可以直接粘贴网址。'**
  String get ruleToolHintMac;

  /// No description provided for @ruleMatchAs.
  ///
  /// In zh, this message translates to:
  /// **'按 {value} 匹配'**
  String ruleMatchAs(String value);

  /// No description provided for @ruleContent.
  ///
  /// In zh, this message translates to:
  /// **'内容'**
  String get ruleContent;

  /// No description provided for @ruleTarget.
  ///
  /// In zh, this message translates to:
  /// **'去向'**
  String get ruleTarget;

  /// No description provided for @rulesEmpty.
  ///
  /// In zh, this message translates to:
  /// **'还没有规则。规则可以让指定的网站或程序直连、走代理或阻断。'**
  String get rulesEmpty;

  /// No description provided for @rulesEmptyNoApps.
  ///
  /// In zh, this message translates to:
  /// **'还没有规则。规则可以让指定的网站直连、走代理或阻断。'**
  String get rulesEmptyNoApps;

  /// 桌面附加规则页：加好一条规则后读屏播报，value 是规则的内容
  ///
  /// In zh, this message translates to:
  /// **'已添加 {value}'**
  String a11yRuleAdded(String value);

  /// No description provided for @copyRuleValue.
  ///
  /// In zh, this message translates to:
  /// **'复制内容'**
  String get copyRuleValue;

  /// No description provided for @rulesClearSelection.
  ///
  /// In zh, this message translates to:
  /// **'取消选择'**
  String get rulesClearSelection;

  /// No description provided for @applyAppendRulesToast.
  ///
  /// In zh, this message translates to:
  /// **'附加规则已生效。'**
  String get applyAppendRulesToast;

  /// No description provided for @confirmDeleteRule.
  ///
  /// In zh, this message translates to:
  /// **'确认删除这条规则吗？'**
  String get confirmDeleteRule;

  /// No description provided for @ruleLabelDomain.
  ///
  /// In zh, this message translates to:
  /// **'完整域名'**
  String get ruleLabelDomain;

  /// No description provided for @ruleDescDomain.
  ///
  /// In zh, this message translates to:
  /// **'只有这一个域名'**
  String get ruleDescDomain;

  /// No description provided for @ruleLabelDomainSuffix.
  ///
  /// In zh, this message translates to:
  /// **'域名后缀'**
  String get ruleLabelDomainSuffix;

  /// No description provided for @ruleDescDomainSuffix.
  ///
  /// In zh, this message translates to:
  /// **'含全部子域名'**
  String get ruleDescDomainSuffix;

  /// No description provided for @ruleLabelDomainKeyword.
  ///
  /// In zh, this message translates to:
  /// **'域名关键字'**
  String get ruleLabelDomainKeyword;

  /// No description provided for @ruleDescDomainKeyword.
  ///
  /// In zh, this message translates to:
  /// **'域名里有这几个字'**
  String get ruleDescDomainKeyword;

  /// No description provided for @ruleLabelDomainRegex.
  ///
  /// In zh, this message translates to:
  /// **'域名正则表达式'**
  String get ruleLabelDomainRegex;

  /// No description provided for @ruleDescDomainRegex.
  ///
  /// In zh, this message translates to:
  /// **'按正则匹配域名'**
  String get ruleDescDomainRegex;

  /// No description provided for @ruleLabelPackageName.
  ///
  /// In zh, this message translates to:
  /// **'包名'**
  String get ruleLabelPackageName;

  /// No description provided for @ruleDescPackageName.
  ///
  /// In zh, this message translates to:
  /// **'一个 Android 应用'**
  String get ruleDescPackageName;

  /// No description provided for @ruleDescProcessName.
  ///
  /// In zh, this message translates to:
  /// **'文件名，不分大小写'**
  String get ruleDescProcessName;

  /// No description provided for @ruleLabelProcessPath.
  ///
  /// In zh, this message translates to:
  /// **'进程路径'**
  String get ruleLabelProcessPath;

  /// No description provided for @ruleDescProcessPath.
  ///
  /// In zh, this message translates to:
  /// **'完整路径，不分大小写'**
  String get ruleDescProcessPath;

  /// No description provided for @chooseProgram.
  ///
  /// In zh, this message translates to:
  /// **'选择程序'**
  String get chooseProgram;

  /// No description provided for @processRuleProxyNote.
  ///
  /// In zh, this message translates to:
  /// **'只对使用系统代理的程序有效。'**
  String get processRuleProxyNote;

  /// No description provided for @ruleLabelIpCidr.
  ///
  /// In zh, this message translates to:
  /// **'IP 地址 / CIDR 网段'**
  String get ruleLabelIpCidr;

  /// No description provided for @ruleDescIpCidr.
  ///
  /// In zh, this message translates to:
  /// **'目标地址'**
  String get ruleDescIpCidr;

  /// No description provided for @ruleLabelSourceIpCidr.
  ///
  /// In zh, this message translates to:
  /// **'源 IP 地址 / CIDR 网段'**
  String get ruleLabelSourceIpCidr;

  /// No description provided for @ruleDescSourceIpCidr.
  ///
  /// In zh, this message translates to:
  /// **'发起连接的设备'**
  String get ruleDescSourceIpCidr;

  /// No description provided for @ruleLabelPort.
  ///
  /// In zh, this message translates to:
  /// **'端口'**
  String get ruleLabelPort;

  /// No description provided for @ruleDescPort.
  ///
  /// In zh, this message translates to:
  /// **'目标端口'**
  String get ruleDescPort;

  /// No description provided for @ruleLabelPortRange.
  ///
  /// In zh, this message translates to:
  /// **'端口范围'**
  String get ruleLabelPortRange;

  /// No description provided for @ruleDescPortRange.
  ///
  /// In zh, this message translates to:
  /// **'例如 1000:2000'**
  String get ruleDescPortRange;

  /// No description provided for @ruleLabelSourcePort.
  ///
  /// In zh, this message translates to:
  /// **'源端口'**
  String get ruleLabelSourcePort;

  /// No description provided for @ruleDescSourcePort.
  ///
  /// In zh, this message translates to:
  /// **'发起连接的端口'**
  String get ruleDescSourcePort;

  /// No description provided for @ruleLabelSourcePortRange.
  ///
  /// In zh, this message translates to:
  /// **'源端口范围'**
  String get ruleLabelSourcePortRange;

  /// No description provided for @ruleDescSourcePortRange.
  ///
  /// In zh, this message translates to:
  /// **'例如 1000:2000'**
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

  /// 连着、出站模式是直连时，代替「已连接」写在主页、侧栏、托盘提示里：流量不走代理
  ///
  /// In zh, this message translates to:
  /// **'直连中'**
  String get connectedDirect;

  /// No description provided for @disconnecting.
  ///
  /// In zh, this message translates to:
  /// **'断开连接'**
  String get disconnecting;

  /// No description provided for @pleaseWait.
  ///
  /// In zh, this message translates to:
  /// **'请稍候…'**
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
  /// **'没有检测到系统服务'**
  String get serviceNotInstalledTitle;

  /// No description provided for @serviceNotInstalledMessage.
  ///
  /// In zh, this message translates to:
  /// **'Clash Sing 连接时要用到它。安装时会请求管理员权限。'**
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

  /// No description provided for @minimizeToMenuBarTitle.
  ///
  /// In zh, this message translates to:
  /// **'关闭时最小化到菜单栏'**
  String get minimizeToMenuBarTitle;

  /// No description provided for @allowInsecureTitle.
  ///
  /// In zh, this message translates to:
  /// **'允许不安全连接（全局默认）'**
  String get allowInsecureTitle;

  /// No description provided for @allowInsecureSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'下载订阅时跳过 HTTPS 证书校验。仅当订阅站点证书异常时临时开启，存在被窃听风险'**
  String get allowInsecureSubtitle;

  /// No description provided for @errCertVerifyFailed.
  ///
  /// In zh, this message translates to:
  /// **'{host} 的证书校验失败：站点证书链可能不完整或不受信任。若确认可信，可在 设置 中开启「允许不安全连接」'**
  String errCertVerifyFailed(String host);

  /// No description provided for @launchAtLoginTitle.
  ///
  /// In zh, this message translates to:
  /// **'开机自启'**
  String get launchAtLoginTitle;

  /// No description provided for @launchAtLoginSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'登录系统时自动启动'**
  String get launchAtLoginSubtitle;

  /// No description provided for @launchAtLoginNotAllowed.
  ///
  /// In zh, this message translates to:
  /// **'开机自启没有打开\n请到「系统设置 › 通用 › 登录项」里允许'**
  String get launchAtLoginNotAllowed;

  /// No description provided for @keepProxyOnExitTitle.
  ///
  /// In zh, this message translates to:
  /// **'退出时保持代理开启'**
  String get keepProxyOnExitTitle;

  /// No description provided for @keepProxyOnExitSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'打开后，退出应用代理仍在后台运行'**
  String get keepProxyOnExitSubtitle;

  /// No description provided for @trayNextNode.
  ///
  /// In zh, this message translates to:
  /// **'下一个节点'**
  String get trayNextNode;

  /// No description provided for @trayChooseNode.
  ///
  /// In zh, this message translates to:
  /// **'选节点'**
  String get trayChooseNode;

  /// No description provided for @switchedToNode.
  ///
  /// In zh, this message translates to:
  /// **'已换到 {name}'**
  String switchedToNode(String name);

  /// No description provided for @notificationChannelName.
  ///
  /// In zh, this message translates to:
  /// **'连接状态'**
  String get notificationChannelName;

  /// 安卓的通知：连着时后台重新连接（例如订阅更新了内容）没有成功，界面又不在前台。不写「连接已断开」，会以为是断网
  ///
  /// In zh, this message translates to:
  /// **'VPN 已断开'**
  String get lostNoticeTitle;

  /// No description provided for @lostNoticeText.
  ///
  /// In zh, this message translates to:
  /// **'重新连接时出错，现在没有走代理。点这里打开 App。'**
  String get lostNoticeText;

  /// Windows 的系统通知：连着时内核或服务意外停下，窗口又不在前台。Windows 有系统代理和 Tun 两种模式，所以不写 VPN
  ///
  /// In zh, this message translates to:
  /// **'代理已断开'**
  String get stoppedNoticeTitle;

  /// No description provided for @stoppedNoticeText.
  ///
  /// In zh, this message translates to:
  /// **'连接意外停止，现在没有走代理。点这里打开 App。'**
  String get stoppedNoticeText;

  /// 系统通知设置里这一类通知的名字
  ///
  /// In zh, this message translates to:
  /// **'意外断开提醒'**
  String get lostNoticeChannel;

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

  /// 菜单栏：关于这个应用
  ///
  /// In zh, this message translates to:
  /// **'关于 Clash Sing'**
  String get menuAbout;

  /// 菜单栏：打开设置
  ///
  /// In zh, this message translates to:
  /// **'设置…'**
  String get menuSettings;

  /// 菜单栏：系统的「服务」子菜单
  ///
  /// In zh, this message translates to:
  /// **'服务'**
  String get menuServices;

  /// 菜单栏：隐藏这个应用
  ///
  /// In zh, this message translates to:
  /// **'隐藏 Clash Sing'**
  String get menuHide;

  /// 菜单栏：隐藏别的应用
  ///
  /// In zh, this message translates to:
  /// **'隐藏其他'**
  String get menuHideOthers;

  /// 菜单栏：显示所有应用
  ///
  /// In zh, this message translates to:
  /// **'全部显示'**
  String get menuShowAll;

  /// 菜单栏：退出这个应用
  ///
  /// In zh, this message translates to:
  /// **'退出 Clash Sing'**
  String get menuQuit;

  /// 菜单栏：「文件」菜单
  ///
  /// In zh, this message translates to:
  /// **'文件'**
  String get menuFile;

  /// 菜单栏「文件」里：添加订阅
  ///
  /// In zh, this message translates to:
  /// **'添加订阅…'**
  String get menuAddSubscription;

  /// 菜单栏「文件」里：关闭窗口
  ///
  /// In zh, this message translates to:
  /// **'关闭'**
  String get menuClose;

  /// 菜单栏：「编辑」菜单
  ///
  /// In zh, this message translates to:
  /// **'编辑'**
  String get menuEdit;

  /// 菜单栏「编辑」里：撤销
  ///
  /// In zh, this message translates to:
  /// **'撤销'**
  String get menuUndo;

  /// 菜单栏「编辑」里：重做
  ///
  /// In zh, this message translates to:
  /// **'重做'**
  String get menuRedo;

  /// 菜单栏「编辑」里：剪切
  ///
  /// In zh, this message translates to:
  /// **'剪切'**
  String get menuCut;

  /// 菜单栏「编辑」里：拷贝（macOS 的叫法）
  ///
  /// In zh, this message translates to:
  /// **'拷贝'**
  String get menuCopy;

  /// 菜单栏「编辑」里：粘贴
  ///
  /// In zh, this message translates to:
  /// **'粘贴'**
  String get menuPaste;

  /// 菜单栏「编辑」里：粘贴并匹配样式
  ///
  /// In zh, this message translates to:
  /// **'粘贴并匹配样式'**
  String get menuPasteAndMatchStyle;

  /// 菜单栏「编辑」里：删除
  ///
  /// In zh, this message translates to:
  /// **'删除'**
  String get menuDelete;

  /// 菜单栏「编辑」里：全选
  ///
  /// In zh, this message translates to:
  /// **'全选'**
  String get menuSelectAll;

  /// 菜单栏「编辑」里：打开节点页或日志页的搜索
  ///
  /// In zh, this message translates to:
  /// **'搜索节点或日志'**
  String get menuSearch;

  /// 菜单栏：「显示」菜单
  ///
  /// In zh, this message translates to:
  /// **'显示'**
  String get menuView;

  /// 菜单栏「显示」里：给列着的节点测延迟
  ///
  /// In zh, this message translates to:
  /// **'测试延迟'**
  String get menuTestLatency;

  /// 菜单栏：「窗口」菜单
  ///
  /// In zh, this message translates to:
  /// **'窗口'**
  String get menuWindow;

  /// 菜单栏「窗口」里：最小化
  ///
  /// In zh, this message translates to:
  /// **'最小化'**
  String get menuMinimize;

  /// 菜单栏「窗口」里：缩放窗口
  ///
  /// In zh, this message translates to:
  /// **'缩放'**
  String get menuZoom;

  /// 菜单栏「窗口」里：把这个应用的窗口都移到最前
  ///
  /// In zh, this message translates to:
  /// **'前置全部窗口'**
  String get menuBringAllToFront;

  /// 菜单栏：「帮助」菜单
  ///
  /// In zh, this message translates to:
  /// **'帮助'**
  String get menuHelp;

  /// 菜单栏「帮助」里：打开官网的使用帮助
  ///
  /// In zh, this message translates to:
  /// **'Clash Sing 帮助'**
  String get menuHelpDocs;

  /// No description provided for @optionalInput.
  ///
  /// In zh, this message translates to:
  /// **'选填'**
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

  /// macOS 设置页：本地 mixed 代理监听端口名称
  ///
  /// In zh, this message translates to:
  /// **'本地代理端口'**
  String get localProxyPort;

  /// No description provided for @systemProxyPortActual.
  ///
  /// In zh, this message translates to:
  /// **'现在实际用的是 {actual}'**
  String systemProxyPortActual(String actual);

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

  /// 「发现新版本」对话框：在 App 内下载并安装
  ///
  /// In zh, this message translates to:
  /// **'更新'**
  String get updateNow;

  /// App 内更新对话框的标题：下载中
  ///
  /// In zh, this message translates to:
  /// **'正在下载 {version}'**
  String updateDownloading(String version);

  /// App 内更新对话框的标题：下载好了，等安装
  ///
  /// In zh, this message translates to:
  /// **'已下载 {version}'**
  String updateReady(String version);

  /// App 内更新对话框：下载中和安装前都写
  ///
  /// In zh, this message translates to:
  /// **'安装时连接会断开。装好后打开 App，重新连接。'**
  String get updateInstallNote;

  /// 同上，Windows 上写
  ///
  /// In zh, this message translates to:
  /// **'安装时 App 会关闭，连接会断开。\n装好后 App 自动打开，再重新连接。'**
  String get updateInstallNoteWindows;

  /// 同上，Windows 上打开了「退出时保持代理开启」时写：连接不断
  ///
  /// In zh, this message translates to:
  /// **'安装时 App 会关闭，装好后自动打开。'**
  String get updateInstallNoteKeepProxy;

  /// App 内更新对话框的标题：Windows 上启动了安装程序，等管理员确认
  ///
  /// In zh, this message translates to:
  /// **'正在安装 {version}'**
  String updateInstalling(String version);

  /// App 内更新对话框的按钮：打开系统的安装界面
  ///
  /// In zh, this message translates to:
  /// **'安装'**
  String get updateInstall;

  /// App 内更新对话框的标题：系统还不允许这个 App 安装应用
  ///
  /// In zh, this message translates to:
  /// **'允许安装应用'**
  String get updateAllowInstallTitle;

  /// App 内更新对话框：说明为什么要开「安装未知应用」
  ///
  /// In zh, this message translates to:
  /// **'新版本已下载。安装前，系统要你允许 Clash Sing 安装应用：在下一页打开开关，再返回这里。这个权限只用来更新 Clash Sing。\n\n打开开关时，有的系统会关掉 App、断开连接：重新打开 App，再更新一次就行，不用重新下载。'**
  String get updateAllowInstallMessage;

  /// App 内更新对话框的标题：下载或安装没有成功
  ///
  /// In zh, this message translates to:
  /// **'没有完成更新'**
  String get updateFailedTitle;

  /// App 内更新对话框：下载或安装没有成功时怎么办
  ///
  /// In zh, this message translates to:
  /// **'可以到下载页下载安装包，再手动安装。'**
  String get updateFailedMessage;

  /// 同上，Windows 上写：一直有「重试」
  ///
  /// In zh, this message translates to:
  /// **'可以重试，或到下载页下载安装包，再手动安装。'**
  String get updateFailedMessageWindows;

  /// App 内更新没有完成的原因，写在 updateFailedMessageWindows 前面：下载时断网或收不到数据
  ///
  /// In zh, this message translates to:
  /// **'下载中断了。'**
  String get updateFailedInterrupted;

  /// App 内更新没有完成的原因，写在 updateFailedMessageWindows 前面：下载的安装包和签过名的清单不一样
  ///
  /// In zh, this message translates to:
  /// **'安装包校验不符。'**
  String get updateFailedMismatch;

  /// App 内更新没有完成的原因，写在 updateFailedMessageWindows 前面：系统不让写或不让运行安装包
  ///
  /// In zh, this message translates to:
  /// **'没有权限打开安装包。'**
  String get updateFailedNoPermission;

  /// No description provided for @webImport.
  ///
  /// In zh, this message translates to:
  /// **'用手机添加订阅'**
  String get webImport;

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

  /// No description provided for @webImportImporting.
  ///
  /// In zh, this message translates to:
  /// **'正在导入订阅…'**
  String get webImportImporting;

  /// No description provided for @webImportNoLanAddress.
  ///
  /// In zh, this message translates to:
  /// **'没有取到电视的局域网地址，请确认电视已连上 Wi-Fi 或网线'**
  String get webImportNoLanAddress;

  /// No description provided for @webImportDeniedLocalNetworkTip.
  ///
  /// In zh, this message translates to:
  /// **'没有本地网络权限：手机可能打不开电视上的导入页。'**
  String get webImportDeniedLocalNetworkTip;

  /// No description provided for @webImportPermanentlyDeniedLocalNetworkTip.
  ///
  /// In zh, this message translates to:
  /// **'本地网络权限已关闭：手机可能打不开电视上的导入页。在「权限」>「附近的设备」中允许。'**
  String get webImportPermanentlyDeniedLocalNetworkTip;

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
  /// **'出站模式'**
  String get clashMode;

  /// No description provided for @port.
  ///
  /// In zh, this message translates to:
  /// **'端口'**
  String get port;

  /// No description provided for @helperUpdateDialogTitle.
  ///
  /// In zh, this message translates to:
  /// **'系统服务有新版本'**
  String get helperUpdateDialogTitle;

  /// No description provided for @helperUpdateDialogMessage.
  ///
  /// In zh, this message translates to:
  /// **'Clash Sing 的系统服务要更新并重启，新版本才会生效。更新时会请求管理员权限。'**
  String get helperUpdateDialogMessage;

  /// No description provided for @helperUpdateRestartNow.
  ///
  /// In zh, this message translates to:
  /// **'立即更新'**
  String get helperUpdateRestartNow;

  /// No description provided for @helperUpdateSkip.
  ///
  /// In zh, this message translates to:
  /// **'本次跳过'**
  String get helperUpdateSkip;

  /// 点了「立即更新」但没有更新成（在 Windows 的提示里点了「否」、或者更新出错）：接着照常连接，提示条说一声
  ///
  /// In zh, this message translates to:
  /// **'系统服务没有更新，这次先用原来的版本连接'**
  String get helperUpdateNotDone;

  /// No description provided for @helperUpdateRestarting.
  ///
  /// In zh, this message translates to:
  /// **'正在更新系统服务'**
  String get helperUpdateRestarting;

  /// No description provided for @serviceRestoreDialogTitle.
  ///
  /// In zh, this message translates to:
  /// **'系统服务未运行'**
  String get serviceRestoreDialogTitle;

  /// No description provided for @serviceRestoreDialogMessage.
  ///
  /// In zh, this message translates to:
  /// **'Clash Sing 的系统服务已经停止，要先启动它才能连接。启动时会请求管理员权限。'**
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
  /// **'正在启动系统服务'**
  String get serviceRestoreStarting;

  /// No description provided for @serviceInstallNow.
  ///
  /// In zh, this message translates to:
  /// **'安装服务'**
  String get serviceInstallNow;

  /// No description provided for @serviceInstallLater.
  ///
  /// In zh, this message translates to:
  /// **'以后再说'**
  String get serviceInstallLater;

  /// No description provided for @adminPromptWaiting.
  ///
  /// In zh, this message translates to:
  /// **'请在系统弹出的窗口里点「是」，然后稍等。'**
  String get adminPromptWaiting;

  /// No description provided for @serviceInstallingTitle.
  ///
  /// In zh, this message translates to:
  /// **'正在安装系统服务'**
  String get serviceInstallingTitle;

  /// No description provided for @serviceInstallFailedTitle.
  ///
  /// In zh, this message translates to:
  /// **'系统服务没有装上'**
  String get serviceInstallFailedTitle;

  /// No description provided for @serviceInstallFailed.
  ///
  /// In zh, this message translates to:
  /// **'没有系统服务就连不上。可能是在管理员权限确认上点了「否」。'**
  String get serviceInstallFailed;

  /// No description provided for @close.
  ///
  /// In zh, this message translates to:
  /// **'关闭'**
  String get close;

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

  /// 编辑订阅：输入框空着时的占位字，括号里是现在全局的值
  ///
  /// In zh, this message translates to:
  /// **'跟随全局（{value}）'**
  String followGlobalWith(String value);

  /// No description provided for @skipCertificateCheck.
  ///
  /// In zh, this message translates to:
  /// **'允许不安全连接'**
  String get skipCertificateCheck;

  /// No description provided for @subscriptionPersonalizationTitle.
  ///
  /// In zh, this message translates to:
  /// **'覆盖订阅的默认值'**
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

  /// No description provided for @notConnected.
  ///
  /// In zh, this message translates to:
  /// **'未连接'**
  String get notConnected;

  /// No description provided for @ipFetchFailed.
  ///
  /// In zh, this message translates to:
  /// **'IP 地址获取失败'**
  String get ipFetchFailed;

  /// No description provided for @refreshIp.
  ///
  /// In zh, this message translates to:
  /// **'重新获取 IP'**
  String get refreshIp;

  /// No description provided for @exitIpHidden.
  ///
  /// In zh, this message translates to:
  /// **'已隐藏'**
  String get exitIpHidden;

  /// No description provided for @hideExitIp.
  ///
  /// In zh, this message translates to:
  /// **'隐藏出口 IP'**
  String get hideExitIp;

  /// No description provided for @showExitIp.
  ///
  /// In zh, this message translates to:
  /// **'显示出口 IP'**
  String get showExitIp;

  /// No description provided for @testLatency.
  ///
  /// In zh, this message translates to:
  /// **'测试延迟'**
  String get testLatency;

  /// No description provided for @connectFailed.
  ///
  /// In zh, this message translates to:
  /// **'连接失败'**
  String get connectFailed;

  /// No description provided for @navHome.
  ///
  /// In zh, this message translates to:
  /// **'主页'**
  String get navHome;

  /// No description provided for @navProxies.
  ///
  /// In zh, this message translates to:
  /// **'节点'**
  String get navProxies;

  /// No description provided for @navProfiles.
  ///
  /// In zh, this message translates to:
  /// **'订阅'**
  String get navProfiles;

  /// No description provided for @navSettings.
  ///
  /// In zh, this message translates to:
  /// **'设置'**
  String get navSettings;

  /// 桌面侧栏和快捷键表里附加规则页的名称：和别的导航项一样两个字。手机设置页里那一行仍叫 appendRules
  ///
  /// In zh, this message translates to:
  /// **'规则'**
  String get navRules;

  /// No description provided for @ipUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'未取到'**
  String get ipUnavailable;

  /// No description provided for @retryHint.
  ///
  /// In zh, this message translates to:
  /// **'再点一次重试'**
  String get retryHint;

  /// No description provided for @retryHintAllowVpn.
  ///
  /// In zh, this message translates to:
  /// **'再点一次，在系统提示里点「确定」'**
  String get retryHintAllowVpn;

  /// 电源键上方：失败原因后面接「怎么办」的一句
  ///
  /// In zh, this message translates to:
  /// **'{reason}，{retry}'**
  String connectFailThen(String reason, String retry);

  /// 电源键上方：上一次连接失败的原因（短），后面接「怎么办」的一句
  ///
  /// In zh, this message translates to:
  /// **'没有 VPN 权限'**
  String get connectFailNoPermission;

  /// 电源键上方：上一次连接失败的原因（短），后面接「怎么办」的一句
  ///
  /// In zh, this message translates to:
  /// **'规则集下载失败'**
  String get connectFailRuleSet;

  /// 连接失败的原因和怎么办：内核读不到当前订阅的生效配置（侧栏、托盘提示、提示条、电源键上方）。原因可能是文件不在，也可能是读不了，所以写「读不到」
  ///
  /// In zh, this message translates to:
  /// **'读不到当前订阅的配置文件，请更新这个订阅或换一个订阅'**
  String get connectFailNoConfig;

  /// Windows：连不上系统服务（没有安装、停着没有启动、刚启动还没准备好）时的原因和怎么办（侧栏、主页、托盘提示、提示条、窄窗口的电源键上方）
  ///
  /// In zh, this message translates to:
  /// **'连不上系统服务。请重试，有提示时按提示安装或启动。'**
  String get connectFailNoService;

  /// Windows：启动 App 时内核或系统服务的程序文件写不进磁盘（磁盘满、文件被占用、目录不可写）时的原因和怎么办（主页、侧栏、托盘提示、提示条、窄窗口的电源键上方）。点「重试」会再写一次。不要写成让人关掉安全软件
  ///
  /// In zh, this message translates to:
  /// **'内核文件写不进去，现在不能连接。请检查磁盘空间和安全软件，然后重试。'**
  String get connectFailKernelFiles;

  /// 桌面端：Windows 的系统服务启动内核时出错、又认不出是哪一类时写的一句。主页和侧栏在下面接内核的原文，提示条和托盘提示只写这一句（订阅配置有误时也写它）
  ///
  /// In zh, this message translates to:
  /// **'启动内核时出错，全部原因在日志里。'**
  String get connectFailKernel;

  /// 桌面端：规则集下载失败时写的一句（下一步），下面接内核的原文
  ///
  /// In zh, this message translates to:
  /// **'首次连接要下载分流规则，没有下载下来：检查网络后重试。'**
  String get connectFailRuleSetHint;

  /// 连接失败的原因认出是本机端口被占用时写的一句。桌面端的主页和侧栏在下面接内核的原文，提示条和托盘提示只写这一句
  ///
  /// In zh, this message translates to:
  /// **'本机的端口被别的程序占用了：关掉占用它的程序再连接。'**
  String get connectFailPortInUseCloseApp;

  /// 同上一句，原因里认得出是哪个端口时用
  ///
  /// In zh, this message translates to:
  /// **'本机的端口 {port} 被别的程序占用了：关掉占用它的程序再连接。'**
  String connectFailPortInUseAt(String port);

  /// 桌面端：连接失败的原因认出是这一类时写的一句，下面接内核的原文
  ///
  /// In zh, this message translates to:
  /// **'订阅有内核读不了的配置。先更新订阅，不行再把下面这行发给服务商。'**
  String get connectFailBadConfig;

  /// 手机、平板、电视的提示条：订阅的配置内核读不了
  ///
  /// In zh, this message translates to:
  /// **'连接失败：订阅的配置有问题，先更新订阅，还不行就联系服务商'**
  String get connectFailBadConfigTouch;

  /// No description provided for @daysUnit.
  ///
  /// In zh, this message translates to:
  /// **'天'**
  String daysUnit(int days);

  /// No description provided for @neverExpires.
  ///
  /// In zh, this message translates to:
  /// **'长期'**
  String get neverExpires;

  /// No description provided for @noExpiryDate.
  ///
  /// In zh, this message translates to:
  /// **'没有到期日'**
  String get noExpiryDate;

  /// No description provided for @unlimitedData.
  ///
  /// In zh, this message translates to:
  /// **'不限'**
  String get unlimitedData;

  /// No description provided for @noDataCap.
  ///
  /// In zh, this message translates to:
  /// **'流量不限量'**
  String get noDataCap;

  /// No description provided for @expiredWord.
  ///
  /// In zh, this message translates to:
  /// **'已到期'**
  String get expiredWord;

  /// No description provided for @todayWord.
  ///
  /// In zh, this message translates to:
  /// **'今天'**
  String get todayWord;

  /// No description provided for @expiresToday.
  ///
  /// In zh, this message translates to:
  /// **'今天到期'**
  String get expiresToday;

  /// No description provided for @noUsageInfo.
  ///
  /// In zh, this message translates to:
  /// **'这个订阅没有提供流量和到期信息'**
  String get noUsageInfo;

  /// No description provided for @willUse.
  ///
  /// In zh, this message translates to:
  /// **'连接后使用'**
  String get willUse;

  /// No description provided for @directNoProxy.
  ///
  /// In zh, this message translates to:
  /// **'直连，不经过节点'**
  String get directNoProxy;

  /// No description provided for @directNodesHint.
  ///
  /// In zh, this message translates to:
  /// **'切换到规则或全局后，在这里选节点'**
  String get directNodesHint;

  /// No description provided for @noSubscriptionsYet.
  ///
  /// In zh, this message translates to:
  /// **'还没有订阅'**
  String get noSubscriptionsYet;

  /// No description provided for @firstRunHint.
  ///
  /// In zh, this message translates to:
  /// **'添加一个订阅以后就能连接。订阅链接由你的服务商提供。'**
  String get firstRunHint;

  /// No description provided for @shortcutHint.
  ///
  /// In zh, this message translates to:
  /// **'快捷键 {keys}'**
  String shortcutHint(String keys);

  /// No description provided for @subscriptionAddedNext.
  ///
  /// In zh, this message translates to:
  /// **'订阅已添加，现在可以连接了'**
  String get subscriptionAddedNext;

  /// No description provided for @nodesNeedSubscription.
  ///
  /// In zh, this message translates to:
  /// **'这里会列出订阅里的节点'**
  String get nodesNeedSubscription;

  /// No description provided for @nodesNeedSubscriptionTip.
  ///
  /// In zh, this message translates to:
  /// **'添加订阅以后，在这里挑节点、测延迟。'**
  String get nodesNeedSubscriptionTip;

  /// No description provided for @nodesNotConnectedNote.
  ///
  /// In zh, this message translates to:
  /// **'还没有连接。连接后才能换节点和测延迟。'**
  String get nodesNotConnectedNote;

  /// No description provided for @nodesSection.
  ///
  /// In zh, this message translates to:
  /// **'节点'**
  String get nodesSection;

  /// No description provided for @addOneToConnect.
  ///
  /// In zh, this message translates to:
  /// **'粘贴服务商给你的订阅链接，就能连接'**
  String get addOneToConnect;

  /// No description provided for @connectToSeeProxies.
  ///
  /// In zh, this message translates to:
  /// **'连接后才能看到节点'**
  String get connectToSeeProxies;

  /// No description provided for @tapPowerHint.
  ///
  /// In zh, this message translates to:
  /// **'按右下角的电源键连接'**
  String get tapPowerHint;

  /// No description provided for @latencyTimeout.
  ///
  /// In zh, this message translates to:
  /// **'超时'**
  String get latencyTimeout;

  /// No description provided for @nodeTimedOutTap.
  ///
  /// In zh, this message translates to:
  /// **'当前节点测速超时，点这里换节点'**
  String get nodeTimedOutTap;

  /// No description provided for @nodeTimedOutPickBelow.
  ///
  /// In zh, this message translates to:
  /// **'测速超时，在下面换节点'**
  String get nodeTimedOutPickBelow;

  /// No description provided for @activeTag.
  ///
  /// In zh, this message translates to:
  /// **'当前'**
  String get activeTag;

  /// No description provided for @moreActions.
  ///
  /// In zh, this message translates to:
  /// **'更多操作'**
  String get moreActions;

  /// No description provided for @remainingOf.
  ///
  /// In zh, this message translates to:
  /// **'剩余流量，共 {total}'**
  String remainingOf(String total);

  /// No description provided for @allDataUsed.
  ///
  /// In zh, this message translates to:
  /// **'流量已用完，共 {total}'**
  String allDataUsed(String total);

  /// No description provided for @expiresOn.
  ///
  /// In zh, this message translates to:
  /// **'{date} 到期'**
  String expiresOn(String date);

  /// No description provided for @proxyGroupNamed.
  ///
  /// In zh, this message translates to:
  /// **'{name} · {count} 项'**
  String proxyGroupNamed(String name, int count);

  /// No description provided for @proxyGroupCount.
  ///
  /// In zh, this message translates to:
  /// **'代理组 · 共 {count} 项'**
  String proxyGroupCount(int count);

  /// No description provided for @updateAll.
  ///
  /// In zh, this message translates to:
  /// **'更新全部'**
  String get updateAll;

  /// No description provided for @columnName.
  ///
  /// In zh, this message translates to:
  /// **'名称'**
  String get columnName;

  /// No description provided for @columnTrafficLeft.
  ///
  /// In zh, this message translates to:
  /// **'剩余流量'**
  String get columnTrafficLeft;

  /// No description provided for @columnExpiry.
  ///
  /// In zh, this message translates to:
  /// **'到期'**
  String get columnExpiry;

  /// No description provided for @columnUpdated.
  ///
  /// In zh, this message translates to:
  /// **'上次更新'**
  String get columnUpdated;

  /// No description provided for @nodeTotal.
  ///
  /// In zh, this message translates to:
  /// **'{count} 个节点'**
  String nodeTotal(String count);

  /// No description provided for @nodeTotalAndUpdated.
  ///
  /// In zh, this message translates to:
  /// **'{count} 个节点 · {time} 更新'**
  String nodeTotalAndUpdated(String count, String time);

  /// No description provided for @todayAt.
  ///
  /// In zh, this message translates to:
  /// **'今天 {time}'**
  String todayAt(String time);

  /// No description provided for @proxiesAndUpdated.
  ///
  /// In zh, this message translates to:
  /// **'{count} 个节点 · 上次更新 {time}'**
  String proxiesAndUpdated(String count, String time);

  /// No description provided for @save.
  ///
  /// In zh, this message translates to:
  /// **'保存'**
  String get save;

  /// No description provided for @syncFailed.
  ///
  /// In zh, this message translates to:
  /// **'更新失败'**
  String get syncFailed;

  /// No description provided for @selectedNodeGone.
  ///
  /// In zh, this message translates to:
  /// **'节点「{node}」不在更新后的订阅里，已换成别的节点'**
  String selectedNodeGone(String node);

  /// No description provided for @configFileMissing.
  ///
  /// In zh, this message translates to:
  /// **'配置文件读不到，更新后可用'**
  String get configFileMissing;

  /// No description provided for @homeSubSyncFailed.
  ///
  /// In zh, this message translates to:
  /// **'订阅上次更新失败'**
  String get homeSubSyncFailed;

  /// No description provided for @homeSubSyncFailedBecause.
  ///
  /// In zh, this message translates to:
  /// **'订阅上次更新失败：{reason}'**
  String homeSubSyncFailedBecause(String reason);

  /// No description provided for @syncFailedBecause.
  ///
  /// In zh, this message translates to:
  /// **'更新失败：{reason}'**
  String syncFailedBecause(String reason);

  /// No description provided for @syncFailureUnreachable.
  ///
  /// In zh, this message translates to:
  /// **'连不上服务器'**
  String get syncFailureUnreachable;

  /// No description provided for @syncFailureTimeout.
  ///
  /// In zh, this message translates to:
  /// **'超时'**
  String get syncFailureTimeout;

  /// No description provided for @syncFailureLinkInvalid.
  ///
  /// In zh, this message translates to:
  /// **'链接失效'**
  String get syncFailureLinkInvalid;

  /// No description provided for @syncFailureServerError.
  ///
  /// In zh, this message translates to:
  /// **'服务器出错'**
  String get syncFailureServerError;

  /// 订阅更新失败的原因：请求太频繁（服务器返回 429）
  ///
  /// In zh, this message translates to:
  /// **'请求太频繁'**
  String get syncFailureTooManyRequests;

  /// No description provided for @syncFailureCertificate.
  ///
  /// In zh, this message translates to:
  /// **'证书问题'**
  String get syncFailureCertificate;

  /// No description provided for @syncFailureNotSubscription.
  ///
  /// In zh, this message translates to:
  /// **'内容不是订阅'**
  String get syncFailureNotSubscription;

  /// No description provided for @syncFailureOther.
  ///
  /// In zh, this message translates to:
  /// **'原因不明'**
  String get syncFailureOther;

  /// No description provided for @retry.
  ///
  /// In zh, this message translates to:
  /// **'重试'**
  String get retry;

  /// No description provided for @syncActionEdit.
  ///
  /// In zh, this message translates to:
  /// **'编辑'**
  String get syncActionEdit;

  /// No description provided for @saveFailed.
  ///
  /// In zh, this message translates to:
  /// **'保存失败'**
  String get saveFailed;

  /// No description provided for @saveFailedBecause.
  ///
  /// In zh, this message translates to:
  /// **'保存失败：{reason}'**
  String saveFailedBecause(String reason);

  /// No description provided for @saveFailedBecauseAskProvider.
  ///
  /// In zh, this message translates to:
  /// **'保存失败：{reason}，请联系服务商'**
  String saveFailedBecauseAskProvider(String reason);

  /// 保存订阅时证书没有通过校验；device：手机、平板写 phone，电脑写 other
  ///
  /// In zh, this message translates to:
  /// **'证书问题：先核对{device, select, phone{手机} other{设备}}的日期和时间。服务商说可以不验证书，才开启下面的「允许不安全连接」'**
  String saveFailedCertificate(String device);

  /// No description provided for @saveFailedTimeout.
  ///
  /// In zh, this message translates to:
  /// **'服务器没有回应，检查网络后再试'**
  String get saveFailedTimeout;

  /// No description provided for @saveFailedUnreachable.
  ///
  /// In zh, this message translates to:
  /// **'连不上服务器，检查网络后再试'**
  String get saveFailedUnreachable;

  /// No description provided for @saveFailedNoNodes.
  ///
  /// In zh, this message translates to:
  /// **'返回的内容里读不出节点，核对链接和套餐期限'**
  String get saveFailedNoNodes;

  /// No description provided for @saveFailedNotFound.
  ///
  /// In zh, this message translates to:
  /// **'链接找不到（404），到服务商那里重新复制'**
  String get saveFailedNotFound;

  /// No description provided for @saveFailedGone.
  ///
  /// In zh, this message translates to:
  /// **'链接已失效（410），到服务商那里重新复制'**
  String get saveFailedGone;

  /// No description provided for @saveFailedAccessDenied.
  ///
  /// In zh, this message translates to:
  /// **'链接被拒绝访问（{code}），到服务商那里重新复制'**
  String saveFailedAccessDenied(int code);

  /// No description provided for @saveFailedTooManyRequests.
  ///
  /// In zh, this message translates to:
  /// **'请求太频繁（429），过几分钟再试'**
  String get saveFailedTooManyRequests;

  /// No description provided for @saveFailedHttpStatus.
  ///
  /// In zh, this message translates to:
  /// **'链接返回 {code}，到服务商那里重新复制'**
  String saveFailedHttpStatus(int code);

  /// No description provided for @saveFailedServerError.
  ///
  /// In zh, this message translates to:
  /// **'服务器出错（{code}），过几分钟再试'**
  String saveFailedServerError(int code);

  /// No description provided for @saveFailedNodeLink.
  ///
  /// In zh, this message translates to:
  /// **'这是单个节点链接，请填服务商给的订阅链接'**
  String get saveFailedNodeLink;

  /// No description provided for @syncFailureNodeLink.
  ///
  /// In zh, this message translates to:
  /// **'单个节点链接，不是订阅链接'**
  String get syncFailureNodeLink;

  /// No description provided for @syncFailureFileUnreadable.
  ///
  /// In zh, this message translates to:
  /// **'文件读不了'**
  String get syncFailureFileUnreadable;

  /// No description provided for @syncFailureNoUsableNodes.
  ///
  /// In zh, this message translates to:
  /// **'订阅里没有能用的节点'**
  String get syncFailureNoUsableNodes;

  /// No description provided for @syncFailureNodeRejected.
  ///
  /// In zh, this message translates to:
  /// **'节点 {name} 配置有错或不支持'**
  String syncFailureNodeRejected(String name);

  /// No description provided for @syncFailureNodesRejected.
  ///
  /// In zh, this message translates to:
  /// **'节点 {names} 配置有错或不支持'**
  String syncFailureNodesRejected(String names);

  /// No description provided for @syncFailureNodesRejectedUnnamed.
  ///
  /// In zh, this message translates to:
  /// **'部分节点配置有错'**
  String get syncFailureNodesRejectedUnnamed;

  /// No description provided for @syncFailureNodesRejectedMore.
  ///
  /// In zh, this message translates to:
  /// **'节点 {names} 等 {count} 个配置有错或不支持'**
  String syncFailureNodesRejectedMore(String names, int count);

  /// 导入时内核检查没有通过、又不是某个节点的错。前面接「更新失败：」或「保存失败：」
  ///
  /// In zh, this message translates to:
  /// **'订阅的配置有错'**
  String get syncFailureConfigRejected;

  /// 更新时用户选着的节点配置有错：跳过它，流量会改走直连，所以不保存。前面接「更新失败：」
  ///
  /// In zh, this message translates to:
  /// **'选中的节点配置有错，原来的内容还在。换一个节点后再更新'**
  String get syncFailureSelectedNodeRejected;

  /// No description provided for @syncFailureSelectedNodeRejectedIn.
  ///
  /// In zh, this message translates to:
  /// **'代理组「{group}」选中的节点配置有错，原来的内容还在。换一个节点后再更新'**
  String syncFailureSelectedNodeRejectedIn(String group);

  /// No description provided for @nodeNameSeparator.
  ///
  /// In zh, this message translates to:
  /// **'、'**
  String get nodeNameSeparator;

  /// No description provided for @skippedNodesRow.
  ///
  /// In zh, this message translates to:
  /// **'跳过 {count} 个配置有错或不支持的节点'**
  String skippedNodesRow(int count);

  /// No description provided for @skippedNodesView.
  ///
  /// In zh, this message translates to:
  /// **'查看'**
  String get skippedNodesView;

  /// No description provided for @skippedNodesTitle.
  ///
  /// In zh, this message translates to:
  /// **'跳过的节点'**
  String get skippedNodesTitle;

  /// No description provided for @skippedNodesNote.
  ///
  /// In zh, this message translates to:
  /// **'这些节点的配置有错，或者内核不支持，和节点能不能连上无关。其余节点照常可用。订阅里的配置改好以后，更新或重新导入就会恢复。原因是导入检查给出的原文。'**
  String get skippedNodesNote;

  /// No description provided for @a11ySyncAllDone.
  ///
  /// In zh, this message translates to:
  /// **'全部订阅已更新'**
  String get a11ySyncAllDone;

  /// No description provided for @a11ySyncAllFailed.
  ///
  /// In zh, this message translates to:
  /// **'{count} 个订阅更新失败'**
  String a11ySyncAllFailed(int count);

  /// No description provided for @paste.
  ///
  /// In zh, this message translates to:
  /// **'粘贴'**
  String get paste;

  /// No description provided for @clipboardEmpty.
  ///
  /// In zh, this message translates to:
  /// **'剪贴板里没有内容'**
  String get clipboardEmpty;

  /// 点「粘贴」时剪贴板里还是「复制问题」复制的那段话：没有填进链接框
  ///
  /// In zh, this message translates to:
  /// **'剪贴板里是刚复制的问题，请先复制订阅链接'**
  String get clipboardHasProblem;

  /// No description provided for @unsupportedSubscriptionFile.
  ///
  /// In zh, this message translates to:
  /// **'只能选 json、yaml、yml、txt 文件'**
  String get unsupportedSubscriptionFile;

  /// No description provided for @addedTapPower.
  ///
  /// In zh, this message translates to:
  /// **'已添加，按右下角的电源键连接'**
  String get addedTapPower;

  /// No description provided for @subscriptionAdded.
  ///
  /// In zh, this message translates to:
  /// **'已添加'**
  String get subscriptionAdded;

  /// No description provided for @scanHint.
  ///
  /// In zh, this message translates to:
  /// **'对准订阅的二维码'**
  String get scanHint;

  /// 扫码层：没有相机权限（下面一颗「去设置」）
  ///
  /// In zh, this message translates to:
  /// **'没有相机权限，扫不了二维码'**
  String get cameraNotAllowed;

  /// 扫码层：相机打不开（不是权限的原因）
  ///
  /// In zh, this message translates to:
  /// **'打不开相机，可以改用粘贴'**
  String get cameraFailed;

  /// No description provided for @autoGroupHint.
  ///
  /// In zh, this message translates to:
  /// **'这个分组自动选节点，不能手动选'**
  String get autoGroupHint;

  /// No description provided for @splitOffDesc.
  ///
  /// In zh, this message translates to:
  /// **'所有应用都经过代理'**
  String get splitOffDesc;

  /// No description provided for @searchApps.
  ///
  /// In zh, this message translates to:
  /// **'搜索应用'**
  String get searchApps;

  /// No description provided for @savedReconnect.
  ///
  /// In zh, this message translates to:
  /// **'已保存，重新连接后生效'**
  String get savedReconnect;

  /// No description provided for @noMatchingApps.
  ///
  /// In zh, this message translates to:
  /// **'没有找到应用'**
  String get noMatchingApps;

  /// 分应用代理：读应用列表没有成功，下面有「重试」
  ///
  /// In zh, this message translates to:
  /// **'读不到应用列表'**
  String get appsLoadFailed;

  /// 分应用代理：读应用列表时那个圈的读屏名字
  ///
  /// In zh, this message translates to:
  /// **'正在读取应用列表'**
  String get a11yLoadingApps;

  /// No description provided for @ruleTargetProxy.
  ///
  /// In zh, this message translates to:
  /// **'代理'**
  String get ruleTargetProxy;

  /// No description provided for @add.
  ///
  /// In zh, this message translates to:
  /// **'添加'**
  String get add;

  /// No description provided for @andMore.
  ///
  /// In zh, this message translates to:
  /// **'{first} 等 {count} 个'**
  String andMore(String first, int count);

  /// No description provided for @builtInRulesCount.
  ///
  /// In zh, this message translates to:
  /// **'订阅自带的规则 · {count} 条'**
  String builtInRulesCount(int count);

  /// No description provided for @appDefaultRules.
  ///
  /// In zh, this message translates to:
  /// **'App 默认规则 · {count} 条'**
  String appDefaultRules(int count);

  /// No description provided for @appDefaultRulesNote.
  ///
  /// In zh, this message translates to:
  /// **'没有使用订阅自带的规则，需要的在上面添加。'**
  String get appDefaultRulesNote;

  /// No description provided for @ruleGroupDefault.
  ///
  /// In zh, this message translates to:
  /// **'默认（{group}）'**
  String ruleGroupDefault(String group);

  /// No description provided for @ruleGroupMissing.
  ///
  /// In zh, this message translates to:
  /// **'订阅里没有「{group}」这个组了，先走默认代理'**
  String ruleGroupMissing(String group);

  /// No description provided for @pauseLogs.
  ///
  /// In zh, this message translates to:
  /// **'暂停'**
  String get pauseLogs;

  /// No description provided for @noLogsYet.
  ///
  /// In zh, this message translates to:
  /// **'还没有日志'**
  String get noLogsYet;

  /// No description provided for @connectToSeeLogs.
  ///
  /// In zh, this message translates to:
  /// **'连接后才有日志'**
  String get connectToSeeLogs;

  /// No description provided for @rulesPendingReconnect.
  ///
  /// In zh, this message translates to:
  /// **'有改动，重新连接后生效'**
  String get rulesPendingReconnect;

  /// No description provided for @reconnect.
  ///
  /// In zh, this message translates to:
  /// **'重新连接'**
  String get reconnect;

  /// No description provided for @rulesApplyFailed.
  ///
  /// In zh, this message translates to:
  /// **'附加规则没有生效：{reason}'**
  String rulesApplyFailed(String reason);

  /// No description provided for @speedTestShort.
  ///
  /// In zh, this message translates to:
  /// **'测速'**
  String get speedTestShort;

  /// No description provided for @viewMode.
  ///
  /// In zh, this message translates to:
  /// **'视图'**
  String get viewMode;

  /// No description provided for @viewList.
  ///
  /// In zh, this message translates to:
  /// **'单列'**
  String get viewList;

  /// No description provided for @viewGrid.
  ///
  /// In zh, this message translates to:
  /// **'双列'**
  String get viewGrid;

  /// No description provided for @moreValues.
  ///
  /// In zh, this message translates to:
  /// **'还有 {count} 个'**
  String moreValues(int count);

  /// No description provided for @a11yExitIp.
  ///
  /// In zh, this message translates to:
  /// **'出口 IP {ip}'**
  String a11yExitIp(String ip);

  /// No description provided for @a11yExitIpLoading.
  ///
  /// In zh, this message translates to:
  /// **'出口 IP，正在获取'**
  String get a11yExitIpLoading;

  /// No description provided for @a11yExitIpFailed.
  ///
  /// In zh, this message translates to:
  /// **'出口 IP 未取到'**
  String get a11yExitIpFailed;

  /// No description provided for @a11yExitIpUnknown.
  ///
  /// In zh, this message translates to:
  /// **'出口 IP 未知'**
  String get a11yExitIpUnknown;

  /// No description provided for @a11yExitIpHidden.
  ///
  /// In zh, this message translates to:
  /// **'出口 IP 已隐藏'**
  String get a11yExitIpHidden;

  /// No description provided for @a11yExitIpShown.
  ///
  /// In zh, this message translates to:
  /// **'出口 IP 已显示'**
  String get a11yExitIpShown;

  /// No description provided for @a11ySpeed.
  ///
  /// In zh, this message translates to:
  /// **'上传每秒 {up}，下载每秒 {down}'**
  String a11ySpeed(String up, String down);

  /// No description provided for @a11yTrafficRemaining.
  ///
  /// In zh, this message translates to:
  /// **'剩余流量 {amount}，共 {total}'**
  String a11yTrafficRemaining(String amount, String total);

  /// No description provided for @a11yExpiresInDays.
  ///
  /// In zh, this message translates to:
  /// **'还有 {days} 天，{date} 到期'**
  String a11yExpiresInDays(String days, String date);

  /// No description provided for @a11ySyncing.
  ///
  /// In zh, this message translates to:
  /// **'正在更新订阅'**
  String get a11ySyncing;

  /// No description provided for @a11ySyncDone.
  ///
  /// In zh, this message translates to:
  /// **'订阅已更新'**
  String get a11ySyncDone;

  /// No description provided for @a11yLatencyMs.
  ///
  /// In zh, this message translates to:
  /// **'延迟 {ms} 毫秒'**
  String a11yLatencyMs(String ms);

  /// No description provided for @a11yNotTested.
  ///
  /// In zh, this message translates to:
  /// **'未测速'**
  String get a11yNotTested;

  /// No description provided for @a11yLatencyTesting.
  ///
  /// In zh, this message translates to:
  /// **'正在测速'**
  String get a11yLatencyTesting;

  /// No description provided for @a11yVia.
  ///
  /// In zh, this message translates to:
  /// **'当前使用 {node}'**
  String a11yVia(String node);

  /// No description provided for @a11yOutboundMode.
  ///
  /// In zh, this message translates to:
  /// **'出站模式 {mode}'**
  String a11yOutboundMode(String mode);

  /// No description provided for @a11yOpenSubscriptionSite.
  ///
  /// In zh, this message translates to:
  /// **'打开订阅主页'**
  String get a11yOpenSubscriptionSite;

  /// No description provided for @openSubscriptionSiteAt.
  ///
  /// In zh, this message translates to:
  /// **'打开订阅主页（{host}）'**
  String openSubscriptionSiteAt(String host);

  /// 桌面端：连接失败时内核原文旁边「复制」按钮的读屏名称，看得见的字仍是「复制」
  ///
  /// In zh, this message translates to:
  /// **'复制错误原文'**
  String get a11yCopyRawReason;

  /// No description provided for @syncAllSubscriptions.
  ///
  /// In zh, this message translates to:
  /// **'更新全部订阅'**
  String get syncAllSubscriptions;

  /// No description provided for @a11ySaving.
  ///
  /// In zh, this message translates to:
  /// **'正在保存'**
  String get a11ySaving;

  /// No description provided for @a11yDisconnecting.
  ///
  /// In zh, this message translates to:
  /// **'正在断开'**
  String get a11yDisconnecting;

  /// No description provided for @a11yMoreActionsFor.
  ///
  /// In zh, this message translates to:
  /// **'{name}，更多操作'**
  String a11yMoreActionsFor(String name);

  /// No description provided for @a11yRuleTarget.
  ///
  /// In zh, this message translates to:
  /// **'去向 {target}'**
  String a11yRuleTarget(String target);

  /// No description provided for @resumeLogs.
  ///
  /// In zh, this message translates to:
  /// **'继续'**
  String get resumeLogs;

  /// No description provided for @clearLogs.
  ///
  /// In zh, this message translates to:
  /// **'清空日志'**
  String get clearLogs;

  /// No description provided for @savedMark.
  ///
  /// In zh, this message translates to:
  /// **'已保存'**
  String get savedMark;

  /// No description provided for @ruleLabelIpIsPrivate.
  ///
  /// In zh, this message translates to:
  /// **'局域网地址'**
  String get ruleLabelIpIsPrivate;

  /// No description provided for @ruleLabelProcessName.
  ///
  /// In zh, this message translates to:
  /// **'进程名'**
  String get ruleLabelProcessName;

  /// No description provided for @ruleLabelRuleSet.
  ///
  /// In zh, this message translates to:
  /// **'规则集'**
  String get ruleLabelRuleSet;

  /// No description provided for @yes.
  ///
  /// In zh, this message translates to:
  /// **'是'**
  String get yes;

  /// No description provided for @no.
  ///
  /// In zh, this message translates to:
  /// **'否'**
  String get no;

  /// No description provided for @connectFailedWith.
  ///
  /// In zh, this message translates to:
  /// **'连接失败：{reason}'**
  String connectFailedWith(String reason);

  /// No description provided for @selectAllShown.
  ///
  /// In zh, this message translates to:
  /// **'全选'**
  String get selectAllShown;

  /// No description provided for @clearSelection.
  ///
  /// In zh, this message translates to:
  /// **'清空'**
  String get clearSelection;

  /// No description provided for @startProxyFirst.
  ///
  /// In zh, this message translates to:
  /// **'请先启动代理服务'**
  String get startProxyFirst;

  /// No description provided for @connectFirst.
  ///
  /// In zh, this message translates to:
  /// **'连接后才能用'**
  String get connectFirst;

  /// No description provided for @exitIpShort.
  ///
  /// In zh, this message translates to:
  /// **'出口 IP'**
  String get exitIpShort;

  /// No description provided for @detectedServiceStatus.
  ///
  /// In zh, this message translates to:
  /// **'检测状态：{status}'**
  String detectedServiceStatus(String status);

  /// No description provided for @a11ySeparator.
  ///
  /// In zh, this message translates to:
  /// **'，'**
  String get a11ySeparator;

  /// No description provided for @syncActionCertificate.
  ///
  /// In zh, this message translates to:
  /// **'证书设置'**
  String get syncActionCertificate;

  /// No description provided for @notALinkHint.
  ///
  /// In zh, this message translates to:
  /// **'这不像订阅链接'**
  String get notALinkHint;

  /// 点「保存」时链接开头不对：少写了 https://，或冒号是全角的
  ///
  /// In zh, this message translates to:
  /// **'这不像订阅链接，要以 http:// 或 https:// 开头'**
  String get linkNeedsScheme;

  /// 失败说明下面的胶囊：用浏览器打开官网上对应的帮助页
  ///
  /// In zh, this message translates to:
  /// **'查看解决办法'**
  String get viewHelp;

  /// 读屏：「查看解决办法」点了会怎样
  ///
  /// In zh, this message translates to:
  /// **'用浏览器打开'**
  String get opensInBrowser;

  /// 「查看解决办法」旁边的胶囊：把失败的说明、帮助页地址和要点复制成一段，贴给 AI 问
  ///
  /// In zh, this message translates to:
  /// **'复制问题'**
  String get copyProblem;

  /// No description provided for @problemCopied.
  ///
  /// In zh, this message translates to:
  /// **'已复制，可以粘贴去问 AI'**
  String get problemCopied;

  /// No description provided for @syncActionCertificateShort.
  ///
  /// In zh, this message translates to:
  /// **'证书设置'**
  String get syncActionCertificateShort;

  /// No description provided for @tvOpenForHelp.
  ///
  /// In zh, this message translates to:
  /// **'或打开 {address}'**
  String tvOpenForHelp(String address);

  /// No description provided for @tvImportCertificateFailed.
  ///
  /// In zh, this message translates to:
  /// **'{host} 的证书没有通过校验。先核对电视的日期和时间，再重试；仍不行请联系服务商'**
  String tvImportCertificateFailed(String host);

  /// 电视：导入失败时帮助页二维码上面的说明
  ///
  /// In zh, this message translates to:
  /// **'用手机扫码，查看解决办法'**
  String get tvScanForHelp;

  /// No description provided for @discardChangesTitle.
  ///
  /// In zh, this message translates to:
  /// **'放弃修改？'**
  String get discardChangesTitle;

  /// No description provided for @discardChangesMessage.
  ///
  /// In zh, this message translates to:
  /// **'还没保存的修改会丢失。'**
  String get discardChangesMessage;

  /// 添加订阅时填了没保存就返回：确认框的标题（编辑时用 discardChangesTitle）
  ///
  /// In zh, this message translates to:
  /// **'放弃添加？'**
  String get discardAddTitle;

  /// 同上，确认框的说明
  ///
  /// In zh, this message translates to:
  /// **'填的内容会丢失。'**
  String get discardAddMessage;

  /// No description provided for @keepEditing.
  ///
  /// In zh, this message translates to:
  /// **'继续编辑'**
  String get keepEditing;

  /// No description provided for @discard.
  ///
  /// In zh, this message translates to:
  /// **'放弃'**
  String get discard;

  /// No description provided for @whitelistNoneSelected.
  ///
  /// In zh, this message translates to:
  /// **'还没有选应用：现在所有应用都走代理'**
  String get whitelistNoneSelected;

  /// No description provided for @appearanceAndLanguage.
  ///
  /// In zh, this message translates to:
  /// **'外观与语言'**
  String get appearanceAndLanguage;

  /// 已连接时换订阅前的确认
  ///
  /// In zh, this message translates to:
  /// **'切换到「{name}」？'**
  String switchSubscriptionTitle(String name);

  /// No description provided for @switchSubscriptionTitleNoName.
  ///
  /// In zh, this message translates to:
  /// **'切换订阅？'**
  String get switchSubscriptionTitleNoName;

  /// No description provided for @switchSubscriptionMessage.
  ///
  /// In zh, this message translates to:
  /// **'当前连接会断开，再用新的订阅连上。'**
  String get switchSubscriptionMessage;

  /// No description provided for @switchAction.
  ///
  /// In zh, this message translates to:
  /// **'切换'**
  String get switchAction;

  /// No description provided for @allowInsecureOnNote.
  ///
  /// In zh, this message translates to:
  /// **'已开启：所有订阅下载时不校验证书'**
  String get allowInsecureOnNote;

  /// No description provided for @saved.
  ///
  /// In zh, this message translates to:
  /// **'已保存'**
  String get saved;

  /// 日志级别的中文叫法，括注在英文原词后面；英文界面为空
  ///
  /// In zh, this message translates to:
  /// **'{level, select, off{关闭} trace{跟踪} debug{调试} info{信息} warn{警告} error{错误} fatal{致命} panic{崩溃} other{}}'**
  String logLevelGloss(String level);

  /// No description provided for @testGroupLatency.
  ///
  /// In zh, this message translates to:
  /// **'测试本组延迟'**
  String get testGroupLatency;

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

  /// No description provided for @filterLogLevel.
  ///
  /// In zh, this message translates to:
  /// **'筛选日志级别'**
  String get filterLogLevel;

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

  /// No description provided for @rulesSelect.
  ///
  /// In zh, this message translates to:
  /// **'多选'**
  String get rulesSelect;

  /// No description provided for @rulesSelectDone.
  ///
  /// In zh, this message translates to:
  /// **'完成'**
  String get rulesSelectDone;

  /// No description provided for @rulesSelectedCount.
  ///
  /// In zh, this message translates to:
  /// **'已选 {count} 条'**
  String rulesSelectedCount(int count);

  /// No description provided for @confirmDeleteRules.
  ///
  /// In zh, this message translates to:
  /// **'确认删除这 {count} 条规则吗？'**
  String confirmDeleteRules(int count);

  /// No description provided for @actionConnect.
  ///
  /// In zh, this message translates to:
  /// **'连接'**
  String get actionConnect;

  /// No description provided for @actionDisconnect.
  ///
  /// In zh, this message translates to:
  /// **'断开'**
  String get actionDisconnect;

  /// No description provided for @actionCancelConnect.
  ///
  /// In zh, this message translates to:
  /// **'取消连接'**
  String get actionCancelConnect;

  /// No description provided for @searchProxies.
  ///
  /// In zh, this message translates to:
  /// **'搜索节点'**
  String get searchProxies;

  /// No description provided for @noMatchingProxies.
  ///
  /// In zh, this message translates to:
  /// **'没有匹配的节点'**
  String get noMatchingProxies;

  /// No description provided for @copy.
  ///
  /// In zh, this message translates to:
  /// **'复制'**
  String get copy;

  /// No description provided for @copied.
  ///
  /// In zh, this message translates to:
  /// **'已复制'**
  String get copied;

  /// No description provided for @copyLink.
  ///
  /// In zh, this message translates to:
  /// **'复制链接'**
  String get copyLink;

  /// No description provided for @copyAll.
  ///
  /// In zh, this message translates to:
  /// **'复制全部'**
  String get copyAll;

  /// No description provided for @searchLogs.
  ///
  /// In zh, this message translates to:
  /// **'搜索日志'**
  String get searchLogs;

  /// No description provided for @keyboardShortcuts.
  ///
  /// In zh, this message translates to:
  /// **'键盘快捷键'**
  String get keyboardShortcuts;

  /// No description provided for @shortcutToggle.
  ///
  /// In zh, this message translates to:
  /// **'连接或断开'**
  String get shortcutToggle;

  /// No description provided for @shortcutBack.
  ///
  /// In zh, this message translates to:
  /// **'返回上一页'**
  String get shortcutBack;

  /// No description provided for @noMatchingLogs.
  ///
  /// In zh, this message translates to:
  /// **'没有匹配的日志'**
  String get noMatchingLogs;

  /// No description provided for @viewLogs.
  ///
  /// In zh, this message translates to:
  /// **'看日志'**
  String get viewLogs;

  /// No description provided for @copyName.
  ///
  /// In zh, this message translates to:
  /// **'复制名称'**
  String get copyName;

  /// No description provided for @copyAddress.
  ///
  /// In zh, this message translates to:
  /// **'复制地址'**
  String get copyAddress;

  /// No description provided for @viewMulti.
  ///
  /// In zh, this message translates to:
  /// **'多列'**
  String get viewMulti;

  /// No description provided for @shortcutSearch.
  ///
  /// In zh, this message translates to:
  /// **'搜索节点或日志'**
  String get shortcutSearch;

  /// No description provided for @modeRuleHint.
  ///
  /// In zh, this message translates to:
  /// **'按规则决定每个连接走哪里'**
  String get modeRuleHint;

  /// No description provided for @modeGlobalHint.
  ///
  /// In zh, this message translates to:
  /// **'全部连接都走代理'**
  String get modeGlobalHint;

  /// No description provided for @modeDirectHint.
  ///
  /// In zh, this message translates to:
  /// **'全部连接都不走代理'**
  String get modeDirectHint;

  /// No description provided for @allGroups.
  ///
  /// In zh, this message translates to:
  /// **'全部代理组'**
  String get allGroups;

  /// No description provided for @quickSwitch.
  ///
  /// In zh, this message translates to:
  /// **'快速切换'**
  String get quickSwitch;

  /// No description provided for @quickSwitchShown.
  ///
  /// In zh, this message translates to:
  /// **'显示 {shown} 个，共 {count} 个'**
  String quickSwitchShown(int shown, int count);

  /// No description provided for @quickSwitchUntested.
  ///
  /// In zh, this message translates to:
  /// **'测速后列出最快的 8 个 · 共 {count} 个'**
  String quickSwitchUntested(int count);

  /// No description provided for @quickSwitchTotal.
  ///
  /// In zh, this message translates to:
  /// **'共 {count} 个节点'**
  String quickSwitchTotal(int count);

  /// No description provided for @allNodes.
  ///
  /// In zh, this message translates to:
  /// **'全部节点'**
  String get allNodes;

  /// No description provided for @sessionDuration.
  ///
  /// In zh, this message translates to:
  /// **'本次 {duration}'**
  String sessionDuration(String duration);

  /// No description provided for @sessionMinutes.
  ///
  /// In zh, this message translates to:
  /// **'{minutes} 分钟'**
  String sessionMinutes(int minutes);

  /// No description provided for @sessionHours.
  ///
  /// In zh, this message translates to:
  /// **'{hours} 小时 {minutes} 分钟'**
  String sessionHours(int hours, int minutes);

  /// No description provided for @sessionUnderMinute.
  ///
  /// In zh, this message translates to:
  /// **'不到 1 分钟'**
  String get sessionUnderMinute;

  /// No description provided for @colName.
  ///
  /// In zh, this message translates to:
  /// **'名称'**
  String get colName;

  /// No description provided for @colType.
  ///
  /// In zh, this message translates to:
  /// **'类型'**
  String get colType;

  /// No description provided for @colLatency.
  ///
  /// In zh, this message translates to:
  /// **'延迟'**
  String get colLatency;

  /// No description provided for @secondsAgo.
  ///
  /// In zh, this message translates to:
  /// **'{count} 秒前'**
  String secondsAgo(int count);

  /// No description provided for @groupManual.
  ///
  /// In zh, this message translates to:
  /// **'手动选择'**
  String get groupManual;

  /// No description provided for @groupAuto.
  ///
  /// In zh, this message translates to:
  /// **'自动选择'**
  String get groupAuto;

  /// No description provided for @nodesCount.
  ///
  /// In zh, this message translates to:
  /// **'节点 · {count} 个'**
  String nodesCount(int count);

  /// No description provided for @viewGroupNodes.
  ///
  /// In zh, this message translates to:
  /// **'查看 {name} 里的节点'**
  String viewGroupNodes(String name);

  /// No description provided for @viaAuto.
  ///
  /// In zh, this message translates to:
  /// **'经 {name} 自动选择'**
  String viaAuto(String name);

  /// No description provided for @viaGroup.
  ///
  /// In zh, this message translates to:
  /// **'经 {name}'**
  String viaGroup(String name);

  /// No description provided for @windowMinimize.
  ///
  /// In zh, this message translates to:
  /// **'最小化'**
  String get windowMinimize;

  /// No description provided for @windowMaximize.
  ///
  /// In zh, this message translates to:
  /// **'最大化'**
  String get windowMaximize;

  /// No description provided for @windowRestore.
  ///
  /// In zh, this message translates to:
  /// **'还原'**
  String get windowRestore;

  /// No description provided for @windowClose.
  ///
  /// In zh, this message translates to:
  /// **'关闭'**
  String get windowClose;

  /// No description provided for @nodeInUse.
  ///
  /// In zh, this message translates to:
  /// **'正在使用'**
  String get nodeInUse;

  /// No description provided for @remainingShort.
  ///
  /// In zh, this message translates to:
  /// **'剩余 {amount}'**
  String remainingShort(String amount);

  /// No description provided for @expiresInDays.
  ///
  /// In zh, this message translates to:
  /// **'{days} 天后到期'**
  String expiresInDays(int days);

  /// No description provided for @dataUsedUp.
  ///
  /// In zh, this message translates to:
  /// **'流量已用完'**
  String get dataUsedUp;

  /// No description provided for @tvPressToConnect.
  ///
  /// In zh, this message translates to:
  /// **'按确认键连接'**
  String get tvPressToConnect;

  /// No description provided for @tvPressToDisconnect.
  ///
  /// In zh, this message translates to:
  /// **'按确认键断开'**
  String get tvPressToDisconnect;

  /// 电视主屏：连接失败后电源键下面的「怎么办」
  ///
  /// In zh, this message translates to:
  /// **'按确认键重试'**
  String get tvPressToRetry;

  /// 电视主屏：没有 VPN 权限时的「怎么办」
  ///
  /// In zh, this message translates to:
  /// **'按确认键，在系统提示里选「确定」'**
  String get tvPressToRetryAllowVpn;

  /// 电视主屏：「添加订阅」下面一行，说明怎么添加
  ///
  /// In zh, this message translates to:
  /// **'用手机扫码添加'**
  String get tvAddByPhone;

  /// 电视主屏：没连接时节点行下面一行（节点页这时也列出节点，只是不能换）
  ///
  /// In zh, this message translates to:
  /// **'连接后才能换节点'**
  String get tvConnectToSwitchNode;

  /// 电视订阅页：订阅卡片右边的「更新」胶囊（竖排，字要短）
  ///
  /// In zh, this message translates to:
  /// **'更新'**
  String get tvSubUpdate;

  /// 电视订阅页：这个订阅正在更新时「更新」胶囊上的字（再按不会重复发起）
  ///
  /// In zh, this message translates to:
  /// **'更新中'**
  String get tvSubUpdating;

  /// 电视日志页：筛选对话框标题下的说明（筛选决定显示哪些行，关掉的级别也不再收新行；对话框没有「确定」，按返回键关）
  ///
  /// In zh, this message translates to:
  /// **'关掉的级别不显示也不再收，重新勾上后关掉前的行回来；按返回键关闭'**
  String get tvLogFilterNote;

  /// 电视设置页：「日志」组里选日志级别的那一行（行里还有 9 个选项；英文写短，960 宽的画布上一行才排得下）
  ///
  /// In zh, this message translates to:
  /// **'日志级别'**
  String get tvLogLevel;

  /// 电视「用手机添加订阅」页：第一步
  ///
  /// In zh, this message translates to:
  /// **'用手机相机扫右边的二维码'**
  String get tvImportStep1;

  /// 电视「用手机添加订阅」页：第二步（「发送到 TV」是手机页面上那颗按钮的字）
  ///
  /// In zh, this message translates to:
  /// **'在手机打开的页面里粘贴订阅链接，点「发送到 TV」'**
  String get tvImportStep2;

  /// 电视「用手机添加订阅」页：第三步
  ///
  /// In zh, this message translates to:
  /// **'电视收到后自动导入'**
  String get tvImportStep3;

  /// 电视「用手机添加订阅」页：地址上面那一行
  ///
  /// In zh, this message translates to:
  /// **'扫不了码时，在手机浏览器里打开'**
  String get tvImportManual;

  /// 电视「用手机添加订阅」页：等待时的状态行，time 是剩下的时间（m:ss），每秒改一次
  ///
  /// In zh, this message translates to:
  /// **'等待手机提交 · {time} 后失效'**
  String tvImportWaitingFor(String time);

  /// 电视「用手机添加订阅」页：导入服务启动中
  ///
  /// In zh, this message translates to:
  /// **'正在准备…'**
  String get tvImportPreparing;

  /// 电视「用手机添加订阅」页：导入中的说明
  ///
  /// In zh, this message translates to:
  /// **'正在下载订阅，一般几秒钟。可以按返回键离开，导入会在后台做完。'**
  String get tvImportImportingNote;

  /// 电视「用手机添加订阅」页：成功后多久自己回去
  ///
  /// In zh, this message translates to:
  /// **'{seconds} 秒后自动回到上一页'**
  String tvImportAutoBack(int seconds);

  /// 电视「用手机添加订阅」页：成功页上的按钮，按了马上回去
  ///
  /// In zh, this message translates to:
  /// **'完成'**
  String get tvImportDone;

  /// 电视：导入中离开了「用手机添加订阅」页、后来导入成功时的提示条
  ///
  /// In zh, this message translates to:
  /// **'订阅已导入'**
  String get tvImportImportedToast;

  /// 电视：导入中离开了「用手机添加订阅」页、后来导入失败时的提示条；reason 是失败的类别，或者原文的第一行
  ///
  /// In zh, this message translates to:
  /// **'导入失败：{reason}'**
  String tvImportFailedBecause(String reason);

  /// 电视的导入失败页、提示条：订阅自己有错时在原因后面说怎么办
  ///
  /// In zh, this message translates to:
  /// **'{reason}，请联系服务商'**
  String tvImportReasonAskProvider(String reason);

  /// 电视：通知权限被拒时的提示条（电视上的提示条不带按钮）
  ///
  /// In zh, this message translates to:
  /// **'没有通知权限：看不到代理的状态通知。下次连接时会再问一次。'**
  String get tvNotificationDeniedTip;

  /// 电视：通知权限被永久拒绝时的提示条（不带按钮，写怎么做）
  ///
  /// In zh, this message translates to:
  /// **'通知权限已关闭：在电视的系统设置 >「应用」里找到 Clash Sing，打开通知。'**
  String get tvNotificationOffTip;

  /// 电视：本地网络权限被拒时的提示条（不带按钮，写怎么做）
  ///
  /// In zh, this message translates to:
  /// **'没有本地网络权限：开着 VPN 时，连不上路由器、NAS 等局域网设备。在电视的系统设置 >「应用」里找到 Clash Sing，允许「附近的设备」。'**
  String get tvLocalNetworkTip;

  /// 电视「用手机添加订阅」页：本地网络权限被拒时的提示条（不带按钮，写怎么做）
  ///
  /// In zh, this message translates to:
  /// **'没有本地网络权限：手机可能打不开电视上的导入页。在电视的系统设置 >「应用」里找到 Clash Sing，允许「附近的设备」。'**
  String get tvWebImportLocalNetworkTip;

  /// 电视上没有完成更新时：二维码左边的说明
  ///
  /// In zh, this message translates to:
  /// **'用手机扫右边的二维码，打开下载页'**
  String get tvUpdateScanTip;

  /// 电视上没有完成更新时：关掉对话框的按钮
  ///
  /// In zh, this message translates to:
  /// **'知道了'**
  String get tvUpdateGotIt;

  /// 桌面设置页的组名：代理模式和系统代理端口
  ///
  /// In zh, this message translates to:
  /// **'连接'**
  String get settingsConnection;

  /// 桌面设置页的组名：User-Agent、测试 URL、允许不安全连接
  ///
  /// In zh, this message translates to:
  /// **'订阅的默认值（单个订阅可以另设）'**
  String get settingsSubscriptionDefaults;

  /// Tun 模式管哪些程序
  ///
  /// In zh, this message translates to:
  /// **'接管整台电脑的流量'**
  String get proxyModeTunNote;

  /// 系统代理模式管哪些程序
  ///
  /// In zh, this message translates to:
  /// **'只管浏览器等遵守系统设置的程序'**
  String get proxyModeSystemProxyNote;

  /// 系统代理端口填得不对
  ///
  /// In zh, this message translates to:
  /// **'填 1024 到 65535 之间的数'**
  String get systemProxyPortInvalid;

  /// 桌面设置页：组名已经写明是默认值，这里不再写
  ///
  /// In zh, this message translates to:
  /// **'允许不安全连接'**
  String get allowInsecure;

  /// 桌面设置页：「允许不安全连接」关着时的说明
  ///
  /// In zh, this message translates to:
  /// **'下载订阅时不校验 HTTPS 证书。只在站点证书异常时临时打开'**
  String get allowInsecureNote;

  /// 桌面设置页：打开官网
  ///
  /// In zh, this message translates to:
  /// **'官网'**
  String get officialSite;

  /// 桌面设置页：打开官网上的使用帮助
  ///
  /// In zh, this message translates to:
  /// **'使用帮助'**
  String get helpDocs;

  /// 快捷键清单里换页那一栏的小标题
  ///
  /// In zh, this message translates to:
  /// **'换页'**
  String get shortcutPages;

  /// 快捷键清单里操作那一栏的小标题
  ///
  /// In zh, this message translates to:
  /// **'操作'**
  String get shortcutActions;

  /// 桌面设置页：User-Agent 一行的说明
  ///
  /// In zh, this message translates to:
  /// **'下载订阅时用它说明自己是哪种客户端'**
  String get userAgentNote;

  /// 桌面设置页：测试 URL 一行的说明
  ///
  /// In zh, this message translates to:
  /// **'测节点延迟时访问的网址'**
  String get testUrlNote;

  /// 测试 URL 填的不是网址：输入框的标签（手机）或名字下面那一行（桌面）换成这一句
  ///
  /// In zh, this message translates to:
  /// **'要以 http:// 或 https:// 开头'**
  String get testUrlInvalid;

  /// 桌面规则页：附加规则排在哪里
  ///
  /// In zh, this message translates to:
  /// **'排在订阅自带规则前面，先匹配的先生效'**
  String get appendRulesOrderNote;

  /// 工具栏上「名称 + 现在的值」的一颗，例如「排序 默认」
  ///
  /// In zh, this message translates to:
  /// **'{label} {value}'**
  String labeledValue(String label, String value);

  /// 快捷键清单：用键盘打开右键菜单（Shift+F10）
  ///
  /// In zh, this message translates to:
  /// **'打开菜单'**
  String get shortcutContextMenu;

  /// 桌面日志页：暂停接收、列表还是空的时那一句
  ///
  /// In zh, this message translates to:
  /// **'已暂停接收日志，点右上角的「继续」接着收'**
  String get logsPausedEmpty;

  /// 桌面日志页：暂停接收、列表有行时写在搜索框旁边的小字
  ///
  /// In zh, this message translates to:
  /// **'已暂停接收'**
  String get logsPausedNote;

  /// 桌面编辑订阅：用设置页里「订阅的默认值」那一组的值（桌面的设置页没有「全局设置」这一层）
  ///
  /// In zh, this message translates to:
  /// **'跟随默认值'**
  String get followDefault;

  /// 桌面编辑订阅：输入框空着时的占位字，括号里是现在的默认值
  ///
  /// In zh, this message translates to:
  /// **'跟随默认值（{value}）'**
  String followDefaultWith(String value);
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
