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
  String get homepage => '主页';

  @override
  String get subscriptions => '订阅';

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
  String get subscriptionUpdating => '正在更新订阅…';

  @override
  String get scanQRCode => '扫描二维码';

  @override
  String get selectFile => '选择文件';

  @override
  String get newSubscription => '新订阅';

  @override
  String get addSubscriptionLinkHint => 'http(s):// 或 file://';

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
  String confirmDeleteMsg(String profileName) {
    return '确定要删除订阅 \"$profileName\" 吗？此操作不可撤销。';
  }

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
  String get logLevel => '日志等级';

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
  String get pleaseInputRule => '请输入规则';

  @override
  String get ruleFormatError => '规则格式错误';

  @override
  String get applyAppendRulesToast => '附加规则已生效。';

  @override
  String get confirmDeleteRule => '确认删除已选规则吗？';

  @override
  String get ruleLabelDomain => '域名';

  @override
  String get ruleDescDomain => '匹配完整域名。';

  @override
  String get ruleLabelDomainSuffix => '域名后缀';

  @override
  String get ruleDescDomainSuffix => '匹配域名后缀。';

  @override
  String get ruleLabelDomainKeyword => '域名关键字';

  @override
  String get ruleDescDomainKeyword => '匹配域名关键字。';

  @override
  String get ruleLabelDomainRegex => '域名正则表达式';

  @override
  String get ruleDescDomainRegex => '匹配域名正则表达式。';

  @override
  String get ruleLabelPackageName => '包名';

  @override
  String get ruleDescPackageName => '匹配 Android 应用包名。';

  @override
  String get ruleLabelIpCidr => 'IP 地址 / CIDR 网段';

  @override
  String get ruleDescIpCidr => '匹配目标 IP 地址或 CIDR 网段。';

  @override
  String get ruleLabelSourceIpCidr => '源 IP 地址 / CIDR 网段';

  @override
  String get ruleDescSourceIpCidr => '匹配源 IP 地址或 CIDR 网段。';

  @override
  String get ruleLabelPort => '端口';

  @override
  String get ruleDescPort => '匹配端口号。';

  @override
  String get ruleLabelPortRange => '端口范围';

  @override
  String get ruleDescPortRange => '匹配端口范围。';

  @override
  String get ruleLabelSourcePort => '源端口';

  @override
  String get ruleDescSourcePort => '匹配源端口号。';

  @override
  String get ruleLabelSourcePortRange => '源端口范围';

  @override
  String get ruleDescSourcePortRange => '匹配源端口范围。';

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
  String get disconnecting => '断开连接';

  @override
  String get pleaseWait => '请稍候...';

  @override
  String get selectedProxy => '当前节点';

  @override
  String get allProxies => '全部节点';

  @override
  String get proxyGroup => '代理组';

  @override
  String get proxyManagement => '节点管理';

  @override
  String get expandAll => '全部展开';

  @override
  String get collapseAll => '全部折叠';

  @override
  String get subscriptionManagement => '订阅管理';

  @override
  String get proxyLogs => '代理日志';

  @override
  String get defaultValue => '默认';

  @override
  String get noSubscriptions => '暂无订阅';

  @override
  String get importSubscriptionTip => '点击导入订阅以开始使用';

  @override
  String get serviceNotInstalledTitle => '未检测到系统服务';

  @override
  String get serviceNotInstalledMessage => '代理功能依赖的 clash_sing_service 尚未安装。';

  @override
  String get desktopSection => '桌面';

  @override
  String get minimizeToTrayTitle => '关闭时最小化到托盘';

  @override
  String get minimizeToTraySubtitle => '关闭窗口时隐藏到系统托盘,后台继续运行';

  @override
  String get allowInsecureTitle => '允许不安全连接（全局默认）';

  @override
  String get allowInsecureSubtitle =>
      '下载订阅时跳过 HTTPS 证书校验。仅当订阅站点证书异常时临时开启,存在被窃听风险';

  @override
  String errCertVerifyFailed(String host) {
    return '$host 的证书校验失败:站点证书链可能不完整或不受信任。若确认可信,可在 设置 → 进阶配置 中开启「允许不安全连接」';
  }

  @override
  String get launchAtLoginTitle => '开机自启';

  @override
  String get launchAtLoginSubtitle => '登录 Windows 时自动启动本应用';

  @override
  String get keepProxyOnExitTitle => '退出程序时保持代理开启';

  @override
  String get keepProxyOnExitSubtitle => '开启后，退出应用时代理继续在后台运行；默认关闭，退出时会一并停止代理';

  @override
  String get trayShowWindow => '显示主窗口';

  @override
  String get trayExit => '退出';

  @override
  String get optionalInput => '（选填）';

  @override
  String get proxyMode => '代理模式';

  @override
  String get proxyModeTun => 'Tun 模式';

  @override
  String get proxyModeSystemProxy => '系统代理';

  @override
  String get systemProxyPort => '系统代理端口';

  @override
  String get systemProxyModeTip =>
      '系统代理仅覆盖遵守系统代理设置的应用（如浏览器），命令行工具/UWP 应用可能不走代理。';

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
  String get webImport => 'Web 导入';

  @override
  String get webImportTip => '用手机相机扫描下方二维码，或在浏览器打开以下地址，粘贴订阅链接发送到 TV';

  @override
  String get webImportWaiting => '等待手机提交…';

  @override
  String get webImportSuccess => '导入成功';

  @override
  String get webImportFailed => '导入失败';

  @override
  String get webImportTimeout => '等待超时，请重试';

  @override
  String get setAsCurrent => '设为当前订阅';

  @override
  String get syncSubscription => '更新订阅';

  @override
  String get deleteSubscription => '删除订阅';

  @override
  String get clashMode => 'Clash 模式';

  @override
  String get port => '端口';

  @override
  String get helperUpdateDialogTitle => '发现服务组件新版本';

  @override
  String get helperUpdateDialogMessage =>
      'Clash Sing 服务需要重启后才能应用新版本，期间将短暂请求管理员权限。';

  @override
  String get helperUpdateRestartNow => '立即重启';

  @override
  String get helperUpdateSkip => '本次跳过';

  @override
  String get helperUpdateRestarting => '正在重启服务，请稍候…';

  @override
  String get serviceRestoreDialogTitle => '系统服务未运行';

  @override
  String get serviceRestoreDialogMessage =>
      'Clash Sing 系统服务已被停止，需要先启动才能连接，期间将短暂请求管理员权限。';

  @override
  String get serviceRestoreStartNow => '启动服务';

  @override
  String get serviceRestoreCancel => '取消';

  @override
  String get serviceRestoreStarting => '正在启动服务，请稍候…';

  @override
  String get on => '开启';

  @override
  String get followGlobalDefault => '跟随全局';

  @override
  String get skipCertificateCheck => '跳过证书校验';

  @override
  String get subscriptionPersonalizationTitle => '个性化设置';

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
  String get testLatency => '测试延迟';

  @override
  String get testGroupLatency => '测试本组延迟';

  @override
  String get refreshIp => '刷新 IP 信息';

  @override
  String get switchToListView => '切换为列表';

  @override
  String get switchToGridView => '切换为网格';

  @override
  String get syncAllSubscriptions => '更新全部订阅';

  @override
  String get save => '保存';

  @override
  String get importSubscription => '导入';

  @override
  String get applyAppendRules => '应用规则';

  @override
  String get selectAll => '全选';

  @override
  String get deselectAll => '取消全选';

  @override
  String get clearLogs => '清空日志';

  @override
  String get pauseLogs => '暂停';

  @override
  String get resumeLogs => '继续';

  @override
  String get filterLogLevel => '筛选日志等级';

  @override
  String get paste => '粘贴';

  @override
  String get ipFetchFailed => 'IP 地址获取失败';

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
  String get startProxyFirst => '请先启动代理服务';

  @override
  String get unsupportedSubscriptionFile => '只能选 json、yaml、yml、txt 文件';
}

