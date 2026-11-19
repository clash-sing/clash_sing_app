// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class SEn extends S {
  SEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'Clash Sing';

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
  String get subscriptionUpdating => 'Updating subscription…';

  @override
  String get scanQRCode => 'Scan QR code';

  @override
  String get selectFile => 'Select file';

  @override
  String get newSubscription => 'New subscription';

  @override
  String get addSubscriptionLinkHint => 'http(s):// or file://';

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
  String get rule => 'Rule';

  @override
  String get direct => 'Direct';

  @override
  String get global => 'Global';

  @override
  String get block => 'Block';

  @override
  String get download => 'Download';

  @override
  String get upload => 'Upload';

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
  String get simplifiedChinese => '简体中文';

  @override
  String get traditionalChinese => '繁體中文';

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
    return 'Are you sure you want to delete \"$profileName\"? This action cannot be undone.';
  }

  @override
  String get cancel => 'Cancel';

  @override
  String get delete => 'Delete';

  @override
  String get serviceNotRunning => 'Service not running';

  @override
  String get advancedConfiguration => 'Advanced configuration';

  @override
  String get globalSettings => 'Global settings';

  @override
  String get logLevel => 'Log level';

  @override
  String get userAgent => 'User-Agent';

  @override
  String get testUrl => 'Test URL';

  @override
  String get outbounds => 'Outbounds';

  @override
  String get appendRules => 'Append rules';

  @override
  String get addRule => 'Add rule';

  @override
  String get pleaseInputRule => 'Please input rule';

  @override
  String get ruleFormatError => 'Rule format error';

  @override
  String get applyAppendRulesToast => 'Append rules applied.';

  @override
  String get confirmDeleteRule => 'Confirm deletion of selected rule?';

  @override
  String get ruleLabelDomain => 'Domain';

  @override
  String get ruleDescDomain => 'Match full domain.';

  @override
  String get ruleLabelDomainSuffix => 'Domain suffix';

  @override
  String get ruleDescDomainSuffix => 'Match domain suffix.';

  @override
  String get ruleLabelDomainKeyword => 'Domain keyword';

  @override
  String get ruleDescDomainKeyword => 'Match domain using keyword.';

  @override
  String get ruleLabelDomainRegex => 'Domain regular expression';

  @override
  String get ruleDescDomainRegex => 'Match domain using regular expression.';

  @override
  String get ruleLabelPackageName => 'Package name';

  @override
  String get ruleDescPackageName => 'Match Android app package name.';

  @override
  String get ruleLabelIpCidr => 'IP Address / CIDR';

  @override
  String get ruleDescIpCidr => 'Match target IP address or CIDR.';

  @override
  String get ruleLabelSourceIpCidr => 'Source IP Address / CIDR';

  @override
  String get ruleDescSourceIpCidr => 'Match source IP address or CIDR.';

  @override
  String get ruleLabelPort => 'Port';

  @override
  String get ruleDescPort => 'Match port.';

  @override
  String get ruleLabelPortRange => 'Port range';

  @override
  String get ruleDescPortRange => 'Match port range.';

  @override
  String get ruleLabelSourcePort => 'Source port';

  @override
  String get ruleDescSourcePort => 'Match source port.';

  @override
  String get ruleLabelSourcePortRange => 'Source port range';

  @override
  String get ruleDescSourcePortRange => 'Match source port range.';

  @override
  String get splitTunneling => 'Split tunneling';

  @override
  String get off => 'Off';

  @override
  String get whitelist => 'Allowlist';

  @override
  String get whitelistDesc => 'Only selected apps use proxy';

  @override
  String get blacklist => 'Blocklist';

  @override
  String get blacklistDesc => 'Selected apps bypass proxy';

  @override
  String get selected => 'Selected';

  @override
  String get activeSubscription => 'Active Subscription';

  @override
  String get proxyCount => 'Proxy Count';

  @override
  String get used => 'Used';

  @override
  String get total => 'Total';

  @override
  String get expiryTime => 'Expiry Time';

  @override
  String get lastUpdated => 'Last Updated';

  @override
  String get tapToConnect => 'Tap to Connect';

  @override
  String get connecting => 'Connecting';

  @override
  String get connected => 'Connected';

  @override
  String get disconnecting => 'Disconnecting';

  @override
  String get pleaseWait => 'Please wait...';

  @override
  String get selectedProxy => 'Selected Proxy';

  @override
  String get allProxies => 'All Proxies';

  @override
  String get proxyGroup => 'Proxy Group';

  @override
  String get proxyManagement => 'Proxy Management';

  @override
  String get expandAll => 'Expand All';

  @override
  String get collapseAll => 'Collapse All';

  @override
  String get subscriptionManagement => 'Subscription Management';

  @override
  String get proxyLogs => 'Proxy Logs';

  @override
  String get defaultValue => 'Default';

  @override
  String get noSubscriptions => 'No Subscriptions';

  @override
  String get importSubscriptionTip =>
      'Tap to import subscription to get started.';

  @override
  String get serviceNotInstalledTitle => 'System service not detected';

  @override
  String get serviceNotInstalledMessage =>
      'The clash_sing_service that the proxy feature depends on is not installed.';

  @override
  String get desktopSection => 'Desktop';

  @override
  String get minimizeToTrayTitle => 'Minimize to tray on close';

  @override
  String get minimizeToTraySubtitle =>
      'Hide to system tray on close; keep running in background';

  @override
  String get allowInsecureTitle =>
      'Allow insecure connections (global default)';

  @override
  String get allowInsecureSubtitle =>
      'Skip HTTPS certificate validation when downloading subscriptions. Enable only temporarily for sites with certificate issues; traffic could be intercepted';

  @override
  String errCertVerifyFailed(String host) {
    return 'Certificate verification failed for $host: the site\'s certificate chain may be incomplete or untrusted. If you trust it, enable \"Allow insecure connections\" in Settings → Advanced.';
  }

  @override
  String get launchAtLoginTitle => 'Launch at Startup';

  @override
  String get launchAtLoginSubtitle =>
      'Launch this app automatically when you sign in to Windows';

  @override
  String get keepProxyOnExitTitle => 'Keep Proxy On When Exiting';

  @override
  String get keepProxyOnExitSubtitle =>
      'When on, the proxy keeps running in the background after you exit; off by default, exiting also stops the proxy';

  @override
  String get trayShowWindow => 'Show main window';

  @override
  String get trayExit => 'Exit';

  @override
  String get optionalInput => '(Optional)';

  @override
  String get proxyMode => 'Proxy Mode';

  @override
  String get proxyModeTun => 'Tun Mode';

  @override
  String get proxyModeSystemProxy => 'System Proxy';

  @override
  String get systemProxyPort => 'System Proxy Port';

  @override
  String get systemProxyModeTip =>
      'System proxy only covers apps that respect system proxy settings (e.g. browsers). CLI tools / UWP apps may bypass it.';

  @override
  String get sortBy => 'Sort';

  @override
  String get sortDefault => 'Default';

  @override
  String get sortByName => 'Name';

  @override
  String get sortByDelay => 'Latency';

  @override
  String get checkUpdate => 'Check for Updates';

  @override
  String get autoCheckUpdateTitle => 'Auto-check for Updates';

  @override
  String get autoCheckUpdateSubtitle =>
      'Check for new versions at startup and get notified when one is available';

  @override
  String get checkingUpdate => 'Checking for updates…';

  @override
  String get updateAvailableTitle => 'Update Available';

  @override
  String updateAvailableMessage(String latest, String current) {
    return 'Latest version $latest, current version $current';
  }

  @override
  String get alreadyLatest => 'You\'re on the latest version';

  @override
  String get checkUpdateFailed =>
      'Failed to check for updates. Please try again later';

  @override
  String get goToDownload => 'Download';

  @override
  String get webImport => 'Web Import';

  @override
  String get webImportTip =>
      'Scan the QR code below with your phone camera, or open the address below in a browser and send the subscription link to the TV';

  @override
  String get webImportWaiting => 'Waiting for phone…';

  @override
  String get webImportSuccess => 'Imported';

  @override
  String get webImportFailed => 'Import failed';

  @override
  String get webImportTimeout => 'Timed out, please retry';

  @override
  String get setAsCurrent => 'Set as current';

  @override
  String get syncSubscription => 'Update subscription';

  @override
  String get deleteSubscription => 'Delete subscription';

  @override
  String get clashMode => 'Clash Mode';

  @override
  String get port => 'Port';

  @override
  String get helperUpdateDialogTitle => 'Service Update Available';

  @override
  String get helperUpdateDialogMessage =>
      'The Clash Sing service needs a restart to apply the new version. Administrator permission will be requested briefly.';

  @override
  String get helperUpdateRestartNow => 'Restart Now';

  @override
  String get helperUpdateSkip => 'Skip for Now';

  @override
  String get helperUpdateRestarting => 'Restarting service, please wait…';

  @override
  String get serviceRestoreDialogTitle => 'Service Not Running';

  @override
  String get serviceRestoreDialogMessage =>
      'The Clash Sing service has been stopped and must be started before connecting. Administrator permission will be requested briefly.';

  @override
  String get serviceRestoreStartNow => 'Start Service';

  @override
  String get serviceRestoreCancel => 'Cancel';

  @override
  String get serviceRestoreStarting => 'Starting service, please wait…';

  @override
  String get on => 'On';

  @override
  String get followGlobalDefault => 'Follow global';

  @override
  String get skipCertificateCheck => 'Skip certificate verification';

  @override
  String get subscriptionPersonalizationTitle => 'Personalization';

  @override
  String get subscriptionAppendRules => 'Append rules for this subscription';

  @override
  String get appendRulesGlobalTitle => 'Global Rules';

  @override
  String get appendRulesProfileTitle => 'Subscription Rules';

  @override
  String get globalSettingsDefaultUserAgent => 'Default User-Agent';

  @override
  String get globalSettingsDefaultTestUrl => 'Default Test URL';

  @override
  String get vpnRuleSetDownloadFailed =>
      'First connection needs to download routing rules. Download failed; check your network and try again.';

  @override
  String get testLatency => 'Test latency';

  @override
  String get testGroupLatency => 'Test latency of this group';

  @override
  String get refreshIp => 'Refresh IP info';

  @override
  String get switchToListView => 'Switch to list view';

  @override
  String get switchToGridView => 'Switch to grid view';

  @override
  String get syncAllSubscriptions => 'Update all subscriptions';

  @override
  String get save => 'Save';

  @override
  String get importSubscription => 'Import';

  @override
  String get applyAppendRules => 'Apply rules';

  @override
  String get selectAll => 'Select all';

  @override
  String get deselectAll => 'Deselect all';

  @override
  String get clearLogs => 'Clear logs';

  @override
  String get pauseLogs => 'Pause';

  @override
  String get resumeLogs => 'Resume';

  @override
  String get filterLogLevel => 'Filter log levels';

  @override
  String get paste => 'Paste';

  @override
  String get ipFetchFailed => 'Failed to get IP address';

  @override
  String get noProxies => 'No nodes yet';

  @override
  String get noProxiesTip =>
      'Nodes appear here after you import a subscription.';

  @override
  String get vpnPermissionDenied =>
      'VPN permission was not granted, so the connection cannot start. Tap connect again and choose Allow in the system dialog.';

  @override
  String get errSubscriptionTimeout =>
      'Timed out connecting to the subscription server. Check your network and try again.';

  @override
  String get errSubscriptionReceiveTimeout =>
      'The subscription server is not responding. Try again later.';

  @override
  String get errSubscriptionNetworkUnreachable =>
      'Could not connect to the subscription server. Check your network and the subscription link.';

  @override
  String get errSubscriptionDownloadFailed =>
      'Failed to download the subscription. Try again later.';

  @override
  String errSubscriptionHttpStatus(int statusCode) {
    return 'Failed to download the subscription (HTTP $statusCode). Check that the subscription link is valid.';
  }

  @override
  String get splitTunnelingSaved =>
      'Saved. If connected, disconnect and reconnect to apply.';

  @override
  String get splitTunnelingOffDesc =>
      'All apps access the network through the proxy';

  @override
  String get noLogs => 'No logs yet';

  @override
  String get startProxyFirst => 'Start the proxy first';

  @override
  String get unsupportedSubscriptionFile =>
      'Pick a json, yaml, yml or txt file';
}
