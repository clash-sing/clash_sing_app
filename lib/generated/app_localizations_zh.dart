// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Chinese (`zh`).
class SZh extends S {
  SZh([String locale = 'zh']) : super(locale);

  @override
  String get appTitle => 'Clash Sing';

  @override
  String get homepage => '项目主页';

  @override
  String get subscriptions => '订阅';

  @override
  String get subscriptionLabel => '订阅';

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
  String get minutes => '分钟';

  @override
  String intervalInDays(int days) {
    return '= $days 天';
  }

  @override
  String intervalInHours(int hours) {
    return '= $hours 小时';
  }

  @override
  String get updateIntervalError => '至少 15 分钟';

  @override
  String get disabled => '不自动更新';

  @override
  String get subscriptionUpdating => '正在更新订阅…';

  @override
  String get scanQRCode => '扫描二维码';

  @override
  String get selectFile => '选择文件';

  @override
  String get newSubscription => '新订阅';

  @override
  String get addSubscriptionLinkHint => '粘贴订阅链接';

  @override
  String get requestNotificationPermissionError => '请求通知权限出错。';

  @override
  String get deniedNotificationPermissionTip => '为确保代理服务正常运行，我们需要您的通知权限。';

  @override
  String get permanentlyDeniedNotificationPermissionTip =>
      '通知权限已被永久拒绝。您需要前往手机的：\n「设置」>「应用」>「ClashSing」>「权限」中手动开启通知，以便代理服务正常运行。';

  @override
  String get deniedLocalNetworkPermissionTip =>
      '没有本地网络权限：开着 VPN 时，连不上路由器、NAS 等局域网设备。';

  @override
  String get permanentlyDeniedLocalNetworkPermissionTip =>
      '本地网络权限已关闭：开着 VPN 时，连不上路由器、NAS 等局域网设备。在「权限」>「附近的设备」中允许。';

  @override
  String get goToSettings => '去设置';

  @override
  String get ok => '确定';

  @override
  String get rule => '规则';

  @override
  String get direct => '直连';

  @override
  String get global => '全局';

  @override
  String get block => '阻断';

  @override
  String get download => '下载';

  @override
  String get upload => '上传';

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
  String deleteNamedTitle(String name) {
    return '删除「$name」？';
  }

  @override
  String get cannotUndo => '此操作不可撤销。';

  @override
  String get cancel => '取消';

  @override
  String get delete => '删除';

  @override
  String get serviceNotRunning => '服务未运行';

  @override
  String get advancedConfiguration => '进阶配置';

  @override
  String get globalSettings => '全局设置';

  @override
  String get logLevel => '日志级别';

  @override
  String get userAgent => 'User-Agent';

  @override
  String get testUrl => '测试 URL';

  @override
  String get outbounds => '节点';

  @override
  String get appendRules => '附加规则';

  @override
  String get addRule => '添加规则';

  @override
  String ruleInputHint(String app) {
    return '域名、IP、端口或$app';
  }

  @override
  String get ruleInputHintNoApp => '域名、IP 或端口';

  @override
  String get ruleMatchBy => '匹配方式';

  @override
  String get ruleMatchAuto => '自动识别';

  @override
  String get ruleMatchPick => '请选择';

  @override
  String get ruleMatchUnknown => '请选择匹配方式';

  @override
  String get ruleTypeNeeded => '认不出这是什么，选一个匹配方式';

  @override
  String get ruleGroupSites => '网站';

  @override
  String get ruleGroupApps => '应用';

  @override
  String get ruleGroupAddresses => '地址';

  @override
  String get ruleGroupSources => '来源';

  @override
  String get pleaseInputRule => '请输入规则';

  @override
  String get ruleFormatError => '规则格式错误';

  @override
  String get ruleToolHint => '按 Enter 添加。可以直接粘贴网址。';

  @override
  String get ruleToolHintMac => '按 Return 添加。可以直接粘贴网址。';

  @override
  String ruleMatchAs(String value) {
    return '按 $value 匹配';
  }

  @override
  String get ruleContent => '内容';

  @override
  String get ruleTarget => '去向';

  @override
  String get rulesEmpty => '还没有规则。规则可以让指定的网站或程序直连、走代理或阻断。';

  @override
  String get rulesEmptyNoApps => '还没有规则。规则可以让指定的网站直连、走代理或阻断。';

  @override
  String a11yRuleAdded(String value) {
    return '已添加 $value';
  }

  @override
  String get copyRuleValue => '复制内容';

  @override
  String get rulesClearSelection => '取消选择';

  @override
  String get applyAppendRulesToast => '附加规则已生效。';

  @override
  String get confirmDeleteRule => '确认删除这条规则吗？';

  @override
  String get ruleLabelDomain => '完整域名';

  @override
  String get ruleDescDomain => '只有这一个域名';

  @override
  String get ruleLabelDomainSuffix => '域名后缀';

  @override
  String get ruleDescDomainSuffix => '含全部子域名';

  @override
  String get ruleLabelDomainKeyword => '域名关键字';

  @override
  String get ruleDescDomainKeyword => '域名里有这几个字';

  @override
  String get ruleLabelDomainRegex => '域名正则表达式';

  @override
  String get ruleDescDomainRegex => '按正则匹配域名';

  @override
  String get ruleLabelPackageName => '包名';

  @override
  String get ruleDescPackageName => '一个 Android 应用';

  @override
  String get ruleDescProcessName => '文件名，不分大小写';

  @override
  String get ruleLabelProcessPath => '进程路径';

  @override
  String get ruleDescProcessPath => '完整路径，不分大小写';

  @override
  String get chooseProgram => '选择程序';

  @override
  String get processRuleProxyNote => '只对使用系统代理的程序有效。';

  @override
  String get ruleLabelIpCidr => 'IP 地址 / CIDR 网段';

  @override
  String get ruleDescIpCidr => '目标地址';

  @override
  String get ruleLabelSourceIpCidr => '源 IP 地址 / CIDR 网段';

  @override
  String get ruleDescSourceIpCidr => '发起连接的设备';

  @override
  String get ruleLabelPort => '端口';

  @override
  String get ruleDescPort => '目标端口';

  @override
  String get ruleLabelPortRange => '端口范围';

  @override
  String get ruleDescPortRange => '例如 1000:2000';

  @override
  String get ruleLabelSourcePort => '源端口';

  @override
  String get ruleDescSourcePort => '发起连接的端口';

  @override
  String get ruleLabelSourcePortRange => '源端口范围';

  @override
  String get ruleDescSourcePortRange => '例如 1000:2000';

  @override
  String get splitTunneling => '分应用代理';

  @override
  String get off => '关闭';

  @override
  String get whitelist => '白名单';

  @override
  String get whitelistDesc => '仅所选应用通过代理访问网络';

  @override
  String get blacklist => '黑名单';

  @override
  String get blacklistDesc => '所选应用不通过代理访问网络';

  @override
  String get selected => '已选';

  @override
  String get activeSubscription => '当前订阅';

  @override
  String get proxyCount => '节点数';

  @override
  String get used => '已用';

  @override
  String get total => '总量';

  @override
  String get expiryTime => '到期时间';

  @override
  String get lastUpdated => '上次更新';

  @override
  String get tapToConnect => '点击连接';

  @override
  String get connecting => '连接中';

  @override
  String get connected => '已连接';

  @override
  String get connectedDirect => '直连中';

  @override
  String get disconnecting => '断开连接';

  @override
  String get pleaseWait => '请稍候…';

  @override
  String get selectedProxy => '当前节点';

  @override
  String get allProxies => '全部节点';

  @override
  String get proxyGroup => '代理组';

  @override
  String get expandAll => '全部展开';

  @override
  String get collapseAll => '全部折叠';

  @override
  String get proxyLogs => '代理日志';

  @override
  String get defaultValue => '默认';

  @override
  String get noSubscriptions => '暂无订阅';

  @override
  String get importSubscriptionTip => '点击导入订阅以开始使用';

  @override
  String get serviceNotInstalledTitle => '没有检测到系统服务';

  @override
  String get serviceNotInstalledMessage => 'Clash Sing 连接时要用到它。安装时会请求管理员权限。';

  @override
  String get desktopSection => '桌面';

  @override
  String get minimizeToTrayTitle => '关闭时最小化到托盘';

  @override
  String get minimizeToMenuBarTitle => '关闭时最小化到菜单栏';

  @override
  String get allowInsecureTitle => '允许不安全连接（全局默认）';

  @override
  String get allowInsecureSubtitle =>
      '下载订阅时跳过 HTTPS 证书校验。仅当订阅站点证书异常时临时开启，存在被窃听风险';

  @override
  String errCertVerifyFailed(String host) {
    return '$host 的证书校验失败：站点证书链可能不完整或不受信任。若确认可信，可在 设置 中开启「允许不安全连接」';
  }

  @override
  String get launchAtLoginTitle => '开机自启';

  @override
  String get launchAtLoginSubtitle => '登录系统时自动启动';

  @override
  String get launchAtLoginNotAllowed => '开机自启没有打开\n请到「系统设置 › 通用 › 登录项」里允许';

  @override
  String get keepProxyOnExitTitle => '退出时保持代理开启';

  @override
  String get keepProxyOnExitSubtitle => '打开后，退出应用代理仍在后台运行';

  @override
  String get trayNextNode => '下一个节点';

  @override
  String get trayChooseNode => '选节点';

  @override
  String switchedToNode(String name) {
    return '已换到 $name';
  }

  @override
  String get notificationChannelName => '连接状态';

  @override
  String get lostNoticeTitle => 'VPN 已断开';

  @override
  String get lostNoticeText => '重新连接时出错，现在没有走代理。点这里打开 App。';

  @override
  String get stoppedNoticeTitle => '代理已断开';

  @override
  String get stoppedNoticeText => '连接意外停止，现在没有走代理。点这里打开 App。';

  @override
  String get lostNoticeChannel => '意外断开提醒';

  @override
  String get trayShowWindow => '显示主窗口';

  @override
  String get trayExit => '退出';

  @override
  String get menuAbout => '关于 Clash Sing';

  @override
  String get menuSettings => '设置…';

  @override
  String get menuServices => '服务';

  @override
  String get menuHide => '隐藏 Clash Sing';

  @override
  String get menuHideOthers => '隐藏其他';

  @override
  String get menuShowAll => '全部显示';

  @override
  String get menuQuit => '退出 Clash Sing';

  @override
  String get menuFile => '文件';

  @override
  String get menuAddSubscription => '添加订阅…';

  @override
  String get menuClose => '关闭';

  @override
  String get menuEdit => '编辑';

  @override
  String get menuUndo => '撤销';

  @override
  String get menuRedo => '重做';

  @override
  String get menuCut => '剪切';

  @override
  String get menuCopy => '拷贝';

  @override
  String get menuPaste => '粘贴';

  @override
  String get menuPasteAndMatchStyle => '粘贴并匹配样式';

  @override
  String get menuDelete => '删除';

  @override
  String get menuSelectAll => '全选';

  @override
  String get menuSearch => '搜索节点或日志';

  @override
  String get menuView => '显示';

  @override
  String get menuTestLatency => '测试延迟';

  @override
  String get menuWindow => '窗口';

  @override
  String get menuMinimize => '最小化';

  @override
  String get menuZoom => '缩放';

  @override
  String get menuBringAllToFront => '前置全部窗口';

  @override
  String get menuHelp => '帮助';