/// The translations for Chinese, using the Han script (`zh_Hant`).
class SZhHant extends SZh {
  SZhHant() : super('zh_Hant');

  @override
  String get appTitle => 'Clash Sing';

  @override
  String get homepage => '首頁';

  @override
  String get subscriptions => '訂閱';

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
  String get subscriptionLinkError => '訂閱連結錯誤';

  @override
  String get minutes => '分鐘';

  @override
  String get updateIntervalError => '至少 15 分鐘';

  @override
  String get disabled => '已停用';

  @override
  String get subscriptionUpdating => '正在更新訂閱…';

  @override
  String get scanQRCode => '掃描二維碼';

  @override
  String get selectFile => '選取檔案';

  @override
  String get newSubscription => '新訂閱';

  @override
  String get addSubscriptionLinkHint => 'http(s):// 或 file://';

  @override
  String get requestNotificationPermissionError => '請求通知權限時發生錯誤。';

  @override
  String get deniedNotificationPermissionTip => '為確保代理服務正常運作，我們需要您的通知權限。';

  @override
  String get permanentlyDeniedNotificationPermissionTip =>
      '通知權限已被永久拒絕。您需要前往手機的：\n「設定」>「應用程式」>「ClashSing」>「權限」中手動啟用通知，以便代理服務正常運作。';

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
  String confirmDeleteMsg(String profileName) {
    return '確定要刪除訂閱 \"$profileName\" 嗎？此操作不可撤銷。';
  }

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
  String get logLevel => '日誌等級';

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
  String get pleaseInputRule => '請輸入規則';

  @override
  String get ruleFormatError => '規則格式錯誤';

  @override
  String get applyAppendRulesToast => '附加規則已生效。';

  @override
  String get confirmDeleteRule => '確認刪除已選規則嗎？';

  @override
  String get ruleLabelDomain => '域名';

  @override
  String get ruleDescDomain => '匹配完整域名。';

  @override
  String get ruleLabelDomainSuffix => '域名後綴';

  @override
  String get ruleDescDomainSuffix => '匹配域名後綴。';

  @override
  String get ruleLabelDomainKeyword => '域名關鍵字';

  @override
  String get ruleDescDomainKeyword => '匹配域名關鍵字。';

  @override
  String get ruleLabelDomainRegex => '域名正規表達式';

  @override
  String get ruleDescDomainRegex => '匹配域名正規表達式。';

  @override
  String get ruleLabelPackageName => '報名';

  @override
  String get ruleDescPackageName => '匹配 Android 應用程式報名。';

  @override
  String get ruleLabelIpCidr => 'IP 位址 / CIDR 網段';

  @override
  String get ruleDescIpCidr => '匹配目標 IP 位址或 CIDR 網段。';

  @override
  String get ruleLabelSourceIpCidr => '來源 IP 位址 / CIDR 網段';

  @override
  String get ruleDescSourceIpCidr => '匹配來源 IP 位址或 CIDR 網段。';

  @override
  String get ruleLabelPort => '連接埠';

  @override
  String get ruleDescPort => '匹配連接埠。';

  @override
  String get ruleLabelPortRange => '連接埠範圍';

  @override
  String get ruleDescPortRange => '匹配連接埠範圍。';

  @override
  String get ruleLabelSourcePort => '來源連接埠';

  @override
  String get ruleDescSourcePort => '匹配來源連接埠號。';

  @override
  String get ruleLabelSourcePortRange => '來源連接埠範圍';

  @override
  String get ruleDescSourcePortRange => '匹配來源連接埠範圍。';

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
  String get disconnecting => '中斷連線';

  @override
  String get pleaseWait => '請稍候...';

  @override
  String get selectedProxy => '目前節點';

  @override
  String get allProxies => '全部節點';

  @override
  String get proxyGroup => '代理群組';

  @override
  String get proxyManagement => '節點管理';

  @override
  String get expandAll => '全部展開';

  @override
  String get collapseAll => '全部摺疊';

  @override
  String get subscriptionManagement => '訂閱管理';

  @override
  String get proxyLogs => '代理日誌';

  @override
  String get defaultValue => '預設';

  @override
  String get noSubscriptions => '暫無訂閱';

  @override
  String get importSubscriptionTip => '點擊匯入訂閱以開始使用';

  @override
  String get serviceNotInstalledTitle => '未偵測到系統服務';

  @override
  String get serviceNotInstalledMessage => '代理功能依賴的 clash_sing_service 尚未安裝。';

  @override
  String get desktopSection => '桌面';

  @override
  String get minimizeToTrayTitle => '關閉時最小化到系統匣';

  @override
  String get minimizeToTraySubtitle => '關閉視窗時隱藏到系統匣,背景繼續執行';

  @override
  String get allowInsecureTitle => '允許不安全連線（全域預設）';

  @override
  String get allowInsecureSubtitle =>
      '下載訂閱時跳過 HTTPS 憑證校驗。僅當訂閱站點憑證異常時臨時開啟,存在被竊聽風險';