  @override
  String get menuHelpDocs => 'Clash Sing 帮助';

  @override
  String get optionalInput => '选填';

  @override
  String get proxyMode => '代理模式';

  @override
  String get proxyModeTun => 'Tun 模式';

  @override
  String get proxyModeSystemProxy => '系统代理';

  @override
  String get systemProxyPort => '系统代理端口';

  @override
  String get localProxyPort => '本地代理端口';

  @override
  String systemProxyPortActual(String actual) {
    return '现在实际用的是 $actual';
  }

  @override
  String get sortBy => '排序';

  @override
  String get sortDefault => '默认';

  @override
  String get sortByName => '名称';

  @override
  String get sortByDelay => '延迟';

  @override
  String get checkUpdate => '检查更新';

  @override
  String get autoCheckUpdateTitle => '自动检查更新';

  @override
  String get autoCheckUpdateSubtitle => '启动时检查新版本，有更新时提醒';

  @override
  String get checkingUpdate => '正在检查更新…';

  @override
  String get updateAvailableTitle => '发现新版本';

  @override
  String updateAvailableMessage(String latest, String current) {
    return '最新版本 $latest，当前版本 $current';
  }

  @override
  String get alreadyLatest => '已是最新版本';

  @override
  String get checkUpdateFailed => '检查更新失败，请稍后重试';

  @override
  String get goToDownload => '前往下载';

  @override
  String get updateNow => '更新';

  @override
  String updateDownloading(String version) {
    return '正在下载 $version';
  }

  @override
  String updateReady(String version) {
    return '已下载 $version';
  }

  @override
  String get updateInstallNote => '安装时连接会断开。装好后打开 App，重新连接。';

  @override
  String get updateInstallNoteWindows =>
      '安装时 App 会关闭，连接会断开。\n装好后 App 自动打开，再重新连接。';

  @override
  String get updateInstallNoteKeepProxy => '安装时 App 会关闭，装好后自动打开。';

  @override
  String updateInstalling(String version) {
    return '正在安装 $version';
  }

  @override
  String get updateInstall => '安装';

  @override
  String get updateAllowInstallTitle => '允许安装应用';

  @override
  String get updateAllowInstallMessage =>
      '新版本已下载。安装前，系统要你允许 Clash Sing 安装应用：在下一页打开开关，再返回这里。这个权限只用来更新 Clash Sing。\n\n打开开关时，有的系统会关掉 App、断开连接：重新打开 App，再更新一次就行，不用重新下载。';

  @override
  String get updateFailedTitle => '没有完成更新';

  @override
  String get updateFailedMessage => '可以到下载页下载安装包，再手动安装。';

  @override
  String get updateFailedMessageWindows => '可以重试，或到下载页下载安装包，再手动安装。';

  @override
  String get updateFailedInterrupted => '下载中断了。';

  @override
  String get updateFailedMismatch => '安装包校验不符。';

  @override
  String get updateFailedNoPermission => '没有权限打开安装包。';

  @override
  String get webImport => '用手机添加订阅';

  @override
  String get webImportSuccess => '导入成功';

  @override
  String get webImportFailed => '导入失败';

  @override
  String get webImportTimeout => '等待超时，请重试';

  @override
  String get webImportImporting => '正在导入订阅…';

  @override
  String get webImportNoLanAddress => '没有取到电视的局域网地址，请确认电视已连上 Wi-Fi 或网线';

  @override
  String get webImportDeniedLocalNetworkTip => '没有本地网络权限：手机可能打不开电视上的导入页。';

  @override
  String get webImportPermanentlyDeniedLocalNetworkTip =>
      '本地网络权限已关闭：手机可能打不开电视上的导入页。在「权限」>「附近的设备」中允许。';

  @override
  String get setAsCurrent => '设为当前订阅';

  @override
  String get syncSubscription => '更新订阅';

  @override
  String get deleteSubscription => '删除订阅';

  @override
  String get clashMode => '出站模式';

  @override
  String get port => '端口';

  @override
  String get helperUpdateDialogTitle => '系统服务有新版本';

  @override
  String get helperUpdateDialogMessage =>
      'Clash Sing 的系统服务要更新并重启，新版本才会生效。更新时会请求管理员权限。';

  @override
  String get helperUpdateRestartNow => '立即更新';

  @override
  String get helperUpdateSkip => '本次跳过';

  @override
  String get helperUpdateNotDone => '系统服务没有更新，这次先用原来的版本连接';

  @override
  String get helperUpdateRestarting => '正在更新系统服务';

  @override
  String get serviceRestoreDialogTitle => '系统服务未运行';

  @override
  String get serviceRestoreDialogMessage =>
      'Clash Sing 的系统服务已经停止，要先启动它才能连接。启动时会请求管理员权限。';

  @override
  String get serviceRestoreStartNow => '启动服务';

  @override
  String get serviceRestoreCancel => '取消';

  @override
  String get serviceRestoreStarting => '正在启动系统服务';

  @override
  String get serviceInstallNow => '安装服务';

  @override
  String get serviceInstallLater => '以后再说';

  @override
  String get adminPromptWaiting => '请在系统弹出的窗口里点「是」，然后稍等。';

  @override
  String get serviceInstallingTitle => '正在安装系统服务';

  @override
  String get serviceInstallFailedTitle => '系统服务没有装上';

  @override
  String get serviceInstallFailed => '没有系统服务就连不上。可能是在管理员权限确认上点了「否」。';

  @override
  String get close => '关闭';

  @override
  String get on => '开启';

  @override
  String get followGlobalDefault => '跟随全局';

  @override
  String followGlobalWith(String value) {
    return '跟随全局（$value）';
  }

  @override
  String get skipCertificateCheck => '允许不安全连接';

  @override
  String get subscriptionPersonalizationTitle => '覆盖订阅的默认值';

  @override
  String get subscriptionAppendRules => '本订阅的附加规则';

  @override
  String get appendRulesGlobalTitle => '全局规则';

  @override
  String get appendRulesProfileTitle => '本订阅规则';

  @override
  String get globalSettingsDefaultUserAgent => '默认 User-Agent';

  @override
  String get globalSettingsDefaultTestUrl => '默认测试 URL';

  @override
  String get vpnRuleSetDownloadFailed => '首次连接需要下载分流规则，下载失败，请检查网络后重试';

  @override
  String get notConnected => '未连接';

  @override
  String get ipFetchFailed => 'IP 地址获取失败';

  @override
  String get refreshIp => '重新获取 IP';

  @override
  String get exitIpHidden => '已隐藏';

  @override
  String get hideExitIp => '隐藏出口 IP';

  @override
  String get showExitIp => '显示出口 IP';

  @override
  String get testLatency => '测试延迟';

  @override
  String get connectFailed => '连接失败';

  @override
  String get navHome => '主页';

  @override
  String get navProxies => '节点';

  @override
  String get navProfiles => '订阅';

  @override
  String get navSettings => '设置';

  @override
  String get navRules => '规则';

  @override
  String get ipUnavailable => '未取到';

  @override
  String get retryHint => '再点一次重试';

  @override
  String get retryHintAllowVpn => '再点一次，在系统提示里点「确定」';

  @override
  String connectFailThen(String reason, String retry) {
    return '$reason，$retry';
  }

  @override
  String get connectFailNoPermission => '没有 VPN 权限';

  @override
  String get connectFailRuleSet => '规则集下载失败';

  @override
  String get connectFailNoConfig => '读不到当前订阅的配置文件，请更新这个订阅或换一个订阅';

  @override
  String get connectFailNoService => '连不上系统服务。请重试，有提示时按提示安装或启动。';

  @override
  String get connectFailKernelFiles => '内核文件写不进去，现在不能连接。请检查磁盘空间和安全软件，然后重试。';

  @override
  String get connectFailKernel => '启动内核时出错，全部原因在日志里。';

  @override
  String get connectFailRuleSetHint => '首次连接要下载分流规则，没有下载下来：检查网络后重试。';

  @override
  String get connectFailPortInUseCloseApp => '本机的端口被别的程序占用了：关掉占用它的程序再连接。';

  @override
  String connectFailPortInUseAt(String port) {
    return '本机的端口 $port 被别的程序占用了：关掉占用它的程序再连接。';
  }

  @override
  String get connectFailBadConfig => '订阅有内核读不了的配置。先更新订阅，不行再把下面这行发给服务商。';

  @override
  String get connectFailBadConfigTouch => '连接失败：订阅的配置有问题，先更新订阅，还不行就联系服务商';

  @override
  String daysUnit(int days) {
    return '天';
  }

  @override
  String get neverExpires => '长期';

  @override
  String get noExpiryDate => '没有到期日';

  @override
  String get unlimitedData => '不限';

  @override
  String get noDataCap => '流量不限量';

  @override
  String get expiredWord => '已到期';

  @override
  String get todayWord => '今天';

  @override
  String get expiresToday => '今天到期';

  @override
  String get noUsageInfo => '这个订阅没有提供流量和到期信息';

  @override
  String get willUse => '连接后使用';

  @override
  String get directNoProxy => '直连，不经过节点';

  @override
  String get directNodesHint => '切换到规则或全局后，在这里选节点';

  @override
  String get noSubscriptionsYet => '还没有订阅';

  @override
  String get firstRunHint => '添加一个订阅以后就能连接。订阅链接由你的服务商提供。';

  @override
  String shortcutHint(String keys) {
    return '快捷键 $keys';
  }

  @override
  String get subscriptionAddedNext => '订阅已添加，现在可以连接了';

  @override
  String get nodesNeedSubscription => '这里会列出订阅里的节点';

  @override
  String get nodesNeedSubscriptionTip => '添加订阅以后，在这里挑节点、测延迟。';

  @override
  String get nodesNotConnectedNote => '还没有连接。连接后才能换节点和测延迟。';

  @override
  String get nodesSection => '节点';

  @override
  String get addOneToConnect => '粘贴服务商给你的订阅链接，就能连接';

  @override
  String get connectToSeeProxies => '连接后才能看到节点';

  @override
  String get tapPowerHint => '按右下角的电源键连接';

  @override
  String get latencyTimeout => '超时';

  @override
  String get nodeTimedOutTap => '当前节点测速超时，点这里换节点';

  @override
  String get nodeTimedOutPickBelow => '测速超时，在下面换节点';

  @override
  String get activeTag => '当前';

  @override
  String get moreActions => '更多操作';

  @override
  String remainingOf(String total) {
    return '剩余流量，共 $total';
  }

  @override
  String allDataUsed(String total) {
    return '流量已用完，共 $total';
  }

  @override
  String expiresOn(String date) {
    return '$date 到期';
  }

  @override
  String proxyGroupNamed(String name, int count) {
    return '$name · $count 项';
  }

  @override
  String proxyGroupCount(int count) {
    return '代理组 · 共 $count 项';
  }

  @override
  String get updateAll => '更新全部';

  @override
  String get columnName => '名称';

  @override
  String get columnTrafficLeft => '剩余流量';

  @override
  String get columnExpiry => '到期';

  @override
  String get columnUpdated => '上次更新';

  @override
  String nodeTotal(String count) {
    return '$count 个节点';
  }

  @override
  String nodeTotalAndUpdated(String count, String time) {
    return '$count 个节点 · $time 更新';
  }

  @override
  String todayAt(String time) {
    return '今天 $time';
  }