  @override
  String errCertVerifyFailed(String host) {
    return '$host 的憑證校驗失敗:站點憑證鏈可能不完整或不受信任。若確認可信,可在 設定 → 進階配置 中開啟「允許不安全連線」';
  }

  @override
  String get launchAtLoginTitle => '開機自啟';

  @override
  String get launchAtLoginSubtitle => '登入 Windows 時自動啟動本應用';

  @override
  String get keepProxyOnExitTitle => '結束程式時保持代理開啟';

  @override
  String get keepProxyOnExitSubtitle => '開啟後，結束應用程式時代理繼續在背景執行；預設關閉，結束時會一併停止代理';

  @override
  String get trayShowWindow => '顯示主視窗';

  @override
  String get trayExit => '結束';

  @override
  String get optionalInput => '（選填）';

  @override
  String get proxyMode => '代理模式';

  @override
  String get proxyModeTun => 'Tun 模式';

  @override
  String get proxyModeSystemProxy => '系統代理';

  @override
  String get systemProxyPort => '系統代理連接埠';

  @override
  String get systemProxyModeTip =>
      '系統代理僅覆蓋遵守系統代理設定的應用程式（如瀏覽器），命令列工具/UWP 應用程式可能不走代理。';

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
  String get webImport => 'Web 匯入';

  @override
  String get webImportTip => '用手機相機掃描下方二維碼，或在瀏覽器開啟以下位址，貼上訂閱連結傳送到 TV';

  @override
  String get webImportWaiting => '等待手機提交…';

  @override
  String get webImportSuccess => '匯入成功';

  @override
  String get webImportFailed => '匯入失敗';

  @override
  String get webImportTimeout => '等待逾時，請重試';

  @override
  String get setAsCurrent => '設為目前訂閱';

  @override
  String get syncSubscription => '更新訂閱';

  @override
  String get deleteSubscription => '刪除訂閱';

  @override
  String get clashMode => 'Clash 模式';

  @override
  String get port => '連接埠';

  @override
  String get helperUpdateDialogTitle => '發現服務元件新版本';

  @override
  String get helperUpdateDialogMessage =>
      'Clash Sing 服務需要重啟後才能套用新版本，期間將短暫請求管理員權限。';

  @override
  String get helperUpdateRestartNow => '立即重啟';

  @override
  String get helperUpdateSkip => '本次略過';

  @override
  String get helperUpdateRestarting => '正在重啟服務，請稍候…';

  @override
  String get serviceRestoreDialogTitle => '系統服務未運行';

  @override
  String get serviceRestoreDialogMessage =>
      'Clash Sing 系統服務已被停止，需要先啟動才能連線，期間將短暫請求管理員權限。';

  @override
  String get serviceRestoreStartNow => '啟動服務';

  @override
  String get serviceRestoreCancel => '取消';

  @override
  String get serviceRestoreStarting => '正在啟動服務，請稍候…';

  @override
  String get on => '開啟';

  @override
  String get followGlobalDefault => '跟隨全域';

  @override
  String get skipCertificateCheck => '跳過憑證校驗';

  @override
  String get subscriptionPersonalizationTitle => '個人化設定';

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
  String get testLatency => '測試延遲';

  @override
  String get testGroupLatency => '測試本組延遲';

  @override
  String get refreshIp => '重新整理 IP 資訊';

  @override
  String get switchToListView => '切換為列表';

  @override
  String get switchToGridView => '切換為網格';

  @override
  String get syncAllSubscriptions => '更新全部訂閱';

  @override
  String get save => '儲存';

  @override
  String get importSubscription => '匯入';

  @override
  String get applyAppendRules => '套用規則';

  @override
  String get selectAll => '全選';

  @override
  String get deselectAll => '取消全選';

  @override
  String get clearLogs => '清空日誌';

  @override
  String get pauseLogs => '暫停';

  @override
  String get resumeLogs => '繼續';

  @override
  String get filterLogLevel => '篩選日誌等級';

  @override
  String get paste => '貼上';

  @override
  String get ipFetchFailed => 'IP 位址取得失敗';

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
  String get startProxyFirst => '請先啟動代理服務';

  @override
  String get unsupportedSubscriptionFile => '只能選 json、yaml、yml、txt 檔案';
}