  @override
  String proxiesAndUpdated(String count, String time) {
    return '$count 个节点 · 上次更新 $time';
  }

  @override
  String get save => '保存';

  @override
  String get syncFailed => '更新失败';

  @override
  String selectedNodeGone(String node) {
    return '节点「$node」不在更新后的订阅里，已换成别的节点';
  }

  @override
  String get configFileMissing => '配置文件读不到，更新后可用';

  @override
  String get homeSubSyncFailed => '订阅上次更新失败';

  @override
  String homeSubSyncFailedBecause(String reason) {
    return '订阅上次更新失败：$reason';
  }

  @override
  String syncFailedBecause(String reason) {
    return '更新失败：$reason';
  }

  @override
  String get syncFailureUnreachable => '连不上服务器';

  @override
  String get syncFailureTimeout => '超时';

  @override
  String get syncFailureLinkInvalid => '链接失效';

  @override
  String get syncFailureServerError => '服务器出错';

  @override
  String get syncFailureTooManyRequests => '请求太频繁';

  @override
  String get syncFailureCertificate => '证书问题';

  @override
  String get syncFailureNotSubscription => '内容不是订阅';

  @override
  String get syncFailureOther => '原因不明';

  @override
  String get retry => '重试';

  @override
  String get syncActionEdit => '编辑';

  @override
  String get saveFailed => '保存失败';

  @override
  String saveFailedBecause(String reason) {
    return '保存失败：$reason';
  }

  @override
  String saveFailedBecauseAskProvider(String reason) {
    return '保存失败：$reason，请联系服务商';
  }

  @override
  String saveFailedCertificate(String device) {
    String _temp0 = intl.Intl.selectLogic(device, {
      'phone': '手机',
      'other': '设备',
    });
    return '证书问题：先核对$_temp0的日期和时间。服务商说可以不验证书，才开启下面的「允许不安全连接」';
  }

  @override
  String get saveFailedTimeout => '服务器没有回应，检查网络后再试';

  @override
  String get saveFailedUnreachable => '连不上服务器，检查网络后再试';

  @override
  String get saveFailedNoNodes => '返回的内容里读不出节点，核对链接和套餐期限';

  @override
  String get saveFailedNotFound => '链接找不到（404），到服务商那里重新复制';

  @override
  String get saveFailedGone => '链接已失效（410），到服务商那里重新复制';

  @override
  String saveFailedAccessDenied(int code) {
    return '链接被拒绝访问（$code），到服务商那里重新复制';
  }

  @override
  String get saveFailedTooManyRequests => '请求太频繁（429），过几分钟再试';

  @override
  String saveFailedHttpStatus(int code) {
    return '链接返回 $code，到服务商那里重新复制';
  }

  @override
  String saveFailedServerError(int code) {
    return '服务器出错（$code），过几分钟再试';
  }

  @override
  String get saveFailedNodeLink => '这是单个节点链接，请填服务商给的订阅链接';

  @override
  String get syncFailureNodeLink => '单个节点链接，不是订阅链接';

  @override
  String get syncFailureFileUnreadable => '文件读不了';

  @override
  String get syncFailureNoUsableNodes => '订阅里没有能用的节点';

  @override
  String syncFailureNodeRejected(String name) {
    return '节点 $name 配置有错或不支持';
  }

  @override
  String syncFailureNodesRejected(String names) {
    return '节点 $names 配置有错或不支持';
  }

  @override
  String get syncFailureNodesRejectedUnnamed => '部分节点配置有错';

  @override
  String syncFailureNodesRejectedMore(String names, int count) {
    return '节点 $names 等 $count 个配置有错或不支持';
  }

  @override
  String get syncFailureConfigRejected => '订阅的配置有错';

  @override
  String get syncFailureSelectedNodeRejected => '选中的节点配置有错，原来的内容还在。换一个节点后再更新';

  @override
  String syncFailureSelectedNodeRejectedIn(String group) {
    return '代理组「$group」选中的节点配置有错，原来的内容还在。换一个节点后再更新';
  }

  @override
  String get nodeNameSeparator => '、';

  @override
  String skippedNodesRow(int count) {
    return '跳过 $count 个配置有错或不支持的节点';
  }

  @override
  String get skippedNodesView => '查看';

  @override
  String get skippedNodesTitle => '跳过的节点';

  @override
  String get skippedNodesNote =>
      '这些节点的配置有错，或者内核不支持，和节点能不能连上无关。其余节点照常可用。订阅里的配置改好以后，更新或重新导入就会恢复。原因是导入检查给出的原文。';

  @override
  String get a11ySyncAllDone => '全部订阅已更新';

  @override
  String a11ySyncAllFailed(int count) {
    return '$count 个订阅更新失败';
  }

  @override
  String get paste => '粘贴';

  @override
  String get clipboardEmpty => '剪贴板里没有内容';

  @override
  String get clipboardHasProblem => '剪贴板里是刚复制的问题，请先复制订阅链接';

  @override
  String get unsupportedSubscriptionFile => '只能选 json、yaml、yml、txt 文件';

  @override
  String get addedTapPower => '已添加，按右下角的电源键连接';

  @override
  String get subscriptionAdded => '已添加';

  @override
  String get scanHint => '对准订阅的二维码';

  @override
  String get cameraNotAllowed => '没有相机权限，扫不了二维码';

  @override
  String get cameraFailed => '打不开相机，可以改用粘贴';

  @override
  String get autoGroupHint => '这个分组自动选节点，不能手动选';

  @override
  String get splitOffDesc => '所有应用都经过代理';

  @override
  String get searchApps => '搜索应用';

  @override
  String get savedReconnect => '已保存，重新连接后生效';

  @override
  String get noMatchingApps => '没有找到应用';

  @override
  String get appsLoadFailed => '读不到应用列表';

  @override
  String get a11yLoadingApps => '正在读取应用列表';

  @override
  String get ruleTargetProxy => '代理';

  @override
  String get add => '添加';

  @override
  String andMore(String first, int count) {
    return '$first 等 $count 个';
  }

  @override
  String builtInRulesCount(int count) {
    return '订阅自带的规则 · $count 条';
  }

  @override
  String appDefaultRules(int count) {
    return 'App 默认规则 · $count 条';
  }

  @override
  String get appDefaultRulesNote => '没有使用订阅自带的规则，需要的在上面添加。';

  @override
  String ruleGroupDefault(String group) {
    return '默认（$group）';
  }

  @override
  String ruleGroupMissing(String group) {
    return '订阅里没有「$group」这个组了，先走默认代理';
  }

  @override
  String get pauseLogs => '暂停';

  @override
  String get noLogsYet => '还没有日志';

  @override
  String get connectToSeeLogs => '连接后才有日志';

  @override
  String get rulesPendingReconnect => '有改动，重新连接后生效';

  @override
  String get reconnect => '重新连接';

  @override
  String rulesApplyFailed(String reason) {
    return '附加规则没有生效：$reason';
  }

  @override
  String get speedTestShort => '测速';

  @override
  String get viewMode => '视图';

  @override
  String get viewList => '单列';

  @override
  String get viewGrid => '双列';

  @override
  String moreValues(int count) {
    return '还有 $count 个';
  }

  @override
  String a11yExitIp(String ip) {
    return '出口 IP $ip';
  }

  @override
  String get a11yExitIpLoading => '出口 IP，正在获取';

  @override
  String get a11yExitIpFailed => '出口 IP 未取到';

  @override
  String get a11yExitIpUnknown => '出口 IP 未知';

  @override
  String get a11yExitIpHidden => '出口 IP 已隐藏';

  @override
  String get a11yExitIpShown => '出口 IP 已显示';

  @override
  String a11ySpeed(String up, String down) {
    return '上传每秒 $up，下载每秒 $down';
  }

  @override
  String a11yTrafficRemaining(String amount, String total) {
    return '剩余流量 $amount，共 $total';
  }

  @override
  String a11yExpiresInDays(String days, String date) {
    return '还有 $days 天，$date 到期';
  }

  @override
  String get a11ySyncing => '正在更新订阅';

  @override
  String get a11ySyncDone => '订阅已更新';

  @override
  String a11yLatencyMs(String ms) {
    return '延迟 $ms 毫秒';
  }

  @override
  String get a11yNotTested => '未测速';

  @override
  String get a11yLatencyTesting => '正在测速';

  @override
  String a11yVia(String node) {
    return '当前使用 $node';
  }

  @override
  String a11yOutboundMode(String mode) {
    return '出站模式 $mode';
  }

  @override
  String get a11yOpenSubscriptionSite => '打开订阅主页';

  @override
  String openSubscriptionSiteAt(String host) {
    return '打开订阅主页（$host）';
  }

  @override
  String get a11yCopyRawReason => '复制错误原文';

  @override
  String get syncAllSubscriptions => '更新全部订阅';

  @override
  String get a11ySaving => '正在保存';

  @override
  String get a11yDisconnecting => '正在断开';

  @override
  String a11yMoreActionsFor(String name) {
    return '$name，更多操作';
  }

  @override
  String a11yRuleTarget(String target) {
    return '去向 $target';
  }

  @override
  String get resumeLogs => '继续';

  @override
  String get clearLogs => '清空日志';

  @override
  String get savedMark => '已保存';

  @override
  String get ruleLabelIpIsPrivate => '局域网地址';

  @override
  String get ruleLabelProcessName => '进程名';

  @override
  String get ruleLabelRuleSet => '规则集';

  @override
  String get yes => '是';

  @override
  String get no => '否';

  @override
  String connectFailedWith(String reason) {
    return '连接失败：$reason';
  }

  @override
  String get selectAllShown => '全选';

  @override
  String get clearSelection => '清空';

  @override
  String get startProxyFirst => '请先启动代理服务';

  @override
  String get connectFirst => '连接后才能用';

  @override
  String get exitIpShort => '出口 IP';

  @override
  String detectedServiceStatus(String status) {
    return '检测状态：$status';
  }

  @override
  String get a11ySeparator => '，';

  @override
  String get syncActionCertificate => '证书设置';

  @override
  String get notALinkHint => '这不像订阅链接';

  @override
  String get linkNeedsScheme => '这不像订阅链接，要以 http:// 或 https:// 开头';

  @override
  String get viewHelp => '查看解决办法';

  @override
  String get opensInBrowser => '用浏览器打开';

  @override
  String get copyProblem => '复制问题';

  @override
  String get problemCopied => '已复制，可以粘贴去问 AI';

  @override
  String get syncActionCertificateShort => '证书设置';

  @override
  String tvOpenForHelp(String address) {
    return '或打开 $address';
  }

  @override
  String tvImportCertificateFailed(String host) {
    return '$host 的证书没有通过校验。先核对电视的日期和时间，再重试；仍不行请联系服务商';
  }

  @override
  String get tvScanForHelp => '用手机扫码，查看解决办法';

  @override
  String get discardChangesTitle => '放弃修改？';

  @override
  String get discardChangesMessage => '还没保存的修改会丢失。';

  @override
  String get discardAddTitle => '放弃添加？';

  @override
  String get discardAddMessage => '填的内容会丢失。';

  @override
  String get keepEditing => '继续编辑';

  @override
  String get discard => '放弃';

  @override
  String get whitelistNoneSelected => '还没有选应用：现在所有应用都走代理';

  @override
  String get appearanceAndLanguage => '外观与语言';

  @override
  String switchSubscriptionTitle(String name) {
    return '切换到「$name」？';
  }

  @override
  String get switchSubscriptionTitleNoName => '切换订阅？';

  @override
  String get switchSubscriptionMessage => '当前连接会断开，再用新的订阅连上。';

  @override
  String get switchAction => '切换';

  @override
  String get allowInsecureOnNote => '已开启：所有订阅下载时不校验证书';

  @override
  String get saved => '已保存';

  @override
  String logLevelGloss(String level) {
    String _temp0 = intl.Intl.selectLogic(level, {
      'off': '关闭',
      'trace': '跟踪',
      'debug': '调试',
      'info': '信息',
      'warn': '警告',
      'error': '错误',
      'fatal': '致命',
      'panic': '崩溃',
      'other': '',
    });
    return '$_temp0';
  }

  @override
  String get testGroupLatency => '测试本组延迟';

  @override
  String get switchToListView => '切换为列表';

  @override
  String get switchToGridView => '切换为网格';

  @override
  String get importSubscription => '导入';

  @override
  String get applyAppendRules => '应用规则';

  @override
  String get selectAll => '全选';

  @override
  String get deselectAll => '取消全选';

  @override
  String get filterLogLevel => '筛选日志级别';

  @override
  String get noProxies => '暂无节点';

  @override
  String get noProxiesTip => '导入订阅后，节点显示在这里。';

  @override
  String get vpnPermissionDenied => '没有 VPN 权限，无法连接。请再点一次连接，并在系统弹窗里选择允许。';

  @override
  String get errSubscriptionTimeout => '连接订阅服务器超时，请检查网络后重试';

  @override
  String get errSubscriptionReceiveTimeout => '订阅服务器长时间没有响应，请稍后重试';

  @override
  String get errSubscriptionNetworkUnreachable => '无法连接订阅服务器，请检查网络或订阅地址';

  @override
  String get errSubscriptionDownloadFailed => '订阅下载失败，请稍后重试';

  @override
  String errSubscriptionHttpStatus(int statusCode) {
    return '订阅下载失败（HTTP $statusCode），请检查订阅链接是否有效';
  }

  @override
  String get splitTunnelingSaved => '已保存。已连接时，断开再连接后生效。';

  @override
  String get splitTunnelingOffDesc => '全部应用都通过代理访问网络';

  @override
  String get noLogs => '暂无日志';

  @override
  String get rulesSelect => '多选';

  @override
  String get rulesSelectDone => '完成';

  @override
  String rulesSelectedCount(int count) {
    return '已选 $count 条';
  }

  @override
  String confirmDeleteRules(int count) {
    return '确认删除这 $count 条规则吗？';
  }

  @override
  String get actionConnect => '连接';

  @override
  String get actionDisconnect => '断开';

  @override
  String get actionCancelConnect => '取消连接';

  @override
  String get searchProxies => '搜索节点';

  @override
  String get noMatchingProxies => '没有匹配的节点';

  @override
  String get copy => '复制';

  @override
  String get copied => '已复制';

  @override
  String get copyLink => '复制链接';

  @override
  String get copyAll => '复制全部';

  @override
  String get searchLogs => '搜索日志';

  @override
  String get keyboardShortcuts => '键盘快捷键';

  @override
  String get shortcutToggle => '连接或断开';

  @override
  String get shortcutBack => '返回上一页';

  @override
  String get noMatchingLogs => '没有匹配的日志';

  @override
  String get viewLogs => '看日志';

  @override
  String get copyName => '复制名称';

  @override
  String get copyAddress => '复制地址';

  @override
  String get viewMulti => '多列';

  @override
  String get shortcutSearch => '搜索节点或日志';

  @override
  String get modeRuleHint => '按规则决定每个连接走哪里';

  @override
  String get modeGlobalHint => '全部连接都走代理';

  @override
  String get modeDirectHint => '全部连接都不走代理';

  @override
  String get allGroups => '全部代理组';

  @override
  String get quickSwitch => '快速切换';

  @override
  String quickSwitchShown(int shown, int count) {
    return '显示 $shown 个，共 $count 个';
  }

  @override
  String quickSwitchUntested(int count) {
    return '测速后列出最快的 8 个 · 共 $count 个';
  }

  @override
  String quickSwitchTotal(int count) {
    return '共 $count 个节点';
  }

  @override
  String get allNodes => '全部节点';

  @override
  String sessionDuration(String duration) {
    return '本次 $duration';
  }

  @override
  String sessionMinutes(int minutes) {
    return '$minutes 分钟';
  }

  @override
  String sessionHours(int hours, int minutes) {
    return '$hours 小时 $minutes 分钟';
  }

  @override
  String get sessionUnderMinute => '不到 1 分钟';

  @override
  String get colName => '名称';

  @override
  String get colType => '类型';

  @override
  String get colLatency => '延迟';

  @override
  String secondsAgo(int count) {
    return '$count 秒前';
  }

  @override
  String get groupManual => '手动选择';

  @override
  String get groupAuto => '自动选择';

  @override
  String nodesCount(int count) {
    return '节点 · $count 个';
  }

  @override
  String viewGroupNodes(String name) {
    return '查看 $name 里的节点';
  }

  @override
  String viaAuto(String name) {
    return '经 $name 自动选择';
  }

  @override
  String viaGroup(String name) {
    return '经 $name';
  }

  @override
  String get windowMinimize => '最小化';

  @override
  String get windowMaximize => '最大化';

  @override
  String get windowRestore => '还原';

  @override
  String get windowClose => '关闭';

  @override
  String get nodeInUse => '正在使用';

  @override
  String remainingShort(String amount) {
    return '剩余 $amount';
  }

  @override
  String expiresInDays(int days) {
    return '$days 天后到期';
  }

  @override
  String get dataUsedUp => '流量已用完';

  @override
  String get tvPressToConnect => '按确认键连接';

  @override
  String get tvPressToDisconnect => '按确认键断开';

  @override
  String get tvPressToRetry => '按确认键重试';

  @override
  String get tvPressToRetryAllowVpn => '按确认键，在系统提示里选「确定」';

  @override
  String get tvAddByPhone => '用手机扫码添加';

  @override
  String get tvConnectToSwitchNode => '连接后才能换节点';

  @override
  String get tvSubUpdate => '更新';

  @override
  String get tvSubUpdating => '更新中';

  @override
  String get tvLogFilterNote => '关掉的级别不显示也不再收，重新勾上后关掉前的行回来；按返回键关闭';

  @override
  String get tvLogLevel => '日志级别';

  @override
  String get tvImportStep1 => '用手机相机扫右边的二维码';

  @override
  String get tvImportStep2 => '在手机打开的页面里粘贴订阅链接，点「发送到 TV」';

  @override
  String get tvImportStep3 => '电视收到后自动导入';

  @override
  String get tvImportManual => '扫不了码时，在手机浏览器里打开';

  @override
  String tvImportWaitingFor(String time) {
    return '等待手机提交 · $time 后失效';
  }

  @override
  String get tvImportPreparing => '正在准备…';

  @override
  String get tvImportImportingNote => '正在下载订阅，一般几秒钟。可以按返回键离开，导入会在后台做完。';

  @override
  String tvImportAutoBack(int seconds) {
    return '$seconds 秒后自动回到上一页';
  }

  @override
  String get tvImportDone => '完成';

  @override
  String get tvImportImportedToast => '订阅已导入';

  @override
  String tvImportFailedBecause(String reason) {
    return '导入失败：$reason';
  }

  @override
  String tvImportReasonAskProvider(String reason) {
    return '$reason，请联系服务商';
  }

  @override
  String get tvNotificationDeniedTip => '没有通知权限：看不到代理的状态通知。下次连接时会再问一次。';

  @override
  String get tvNotificationOffTip =>
      '通知权限已关闭：在电视的系统设置 >「应用」里找到 Clash Sing，打开通知。';

  @override
  String get tvLocalNetworkTip =>
      '没有本地网络权限：开着 VPN 时，连不上路由器、NAS 等局域网设备。在电视的系统设置 >「应用」里找到 Clash Sing，允许「附近的设备」。';

  @override
  String get tvWebImportLocalNetworkTip =>
      '没有本地网络权限：手机可能打不开电视上的导入页。在电视的系统设置 >「应用」里找到 Clash Sing，允许「附近的设备」。';

  @override
  String get tvUpdateScanTip => '用手机扫右边的二维码，打开下载页';

  @override
  String get tvUpdateGotIt => '知道了';

  @override
  String get settingsConnection => '连接';

  @override
  String get settingsSubscriptionDefaults => '订阅的默认值（单个订阅可以另设）';

  @override
  String get proxyModeTunNote => '接管整台电脑的流量';

  @override
  String get proxyModeSystemProxyNote => '只管浏览器等遵守系统设置的程序';

  @override
  String get systemProxyPortInvalid => '填 1024 到 65535 之间的数';

  @override
  String get allowInsecure => '允许不安全连接';

  @override
  String get allowInsecureNote => '下载订阅时不校验 HTTPS 证书。只在站点证书异常时临时打开';

  @override
  String get officialSite => '官网';

  @override
  String get helpDocs => '使用帮助';

  @override
  String get shortcutPages => '换页';

  @override
  String get shortcutActions => '操作';

  @override
  String get userAgentNote => '下载订阅时用它说明自己是哪种客户端';

  @override
  String get testUrlNote => '测节点延迟时访问的网址';

  @override
  String get testUrlInvalid => '要以 http:// 或 https:// 开头';

  @override
  String get appendRulesOrderNote => '排在订阅自带规则前面，先匹配的先生效';

  @override
  String labeledValue(String label, String value) {
    return '$label $value';
  }

  @override
  String get shortcutContextMenu => '打开菜单';

  @override
  String get logsPausedEmpty => '已暂停接收日志，点右上角的「继续」接着收';

  @override
  String get logsPausedNote => '已暂停接收';

  @override
  String get followDefault => '跟随默认值';

  @override
  String followDefaultWith(String value) {
    return '跟随默认值（$value）';
  }
}

/// The translations for Chinese, using the Han script (`zh_Hant`).
class SZhHant extends SZh {
  SZhHant() : super('zh_Hant');

  @override
  String get appTitle => 'Clash Sing';

  @override
  String get homepage => '專案首頁';

  @override
  String get subscriptions => '訂閱';

  @override
  String get subscriptionLabel => '訂閱';

  @override
  String get settings => '設定';

  @override
  String get addSubscription => '新增訂閱';

  @override
  String get editSubscription => '編輯訂閱';

  @override
  String get subscriptionName => '訂閱名稱';

  @override
  String get subscriptionLink => '訂閱連結';

  @override
  String get updateInterval => '更新週期';

  @override
  String get pleaseEnterSubscriptionLink => '請輸入訂閱連結';

  @override
  String get minutes => '分鐘';

  @override
  String intervalInDays(int days) {
    return '= $days 天';
  }

  @override
  String intervalInHours(int hours) {
    return '= $hours 小時';
  }

  @override
  String get updateIntervalError => '至少 15 分鐘';

  @override
  String get disabled => '不自動更新';

  @override
  String get subscriptionUpdating => '正在更新訂閱…';

  @override
  String get scanQRCode => '掃描二維碼';

  @override
  String get selectFile => '選取檔案';

  @override
  String get newSubscription => '新訂閱';

  @override
  String get addSubscriptionLinkHint => '貼上訂閱連結';

  @override
  String get requestNotificationPermissionError => '請求通知權限時發生錯誤。';

  @override
  String get deniedNotificationPermissionTip => '為確保代理服務正常運作，我們需要您的通知權限。';

  @override
  String get permanentlyDeniedNotificationPermissionTip =>
      '通知權限已被永久拒絕。您需要前往手機的：\n「設定」>「應用程式」>「ClashSing」>「權限」中手動啟用通知，以便代理服務正常運作。';

  @override
  String get deniedLocalNetworkPermissionTip =>
      '沒有本機網路權限：開著 VPN 時，連不上路由器、NAS 等區域網路裝置。';

  @override
  String get permanentlyDeniedLocalNetworkPermissionTip =>
      '本機網路權限已關閉：開著 VPN 時，連不上路由器、NAS 等區域網路裝置。在「權限」>「鄰近裝置」中允許。';

  @override
  String get goToSettings => '前往設定';

  @override
  String get ok => '確定';

  @override
  String get rule => '規則';

  @override
  String get direct => '直連';

  @override
  String get global => '全域';

  @override
  String get block => '阻擋';

  @override
  String get download => '下載';

  @override
  String get upload => '上傳';

  @override
  String get logs => '日誌';

  @override
  String get theme => '主題';

  @override
  String get appTheme => '應用程式主題';

  @override
  String get chooseTheme => '選擇主題';

  @override
  String get systemDefault => '系統預設';

  @override
  String get themeLight => '淺色';

  @override
  String get themeDark => '深色';

  @override
  String get language => '語言';

  @override
  String get appLanguage => '應用程式語言';

  @override
  String get chooseLanguage => '選擇語言';

  @override
  String get english => 'English';

  @override
  String get simplifiedChinese => '简体中文';

  @override
  String get traditionalChinese => '繁體中文';

  @override
  String get about => '關於';

  @override
  String get repositoryUrl => '程式碼儲存庫';

  @override
  String get projectHomepage => '專案首頁';

  @override
  String get version => '版本';

  @override
  String get confirmDelete => '確認刪除';

  @override
  String deleteNamedTitle(String name) {
    return '刪除「$name」？';
  }

  @override
  String get cannotUndo => '此操作不可撤銷。';

  @override
  String get cancel => '取消';

  @override
  String get delete => '刪除';

  @override
  String get serviceNotRunning => '服務未執行';

  @override
  String get advancedConfiguration => '進階配置';

  @override
  String get globalSettings => '全域設定';

  @override
  String get logLevel => '日誌級別';

  @override
  String get userAgent => 'User-Agent';

  @override
  String get testUrl => '測試 URL';

  @override
  String get outbounds => '節點';

  @override
  String get appendRules => '附加規則';

  @override
  String get addRule => '新增規則';

  @override
  String ruleInputHint(String app) {
    return '域名、IP、連接埠或$app';
  }

  @override
  String get ruleInputHintNoApp => '域名、IP 或連接埠';

  @override
  String get ruleMatchBy => '匹配方式';

  @override
  String get ruleMatchAuto => '自動識別';

  @override
  String get ruleMatchPick => '請選擇';

  @override
  String get ruleMatchUnknown => '請選擇匹配方式';

  @override
  String get ruleTypeNeeded => '認不出這是什麼，選一個匹配方式';

  @override
  String get ruleGroupSites => '網站';

  @override
  String get ruleGroupApps => '應用程式';

  @override
  String get ruleGroupAddresses => '位址';

  @override
  String get ruleGroupSources => '來源';

  @override
  String get pleaseInputRule => '請輸入規則';

  @override
  String get ruleFormatError => '規則格式錯誤';

  @override
  String get ruleToolHint => '按 Enter 新增。可以直接貼上網址。';

  @override
  String get ruleToolHintMac => '按 Return 新增。可以直接貼上網址。';

  @override
  String ruleMatchAs(String value) {
    return '按 $value 比對';
  }

  @override
  String get ruleContent => '內容';

  @override
  String get ruleTarget => '去向';

  @override
  String get rulesEmpty => '還沒有規則。規則可以讓指定的網站或程式直連、走代理或阻擋。';

  @override
  String get rulesEmptyNoApps => '還沒有規則。規則可以讓指定的網站直連、走代理或阻擋。';

  @override
  String a11yRuleAdded(String value) {
    return '已新增 $value';
  }

  @override
  String get copyRuleValue => '複製內容';

  @override
  String get rulesClearSelection => '取消選擇';

  @override
  String get applyAppendRulesToast => '附加規則已生效。';

  @override
  String get confirmDeleteRule => '確認刪除這條規則嗎？';

  @override
  String get ruleLabelDomain => '完整域名';

  @override
  String get ruleDescDomain => '只有這一個域名';

  @override
  String get ruleLabelDomainSuffix => '域名後綴';

  @override
  String get ruleDescDomainSuffix => '含全部子域名';

  @override
  String get ruleLabelDomainKeyword => '域名關鍵字';

  @override
  String get ruleDescDomainKeyword => '域名裡有這幾個字';

  @override
  String get ruleLabelDomainRegex => '域名正規表達式';

  @override
  String get ruleDescDomainRegex => '按正規表達式匹配域名';

  @override
  String get ruleLabelPackageName => '套件名稱';

  @override
  String get ruleDescPackageName => '一個 Android 應用程式';

  @override
  String get ruleDescProcessName => '檔案名稱，不分大小寫';

  @override
  String get ruleLabelProcessPath => '程序路徑';

  @override
  String get ruleDescProcessPath => '完整路徑，不分大小寫';

  @override
  String get chooseProgram => '選擇程式';

  @override
  String get processRuleProxyNote => '只對使用系統代理的程式有效。';

  @override
  String get ruleLabelIpCidr => 'IP 位址 / CIDR 網段';

  @override
  String get ruleDescIpCidr => '目標位址';

  @override
  String get ruleLabelSourceIpCidr => '來源 IP 位址 / CIDR 網段';

  @override
  String get ruleDescSourceIpCidr => '發起連線的裝置';

  @override
  String get ruleLabelPort => '連接埠';

  @override
  String get ruleDescPort => '目標連接埠';

  @override
  String get ruleLabelPortRange => '連接埠範圍';

  @override
  String get ruleDescPortRange => '例如 1000:2000';

  @override
  String get ruleLabelSourcePort => '來源連接埠';

  @override
  String get ruleDescSourcePort => '發起連線的連接埠';

  @override
  String get ruleLabelSourcePortRange => '來源連接埠範圍';

  @override
  String get ruleDescSourcePortRange => '例如 1000:2000';

  @override
  String get splitTunneling => '應用程式分流';

  @override
  String get off => '關閉';

  @override
  String get whitelist => '白名單';

  @override
  String get whitelistDesc => '僅所選應用程式透過代理存取網路';

  @override
  String get blacklist => '黑名單';

  @override
  String get blacklistDesc => '所選應用程式不透過代理存取網路';

  @override
  String get selected => '已選';

  @override
  String get activeSubscription => '目前訂閱';

  @override
  String get proxyCount => '節點數';

  @override
  String get used => '已用';

  @override
  String get total => '總量';

  @override
  String get expiryTime => '到期時間';

  @override
  String get lastUpdated => '上次更新';

  @override
  String get tapToConnect => '點擊連線';

  @override
  String get connecting => '連線中';

  @override
  String get connected => '已連線';

  @override
  String get connectedDirect => '直連中';

  @override
  String get disconnecting => '中斷連線';

  @override
  String get pleaseWait => '請稍候…';

  @override
  String get selectedProxy => '目前節點';

  @override
  String get allProxies => '全部節點';

  @override
  String get proxyGroup => '代理群組';

  @override
  String get expandAll => '全部展開';

  @override
  String get collapseAll => '全部摺疊';

  @override
  String get proxyLogs => '代理日誌';

  @override
  String get defaultValue => '預設';

  @override
  String get noSubscriptions => '暫無訂閱';

  @override
  String get importSubscriptionTip => '點擊匯入訂閱以開始使用';

  @override
  String get serviceNotInstalledTitle => '沒有偵測到系統服務';

  @override
  String get serviceNotInstalledMessage => 'Clash Sing 連線時要用到它。安裝時會請求管理員權限。';

  @override
  String get desktopSection => '桌面';

  @override
  String get minimizeToTrayTitle => '關閉時最小化到系統匣';

  @override
  String get minimizeToMenuBarTitle => '關閉時最小化到選單列';

  @override
  String get allowInsecureTitle => '允許不安全連線（全域預設）';

  @override
  String get allowInsecureSubtitle =>
      '下載訂閱時跳過 HTTPS 憑證校驗。僅當訂閱站點憑證異常時臨時開啟，存在被竊聽風險';

  @override
  String errCertVerifyFailed(String host) {
    return '$host 的憑證校驗失敗：站點憑證鏈可能不完整或不受信任。若確認可信，可在 設定 中開啟「允許不安全連線」';
  }

  @override
  String get launchAtLoginTitle => '開機自啟';

  @override
  String get launchAtLoginSubtitle => '登入系統時自動啟動';

  @override
  String get launchAtLoginNotAllowed => '開機自啟沒有開啟\n請到「系統設定 › 一般 › 登入項目」裡允許';

  @override
  String get keepProxyOnExitTitle => '結束時保持代理開啟';

  @override
  String get keepProxyOnExitSubtitle => '開啟後，結束應用程式代理仍在背景執行';

  @override
  String get trayNextNode => '下一個節點';

  @override
  String get trayChooseNode => '選節點';

  @override
  String switchedToNode(String name) {
    return '已換到 $name';
  }

  @override
  String get notificationChannelName => '連線狀態';

  @override
  String get lostNoticeTitle => 'VPN 已中斷連線';

  @override
  String get lostNoticeText => '重新連線時出錯，現在沒有走代理。點這裡開啟 App。';

  @override
  String get stoppedNoticeTitle => '代理已中斷連線';

  @override
  String get stoppedNoticeText => '連線意外停止，現在沒有走代理。點這裡開啟 App。';

  @override
  String get lostNoticeChannel => '意外中斷提醒';

  @override
  String get trayShowWindow => '顯示主視窗';

  @override
  String get trayExit => '結束';

  @override
  String get menuAbout => '關於 Clash Sing';

  @override
  String get menuSettings => '設定⋯';

  @override
  String get menuServices => '服務';

  @override
  String get menuHide => '隱藏 Clash Sing';

  @override
  String get menuHideOthers => '隱藏其他';

  @override
  String get menuShowAll => '顯示全部';

  @override
  String get menuQuit => '結束 Clash Sing';

  @override
  String get menuFile => '檔案';

  @override
  String get menuAddSubscription => '新增訂閱⋯';

  @override
  String get menuClose => '關閉';

  @override
  String get menuEdit => '編輯';

  @override
  String get menuUndo => '還原';

  @override
  String get menuRedo => '重做';

  @override
  String get menuCut => '剪下';

  @override
  String get menuCopy => '拷貝';

  @override
  String get menuPaste => '貼上';

  @override
  String get menuPasteAndMatchStyle => '貼上並符合樣式';

  @override
  String get menuDelete => '刪除';

  @override
  String get menuSelectAll => '全選';

  @override
  String get menuSearch => '搜尋節點或日誌';

  @override
  String get menuView => '顯示方式';

  @override
  String get menuTestLatency => '測試延遲';

  @override
  String get menuWindow => '視窗';

  @override
  String get menuMinimize => '縮到最小';

  @override
  String get menuZoom => '縮放';

  @override
  String get menuBringAllToFront => '將此程式所有視窗移至最前';

  @override
  String get menuHelp => '輔助說明';

  @override
  String get menuHelpDocs => 'Clash Sing 輔助說明';

  @override
  String get optionalInput => '選填';

  @override
  String get proxyMode => '代理模式';

  @override
  String get proxyModeTun => 'Tun 模式';

  @override
  String get proxyModeSystemProxy => '系統代理';

  @override
  String get systemProxyPort => '系統代理連接埠';

  @override
  String get localProxyPort => '本機代理連接埠';

  @override
  String systemProxyPortActual(String actual) {
    return '現在實際用的是 $actual';
  }

  @override
  String get sortBy => '排序';

  @override
  String get sortDefault => '預設';

  @override
  String get sortByName => '名稱';

  @override
  String get sortByDelay => '延遲';

  @override
  String get checkUpdate => '檢查更新';

  @override
  String get autoCheckUpdateTitle => '自動檢查更新';

  @override
  String get autoCheckUpdateSubtitle => '啟動時檢查新版本，有更新時提醒';

  @override
  String get checkingUpdate => '正在檢查更新…';

  @override
  String get updateAvailableTitle => '發現新版本';

  @override
  String updateAvailableMessage(String latest, String current) {
    return '最新版本 $latest，目前版本 $current';
  }

  @override
  String get alreadyLatest => '已是最新版本';

  @override
  String get checkUpdateFailed => '檢查更新失敗，請稍後重試';

  @override
  String get goToDownload => '前往下載';

  @override
  String get updateNow => '更新';

  @override
  String updateDownloading(String version) {
    return '正在下載 $version';
  }

  @override
  String updateReady(String version) {
    return '已下載 $version';
  }

  @override
  String get updateInstallNote => '安裝時連線會斷開。裝好後開啟 App，重新連線。';

  @override
  String get updateInstallNoteWindows =>
      '安裝時 App 會關閉，連線會斷開。\n裝好後 App 自動開啟，再重新連線。';

  @override
  String get updateInstallNoteKeepProxy => '安裝時 App 會關閉，裝好後自動開啟。';

  @override
  String updateInstalling(String version) {
    return '正在安裝 $version';
  }

  @override
  String get updateInstall => '安裝';

  @override
  String get updateAllowInstallTitle => '允許安裝應用程式';

  @override
  String get updateAllowInstallMessage =>
      '新版本已下載。安裝前，系統要你允許 Clash Sing 安裝應用程式：在下一頁開啟開關，再返回這裡。這個權限只用來更新 Clash Sing。\n\n開啟開關時，有的系統會關掉 App、中斷連線：重新開啟 App，再更新一次就行，不用重新下載。';

  @override
  String get updateFailedTitle => '沒有完成更新';

  @override
  String get updateFailedMessage => '可以到下載頁下載安裝檔，再手動安裝。';

  @override
  String get updateFailedMessageWindows => '可以重試，或到下載頁下載安裝檔，再手動安裝。';

  @override
  String get updateFailedInterrupted => '下載中斷了。';

  @override
  String get updateFailedMismatch => '安裝檔校驗不符。';

  @override
  String get updateFailedNoPermission => '沒有權限開啟安裝檔。';

  @override
  String get webImport => '用手機新增訂閱';

  @override
  String get webImportSuccess => '匯入成功';

  @override
  String get webImportFailed => '匯入失敗';

  @override
  String get webImportTimeout => '等待逾時，請重試';

  @override
  String get webImportImporting => '正在匯入訂閱…';

  @override
  String get webImportNoLanAddress => '沒有取得電視的區域網路位址，請確認電視已連上 Wi-Fi 或網路線';

  @override
  String get webImportDeniedLocalNetworkTip => '沒有本機網路權限：手機可能打不開電視上的匯入頁。';

  @override
  String get webImportPermanentlyDeniedLocalNetworkTip =>
      '本機網路權限已關閉：手機可能打不開電視上的匯入頁。在「權限」>「鄰近裝置」中允許。';

  @override
  String get setAsCurrent => '設為目前訂閱';

  @override
  String get syncSubscription => '更新訂閱';

  @override
  String get deleteSubscription => '刪除訂閱';

  @override
  String get clashMode => '出站模式';

  @override
  String get port => '連接埠';

  @override
  String get helperUpdateDialogTitle => '系統服務有新版本';

  @override
  String get helperUpdateDialogMessage =>
      'Clash Sing 的系統服務要更新並重啟，新版本才會生效。更新時會請求管理員權限。';

  @override
  String get helperUpdateRestartNow => '立即更新';

  @override
  String get helperUpdateSkip => '本次略過';

  @override
  String get helperUpdateNotDone => '系統服務沒有更新，這次先用原來的版本連線';

  @override
  String get helperUpdateRestarting => '正在更新系統服務';

  @override
  String get serviceRestoreDialogTitle => '系統服務未運行';

  @override
  String get serviceRestoreDialogMessage =>
      'Clash Sing 的系統服務已經停止，要先啟動它才能連線。啟動時會請求管理員權限。';

  @override
  String get serviceRestoreStartNow => '啟動服務';

  @override
  String get serviceRestoreCancel => '取消';

  @override
  String get serviceRestoreStarting => '正在啟動系統服務';

  @override
  String get serviceInstallNow => '安裝服務';

  @override
  String get serviceInstallLater => '以後再說';

  @override
  String get adminPromptWaiting => '請在系統跳出的視窗裡點「是」，然後稍等。';

  @override
  String get serviceInstallingTitle => '正在安裝系統服務';

  @override
  String get serviceInstallFailedTitle => '系統服務沒有裝上';

  @override
  String get serviceInstallFailed => '沒有系統服務就連不上。可能是在管理員權限確認上點了「否」。';

  @override
  String get close => '關閉';

  @override
  String get on => '開啟';

  @override
  String get followGlobalDefault => '跟隨全域';

  @override
  String followGlobalWith(String value) {
    return '跟隨全域（$value）';
  }

  @override
  String get skipCertificateCheck => '允許不安全連線';

  @override
  String get subscriptionPersonalizationTitle => '覆寫訂閱的預設值';

  @override
  String get subscriptionAppendRules => '本訂閱的附加規則';

  @override
  String get appendRulesGlobalTitle => '全域規則';

  @override
  String get appendRulesProfileTitle => '本訂閱規則';

  @override
  String get globalSettingsDefaultUserAgent => '預設 User-Agent';

  @override
  String get globalSettingsDefaultTestUrl => '預設測試 URL';

  @override
  String get vpnRuleSetDownloadFailed => '首次連線需要下載分流規則，下載失敗，請檢查網路後重試';

  @override
  String get notConnected => '未連線';

  @override
  String get ipFetchFailed => 'IP 位址取得失敗';

  @override
  String get refreshIp => '重新取得 IP';

  @override
  String get exitIpHidden => '已隱藏';

  @override
  String get hideExitIp => '隱藏出口 IP';

  @override
  String get showExitIp => '顯示出口 IP';

  @override
  String get testLatency => '測試延遲';

  @override
  String get connectFailed => '連線失敗';

  @override
  String get navHome => '主頁';

  @override
  String get navProxies => '節點';

  @override
  String get navProfiles => '訂閱';

  @override
  String get navSettings => '設定';

  @override
  String get navRules => '規則';

  @override
  String get ipUnavailable => '未取得';

  @override
  String get retryHint => '再點一次重試';

  @override
  String get retryHintAllowVpn => '再點一次，在系統提示裡點「確定」';

  @override
  String connectFailThen(String reason, String retry) {
    return '$reason，$retry';
  }

  @override
  String get connectFailNoPermission => '沒有 VPN 權限';

  @override
  String get connectFailRuleSet => '規則集下載失敗';

  @override
  String get connectFailNoConfig => '讀不到目前訂閱的設定檔，請更新這個訂閱或換一個訂閱';

  @override
  String get connectFailNoService => '連不上系統服務。請重試，有提示時按提示安裝或啟動。';

  @override
  String get connectFailKernelFiles => '核心檔案寫不進去，現在不能連線。請檢查磁碟空間和安全軟體，然後重試。';

  @override
  String get connectFailKernel => '啟動核心時出錯，全部原因在日誌裡。';

  @override
  String get connectFailRuleSetHint => '首次連線要下載分流規則，沒有下載下來：檢查網路後重試。';

  @override
  String get connectFailPortInUseCloseApp => '本機的連接埠被別的程式佔用了：關掉佔用它的程式再連線。';

  @override
  String connectFailPortInUseAt(String port) {
    return '本機的連接埠 $port 被別的程式佔用了：關掉佔用它的程式再連線。';
  }

  @override
  String get connectFailBadConfig => '訂閱有核心讀不了的設定。先更新訂閱，不行再把下面這行發給服務商。';

  @override
  String get connectFailBadConfigTouch => '連線失敗：訂閱的設定有問題，先更新訂閱，還不行就聯絡服務商';

  @override
  String daysUnit(int days) {
    return '天';
  }

  @override
  String get neverExpires => '長期';

  @override
  String get noExpiryDate => '沒有到期日';

  @override
  String get unlimitedData => '不限';

  @override
  String get noDataCap => '流量不限量';

  @override
  String get expiredWord => '已到期';

  @override
  String get todayWord => '今天';

  @override
  String get expiresToday => '今天到期';

  @override
  String get noUsageInfo => '這個訂閱沒有提供流量和到期資訊';

  @override
  String get willUse => '連線後使用';

  @override
  String get directNoProxy => '直連，不經過節點';

  @override
  String get directNodesHint => '切換到規則或全域後，在這裡選節點';

  @override
  String get noSubscriptionsYet => '還沒有訂閱';

  @override
  String get firstRunHint => '新增一個訂閱以後就能連線。訂閱連結由你的服務商提供。';

  @override
  String shortcutHint(String keys) {
    return '快速鍵 $keys';
  }

  @override
  String get subscriptionAddedNext => '訂閱已新增，現在可以連線了';

  @override
  String get nodesNeedSubscription => '這裡會列出訂閱裡的節點';

  @override
  String get nodesNeedSubscriptionTip => '新增訂閱以後，在這裡挑節點、測延遲。';

  @override
  String get nodesNotConnectedNote => '還沒有連線。連線後才能換節點和測延遲。';

  @override
  String get nodesSection => '節點';

  @override
  String get addOneToConnect => '貼上服務商給你的訂閱連結，就能連線';

  @override
  String get connectToSeeProxies => '連線後才能看到節點';

  @override
  String get tapPowerHint => '按右下角的電源鍵連線';

  @override
  String get latencyTimeout => '逾時';

  @override
  String get nodeTimedOutTap => '目前節點測速逾時，點這裡換節點';

  @override
  String get nodeTimedOutPickBelow => '測速逾時，在下面換節點';

  @override
  String get activeTag => '目前';

  @override
  String get moreActions => '更多操作';

  @override
  String remainingOf(String total) {
    return '剩餘流量，共 $total';
  }

  @override
  String allDataUsed(String total) {
    return '流量已用完，共 $total';
  }

  @override
  String expiresOn(String date) {
    return '$date 到期';
  }

  @override
  String proxyGroupNamed(String name, int count) {
    return '$name · $count 項';
  }

  @override
  String proxyGroupCount(int count) {
    return '代理組 · 共 $count 項';
  }

  @override
  String get updateAll => '更新全部';

  @override
  String get columnName => '名稱';

  @override
  String get columnTrafficLeft => '剩餘流量';

  @override
  String get columnExpiry => '到期';

  @override
  String get columnUpdated => '上次更新';

  @override
  String nodeTotal(String count) {
    return '$count 個節點';
  }

  @override
  String nodeTotalAndUpdated(String count, String time) {
    return '$count 個節點 · $time 更新';
  }

  @override
  String todayAt(String time) {
    return '今天 $time';
  }

  @override
  String proxiesAndUpdated(String count, String time) {
    return '$count 個節點 · 上次更新 $time';
  }

  @override
  String get save => '儲存';

  @override
  String get syncFailed => '更新失敗';

  @override
  String selectedNodeGone(String node) {
    return '節點「$node」不在更新後的訂閱裡，已換成別的節點';
  }

  @override
  String get configFileMissing => '讀不到設定檔，更新後可用';

  @override
  String get homeSubSyncFailed => '訂閱上次更新失敗';

  @override
  String homeSubSyncFailedBecause(String reason) {
    return '訂閱上次更新失敗：$reason';
  }

  @override
  String syncFailedBecause(String reason) {
    return '更新失敗：$reason';
  }

  @override
  String get syncFailureUnreachable => '連不上伺服器';

  @override
  String get syncFailureTimeout => '逾時';

  @override
  String get syncFailureLinkInvalid => '連結失效';

  @override
  String get syncFailureServerError => '伺服器出錯';

  @override
  String get syncFailureTooManyRequests => '請求太頻繁';

  @override
  String get syncFailureCertificate => '憑證問題';

  @override
  String get syncFailureNotSubscription => '內容不是訂閱';

  @override
  String get syncFailureOther => '原因不明';

  @override
  String get retry => '重試';

  @override
  String get syncActionEdit => '編輯';

  @override
  String get saveFailed => '儲存失敗';

  @override
  String saveFailedBecause(String reason) {
    return '儲存失敗：$reason';
  }

  @override
  String saveFailedBecauseAskProvider(String reason) {
    return '儲存失敗：$reason，請聯絡服務商';
  }

  @override
  String saveFailedCertificate(String device) {
    String _temp0 = intl.Intl.selectLogic(device, {
      'phone': '手機',
      'other': '裝置',
    });
    return '憑證問題：先核對$_temp0的日期和時間。服務商說可以不驗證憑證，才開啟下面的「允許不安全連線」';
  }

  @override
  String get saveFailedTimeout => '伺服器沒有回應，檢查網路後再試';

  @override
  String get saveFailedUnreachable => '無法連線到伺服器，檢查網路後再試';

  @override
  String get saveFailedNoNodes => '回傳的內容裡讀不出節點，核對連結和方案期限';

  @override
  String get saveFailedNotFound => '連結找不到（404），到服務商那裡重新複製';

  @override
  String get saveFailedGone => '連結已失效（410），到服務商那裡重新複製';

  @override
  String saveFailedAccessDenied(int code) {
    return '連結被拒絕存取（$code），到服務商那裡重新複製';
  }

  @override
  String get saveFailedTooManyRequests => '請求太頻繁（429），過幾分鐘再試';

  @override
  String saveFailedHttpStatus(int code) {
    return '連結回傳 $code，到服務商那裡重新複製';
  }

  @override
  String saveFailedServerError(int code) {
    return '伺服器出錯（$code），過幾分鐘再試';
  }

  @override
  String get saveFailedNodeLink => '這是單一節點連結，請填服務商提供的訂閱連結';

  @override
  String get syncFailureNodeLink => '單一節點連結，不是訂閱連結';

  @override
  String get syncFailureFileUnreadable => '檔案讀不了';

  @override
  String get syncFailureNoUsableNodes => '訂閱裡沒有能用的節點';

  @override
  String syncFailureNodeRejected(String name) {
    return '節點 $name 設定有錯或不支援';
  }

  @override
  String syncFailureNodesRejected(String names) {
    return '節點 $names 設定有錯或不支援';
  }

  @override
  String get syncFailureNodesRejectedUnnamed => '部分節點設定有錯';

  @override
  String syncFailureNodesRejectedMore(String names, int count) {
    return '節點 $names 等 $count 個設定有錯或不支援';
  }

  @override
  String get syncFailureConfigRejected => '訂閱的設定有錯';

  @override
  String get syncFailureSelectedNodeRejected => '選取的節點設定有錯，原來的內容還在。換一個節點後再更新';

  @override
  String syncFailureSelectedNodeRejectedIn(String group) {
    return '代理群組「$group」選取的節點設定有錯，原來的內容還在。換一個節點後再更新';
  }

  @override
  String get nodeNameSeparator => '、';

  @override
  String skippedNodesRow(int count) {
    return '跳過 $count 個設定有錯或不支援的節點';
  }

  @override
  String get skippedNodesView => '查看';

  @override
  String get skippedNodesTitle => '跳過的節點';

  @override
  String get skippedNodesNote =>
      '這些節點的設定有錯，或者核心不支援，和節點能不能連上無關。其餘節點照常可用。訂閱裡的設定改好以後，更新或重新匯入就會恢復。原因是匯入檢查給出的原文。';

  @override
  String get a11ySyncAllDone => '全部訂閱已更新';

  @override
  String a11ySyncAllFailed(int count) {
    return '$count 個訂閱更新失敗';
  }

  @override
  String get paste => '貼上';

  @override
  String get clipboardEmpty => '剪貼簿裡沒有內容';

  @override
  String get clipboardHasProblem => '剪貼簿裡是剛複製的問題，請先複製訂閱連結';

  @override
  String get unsupportedSubscriptionFile => '只能選 json、yaml、yml、txt 檔案';

  @override
  String get addedTapPower => '已新增，按右下角的電源鍵連線';

  @override
  String get subscriptionAdded => '已新增';

  @override
  String get scanHint => '對準訂閱的 QR Code';

  @override
  String get cameraNotAllowed => '沒有相機權限，掃不了二維碼';

  @override
  String get cameraFailed => '打不開相機，可以改用貼上';

  @override
  String get autoGroupHint => '這個分組自動選節點，不能手動選';

  @override
  String get splitOffDesc => '所有應用程式都經過代理';

  @override
  String get searchApps => '搜尋應用程式';

  @override
  String get savedReconnect => '已儲存，重新連線後生效';

  @override
  String get noMatchingApps => '沒有找到應用程式';

  @override
  String get appsLoadFailed => '讀不到應用程式列表';

  @override
  String get a11yLoadingApps => '正在讀取應用程式列表';

  @override
  String get ruleTargetProxy => '代理';

  @override
  String get add => '新增';

  @override
  String andMore(String first, int count) {
    return '$first 等 $count 個';
  }

  @override
  String builtInRulesCount(int count) {
    return '訂閱自帶的規則 · $count 條';
  }

  @override
  String appDefaultRules(int count) {
    return 'App 預設規則 · $count 條';
  }

  @override
  String get appDefaultRulesNote => '沒有使用訂閱自帶的規則，需要的在上面新增。';

  @override
  String ruleGroupDefault(String group) {
    return '預設（$group）';
  }

  @override
  String ruleGroupMissing(String group) {
    return '訂閱裡沒有「$group」這個群組了，先走預設代理';
  }

  @override
  String get pauseLogs => '暫停';

  @override
  String get noLogsYet => '還沒有日誌';

  @override
  String get connectToSeeLogs => '連線後才有日誌';

  @override
  String get rulesPendingReconnect => '有變更，重新連線後生效';

  @override
  String get reconnect => '重新連線';

  @override
  String rulesApplyFailed(String reason) {
    return '附加規則沒有生效：$reason';
  }

  @override
  String get speedTestShort => '測速';

  @override
  String get viewMode => '檢視';

  @override
  String get viewList => '單列';

  @override
  String get viewGrid => '雙列';

  @override
  String moreValues(int count) {
    return '還有 $count 個';
  }

  @override
  String a11yExitIp(String ip) {
    return '出口 IP $ip';
  }

  @override
  String get a11yExitIpLoading => '出口 IP，正在取得';

  @override
  String get a11yExitIpFailed => '出口 IP 未取得';

  @override
  String get a11yExitIpUnknown => '出口 IP 未知';

  @override
  String get a11yExitIpHidden => '出口 IP 已隱藏';

  @override
  String get a11yExitIpShown => '出口 IP 已顯示';

  @override
  String a11ySpeed(String up, String down) {
    return '上傳每秒 $up，下載每秒 $down';
  }

  @override
  String a11yTrafficRemaining(String amount, String total) {
    return '剩餘流量 $amount，共 $total';
  }

  @override
  String a11yExpiresInDays(String days, String date) {
    return '還有 $days 天，$date 到期';
  }

  @override
  String get a11ySyncing => '正在更新訂閱';

  @override
  String get a11ySyncDone => '訂閱已更新';

  @override
  String a11yLatencyMs(String ms) {
    return '延遲 $ms 毫秒';
  }

  @override
  String get a11yNotTested => '未測速';

  @override
  String get a11yLatencyTesting => '正在測速';

  @override
  String a11yVia(String node) {
    return '目前使用 $node';
  }

  @override
  String a11yOutboundMode(String mode) {
    return '出站模式 $mode';
  }

  @override
  String get a11yOpenSubscriptionSite => '開啟訂閱主頁';

  @override
  String openSubscriptionSiteAt(String host) {
    return '開啟訂閱主頁（$host）';
  }

  @override
  String get a11yCopyRawReason => '複製錯誤原文';

  @override
  String get syncAllSubscriptions => '更新全部訂閱';

  @override
  String get a11ySaving => '正在儲存';

  @override
  String get a11yDisconnecting => '正在中斷連線';

  @override
  String a11yMoreActionsFor(String name) {
    return '$name，更多操作';
  }

  @override
  String a11yRuleTarget(String target) {
    return '去向 $target';
  }

  @override
  String get resumeLogs => '繼續';

  @override
  String get clearLogs => '清空日誌';

  @override
  String get savedMark => '已儲存';

  @override
  String get ruleLabelIpIsPrivate => '區域網路位址';

  @override
  String get ruleLabelProcessName => '程序名稱';

  @override
  String get ruleLabelRuleSet => '規則集';

  @override
  String get yes => '是';

  @override
  String get no => '否';

  @override
  String connectFailedWith(String reason) {
    return '連線失敗：$reason';
  }

  @override
  String get selectAllShown => '全選';

  @override
  String get clearSelection => '清空';

  @override
  String get startProxyFirst => '請先啟動代理服務';

  @override
  String get connectFirst => '連線後才能使用';

  @override
  String get exitIpShort => '出口 IP';

  @override
  String detectedServiceStatus(String status) {
    return '偵測狀態：$status';
  }

  @override
  String get a11ySeparator => '，';

  @override
  String get syncActionCertificate => '憑證設定';

  @override
  String get notALinkHint => '這不像訂閱連結';

  @override
  String get linkNeedsScheme => '這不像訂閱連結，要以 http:// 或 https:// 開頭';

  @override
  String get viewHelp => '查看解決辦法';

  @override
  String get opensInBrowser => '用瀏覽器開啟';

  @override
  String get copyProblem => '複製問題';

  @override
  String get problemCopied => '已複製，可以貼上去問 AI';

  @override
  String get syncActionCertificateShort => '憑證設定';

  @override
  String tvOpenForHelp(String address) {
    return '或開啟 $address';
  }

  @override
  String tvImportCertificateFailed(String host) {
    return '$host 的憑證沒有通過校驗。先核對電視的日期和時間，再重試；仍不行請聯絡服務商';
  }

  @override
  String get tvScanForHelp => '用手機掃碼，查看解決辦法';

  @override
  String get discardChangesTitle => '放棄修改？';

  @override
  String get discardChangesMessage => '尚未儲存的修改會遺失。';

  @override
  String get discardAddTitle => '放棄新增？';

  @override
  String get discardAddMessage => '填寫的內容會遺失。';

  @override
  String get keepEditing => '繼續編輯';

  @override
  String get discard => '放棄';

  @override
  String get whitelistNoneSelected => '還沒有選應用程式：現在所有應用程式都走代理';

  @override
  String get appearanceAndLanguage => '外觀與語言';

  @override
  String switchSubscriptionTitle(String name) {
    return '切換到「$name」？';
  }

  @override
  String get switchSubscriptionTitleNoName => '切換訂閱？';

  @override
  String get switchSubscriptionMessage => '目前連線會中斷，再用新的訂閱連上。';

  @override
  String get switchAction => '切換';

  @override
  String get allowInsecureOnNote => '已開啟：所有訂閱下載時不校驗憑證';

  @override
  String get saved => '已儲存';

  @override
  String logLevelGloss(String level) {
    String _temp0 = intl.Intl.selectLogic(level, {
      'off': '關閉',
      'trace': '追蹤',
      'debug': '偵錯',
      'info': '資訊',
      'warn': '警告',
      'error': '錯誤',
      'fatal': '致命',
      'panic': '崩潰',
      'other': '',
    });
    return '$_temp0';
  }

  @override
  String get testGroupLatency => '測試本組延遲';

  @override
  String get switchToListView => '切換為列表';

  @override
  String get switchToGridView => '切換為網格';

  @override
  String get importSubscription => '匯入';

  @override
  String get applyAppendRules => '套用規則';

  @override
  String get selectAll => '全選';

  @override
  String get deselectAll => '取消全選';

  @override
  String get filterLogLevel => '篩選日誌級別';

  @override
  String get noProxies => '尚無節點';

  @override
  String get noProxiesTip => '匯入訂閱後，節點會顯示在這裡。';

  @override
  String get vpnPermissionDenied => '沒有 VPN 權限，無法連線。請再點一次連線，並在系統彈窗裡選擇允許。';

  @override
  String get errSubscriptionTimeout => '連線訂閱伺服器逾時，請檢查網路後重試';

  @override
  String get errSubscriptionReceiveTimeout => '訂閱伺服器長時間沒有回應，請稍後重試';

  @override
  String get errSubscriptionNetworkUnreachable => '無法連線訂閱伺服器，請檢查網路或訂閱位址';

  @override
  String get errSubscriptionDownloadFailed => '訂閱下載失敗，請稍後重試';

  @override
  String errSubscriptionHttpStatus(int statusCode) {
    return '訂閱下載失敗（HTTP $statusCode），請檢查訂閱連結是否有效';
  }

  @override
  String get splitTunnelingSaved => '已儲存。已連線時，中斷再連線後生效。';

  @override
  String get splitTunnelingOffDesc => '所有應用程式都透過代理存取網路';

  @override
  String get noLogs => '尚無日誌';

  @override
  String get rulesSelect => '多選';

  @override
  String get rulesSelectDone => '完成';

  @override
  String rulesSelectedCount(int count) {
    return '已選 $count 條';
  }

  @override
  String confirmDeleteRules(int count) {
    return '確認刪除這 $count 條規則嗎？';
  }

  @override
  String get actionConnect => '連線';

  @override
  String get actionDisconnect => '中斷連線';

  @override
  String get actionCancelConnect => '取消連線';

  @override
  String get searchProxies => '搜尋節點';

  @override
  String get noMatchingProxies => '沒有符合的節點';

  @override
  String get copy => '複製';

  @override
  String get copied => '已複製';

  @override
  String get copyLink => '複製連結';

  @override
  String get copyAll => '複製全部';

  @override
  String get searchLogs => '搜尋日誌';

  @override
  String get keyboardShortcuts => '鍵盤快速鍵';

  @override
  String get shortcutToggle => '連線或中斷連線';

  @override
  String get shortcutBack => '返回上一頁';

  @override
  String get noMatchingLogs => '沒有符合的日誌';

  @override
  String get viewLogs => '查看日誌';

  @override
  String get copyName => '複製名稱';

  @override
  String get copyAddress => '複製位址';

  @override
  String get viewMulti => '多列';

  @override
  String get shortcutSearch => '搜尋節點或日誌';

  @override
  String get modeRuleHint => '按規則決定每個連線走哪裡';

  @override
  String get modeGlobalHint => '全部連線都走代理';

  @override
  String get modeDirectHint => '全部連線都不走代理';

  @override
  String get allGroups => '全部代理組';

  @override
  String get quickSwitch => '快速切換';

  @override
  String quickSwitchShown(int shown, int count) {
    return '顯示 $shown 個，共 $count 個';
  }

  @override
  String quickSwitchUntested(int count) {
    return '測速後列出最快的 8 個 · 共 $count 個';
  }

  @override
  String quickSwitchTotal(int count) {
    return '共 $count 個節點';
  }

  @override
  String get allNodes => '全部節點';

  @override
  String sessionDuration(String duration) {
    return '本次 $duration';
  }

  @override
  String sessionMinutes(int minutes) {
    return '$minutes 分鐘';
  }

  @override
  String sessionHours(int hours, int minutes) {
    return '$hours 小時 $minutes 分鐘';
  }

  @override
  String get sessionUnderMinute => '不到 1 分鐘';

  @override
  String get colName => '名稱';

  @override
  String get colType => '類型';

  @override
  String get colLatency => '延遲';

  @override
  String secondsAgo(int count) {
    return '$count 秒前';
  }

  @override
  String get groupManual => '手動選擇';

  @override
  String get groupAuto => '自動選擇';

  @override
  String nodesCount(int count) {
    return '節點 · $count 個';
  }

  @override
  String viewGroupNodes(String name) {
    return '查看 $name 裡的節點';
  }

  @override
  String viaAuto(String name) {
    return '經 $name 自動選擇';
  }

  @override
  String viaGroup(String name) {
    return '經 $name';
  }

  @override
  String get windowMinimize => '最小化';

  @override
  String get windowMaximize => '最大化';

  @override
  String get windowRestore => '還原';

  @override
  String get windowClose => '關閉';

  @override
  String get nodeInUse => '正在使用';

  @override
  String remainingShort(String amount) {
    return '剩餘 $amount';
  }

  @override
  String expiresInDays(int days) {
    return '$days 天後到期';
  }

  @override
  String get dataUsedUp => '流量已用完';

  @override
  String get tvPressToConnect => '按確認鍵連線';

  @override
  String get tvPressToDisconnect => '按確認鍵中斷連線';

  @override
  String get tvPressToRetry => '按確認鍵重試';

  @override
  String get tvPressToRetryAllowVpn => '按確認鍵，在系統提示裡選「確定」';

  @override
  String get tvAddByPhone => '用手機掃碼新增';

  @override
  String get tvConnectToSwitchNode => '連線後才能換節點';

  @override
  String get tvSubUpdate => '更新';

  @override
  String get tvSubUpdating => '更新中';

  @override
  String get tvLogFilterNote => '關掉的級別不顯示也不再收，重新勾選後關掉前的行回來；按返回鍵關閉';

  @override
  String get tvLogLevel => '日誌級別';

  @override
  String get tvImportStep1 => '用手機相機掃右邊的二維碼';

  @override
  String get tvImportStep2 => '在手機開啟的頁面裡貼上訂閱連結，點「发送到 TV」';

  @override
  String get tvImportStep3 => '電視收到後自動匯入';

  @override
  String get tvImportManual => '掃不了碼時，在手機瀏覽器裡開啟';

  @override
  String tvImportWaitingFor(String time) {
    return '等待手機提交 · $time 後失效';
  }

  @override
  String get tvImportPreparing => '正在準備…';

  @override
  String get tvImportImportingNote => '正在下載訂閱，一般幾秒鐘。可以按返回鍵離開，匯入會在背景做完。';

  @override
  String tvImportAutoBack(int seconds) {
    return '$seconds 秒後自動回到上一頁';
  }

  @override
  String get tvImportDone => '完成';

  @override
  String get tvImportImportedToast => '訂閱已匯入';

  @override
  String tvImportFailedBecause(String reason) {
    return '匯入失敗：$reason';
  }

  @override
  String tvImportReasonAskProvider(String reason) {
    return '$reason，請聯絡服務商';
  }

  @override
  String get tvNotificationDeniedTip => '沒有通知權限：看不到代理的狀態通知。下次連線時會再問一次。';

  @override
  String get tvNotificationOffTip =>
      '通知權限已關閉：在電視的系統設定 >「應用程式」裡找到 Clash Sing，開啟通知。';

  @override
  String get tvLocalNetworkTip =>
      '沒有本機網路權限：開著 VPN 時，連不上路由器、NAS 等區域網路裝置。在電視的系統設定 >「應用程式」裡找到 Clash Sing，允許「鄰近裝置」。';

  @override
  String get tvWebImportLocalNetworkTip =>
      '沒有本機網路權限：手機可能打不開電視上的匯入頁。在電視的系統設定 >「應用程式」裡找到 Clash Sing，允許「鄰近裝置」。';

  @override
  String get tvUpdateScanTip => '用手機掃右邊的二維碼，開啟下載頁';

  @override
  String get tvUpdateGotIt => '知道了';

  @override
  String get settingsConnection => '連線';

  @override
  String get settingsSubscriptionDefaults => '訂閱的預設值（單一訂閱可以另設）';

  @override
  String get proxyModeTunNote => '接管整台電腦的流量';

  @override
  String get proxyModeSystemProxyNote => '只管瀏覽器等遵守系統設定的程式';

  @override
  String get systemProxyPortInvalid => '填 1024 到 65535 之間的數';

  @override
  String get allowInsecure => '允許不安全連線';

  @override
  String get allowInsecureNote => '下載訂閱時不校驗 HTTPS 憑證。只在站點憑證異常時臨時開啟';

  @override
  String get officialSite => '官網';

  @override
  String get helpDocs => '使用說明';

  @override
  String get shortcutPages => '換頁';

  @override
  String get shortcutActions => '操作';

  @override
  String get userAgentNote => '下載訂閱時用它說明自己是哪種用戶端';

  @override
  String get testUrlNote => '測節點延遲時存取的網址';

  @override
  String get testUrlInvalid => '要以 http:// 或 https:// 開頭';

  @override
  String get appendRulesOrderNote => '排在訂閱自帶規則前面，先匹配的先生效';

  @override
  String labeledValue(String label, String value) {
    return '$label $value';
  }

  @override
  String get shortcutContextMenu => '打開選單';

  @override
  String get logsPausedEmpty => '已暫停接收日誌，點右上角的「繼續」接著收';

  @override
  String get logsPausedNote => '已暫停接收';

  @override
  String get followDefault => '跟隨預設值';

  @override
  String followDefaultWith(String value) {
    return '跟隨預設值（$value）';
  }
}
