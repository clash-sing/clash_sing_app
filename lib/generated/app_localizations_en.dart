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
  String get subscriptionLabel => 'Subscription';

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
  String get minutes => 'minutes';

  @override
  String intervalInDays(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '= $days days',
      one: '= 1 day',
    );
    return '$_temp0';
  }

  @override
  String intervalInHours(int hours) {
    String _temp0 = intl.Intl.pluralLogic(
      hours,
      locale: localeName,
      other: '= $hours hours',
      one: '= 1 hour',
    );
    return '$_temp0';
  }

  @override
  String get updateIntervalError => 'At least 15 minutes';

  @override
  String get disabled => 'Never';

  @override
  String get subscriptionUpdating => 'Updating subscription…';

  @override
  String get scanQRCode => 'Scan QR code';

  @override
  String get selectFile => 'Select file';

  @override
  String get newSubscription => 'New subscription';

  @override
  String get addSubscriptionLinkHint => 'Paste the subscription link';

  @override
  String get requestNotificationPermissionError =>
      'Error requesting notification permission.';

  @override
  String get deniedNotificationPermissionTip =>
      'To ensure the proxy service runs correctly, we need your notification permission.';

  @override
  String get permanentlyDeniedNotificationPermissionTip =>
      'Notification permission has been permanently denied. You need to go to your phone’s:\n\'Settings\' > \'Apps\' > \'ClashSing\' > \'Permissions\' to manually enable notifications for the proxy service to run correctly.';

  @override
  String get deniedLocalNetworkPermissionTip =>
      'No local network permission: while the VPN is on, devices on your local network (router, NAS) can’t be reached.';

  @override
  String get permanentlyDeniedLocalNetworkPermissionTip =>
      'Local network permission is off: while the VPN is on, devices on your local network (router, NAS) can’t be reached. Allow it under Permissions > Nearby devices.';

  @override
  String get goToSettings => 'Open settings';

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
  String deleteNamedTitle(String name) {
    return 'Delete “$name”?';
  }

  @override
  String get cannotUndo => 'This action cannot be undone.';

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
  String ruleInputHint(String app) {
    return 'Domain, IP, port or $app';
  }

  @override
  String get ruleInputHintNoApp => 'Domain, IP or port';

  @override
  String get ruleMatchBy => 'Match by';

  @override
  String get ruleMatchAuto => 'Auto-detect';

  @override
  String get ruleMatchPick => 'Choose';

  @override
  String get ruleMatchUnknown => 'Choose how to match';

  @override
  String get ruleTypeNeeded =>
      'Can’t tell what this is. Choose how to match it.';

  @override
  String get ruleGroupSites => 'Websites';

  @override
  String get ruleGroupApps => 'Apps';

  @override
  String get ruleGroupAddresses => 'Addresses';

  @override
  String get ruleGroupSources => 'Source';

  @override
  String get pleaseInputRule => 'Please input rule';

  @override
  String get ruleFormatError => 'Rule format error';

  @override
  String get ruleToolHint => 'Press Enter to add. You can paste a web address.';

  @override
  String get ruleToolHintMac =>
      'Press Return to add. You can paste a web address.';

  @override
  String ruleMatchAs(String value) {
    return 'Matches $value';
  }

  @override
  String get ruleContent => 'Value';

  @override
  String get ruleTarget => 'Target';

  @override
  String get rulesEmpty =>
      'No rules yet. A rule can send a website or app direct, through the proxy, or block it.';

  @override
  String get rulesEmptyNoApps =>
      'No rules yet. A rule can send a website direct, through the proxy, or block it.';

  @override
  String a11yRuleAdded(String value) {
    return 'Added $value';
  }

  @override
  String get copyRuleValue => 'Copy value';

  @override
  String get rulesClearSelection => 'Clear selection';

  @override
  String get applyAppendRulesToast => 'Append rules applied.';

  @override
  String get confirmDeleteRule => 'Delete this rule?';

  @override
  String get ruleLabelDomain => 'Full domain';

  @override
  String get ruleDescDomain => 'Only this domain';

  @override
  String get ruleLabelDomainSuffix => 'Domain suffix';

  @override
  String get ruleDescDomainSuffix => 'Includes all subdomains';

  @override
  String get ruleLabelDomainKeyword => 'Domain keyword';

  @override
  String get ruleDescDomainKeyword => 'Domain contains this text';

  @override
  String get ruleLabelDomainRegex => 'Domain regular expression';

  @override
  String get ruleDescDomainRegex => 'Domain matches the pattern';

  @override
  String get ruleLabelPackageName => 'Package name';

  @override
  String get ruleDescPackageName => 'One Android app';

  @override
  String get ruleDescProcessName => 'File name, case-insensitive';

  @override
  String get ruleLabelProcessPath => 'Process path';

  @override
  String get ruleDescProcessPath => 'Full path, case-insensitive';

  @override
  String get chooseProgram => 'Choose program';

  @override
  String get processRuleProxyNote =>
      'Only affects programs that use the system proxy.';

  @override
  String get ruleLabelIpCidr => 'IP address / CIDR';

  @override
  String get ruleDescIpCidr => 'Destination address';

  @override
  String get ruleLabelSourceIpCidr => 'Source IP address / CIDR';

  @override
  String get ruleDescSourceIpCidr => 'The device that connects';

  @override
  String get ruleLabelPort => 'Port';

  @override
  String get ruleDescPort => 'Destination port';

  @override
  String get ruleLabelPortRange => 'Port range';

  @override
  String get ruleDescPortRange => 'e.g. 1000:2000';

  @override
  String get ruleLabelSourcePort => 'Source port';

  @override
  String get ruleDescSourcePort => 'The port that connects';

  @override
  String get ruleLabelSourcePortRange => 'Source port range';

  @override
  String get ruleDescSourcePortRange => 'e.g. 1000:2000';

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
  String get activeSubscription => 'Active subscription';

  @override
  String get proxyCount => 'Proxy count';

  @override
  String get used => 'Used';

  @override
  String get total => 'Total';

  @override
  String get expiryTime => 'Expiry time';

  @override
  String get lastUpdated => 'Last updated';

  @override
  String get tapToConnect => 'Tap to connect';

  @override
  String get connecting => 'Connecting';

  @override
  String get connected => 'Connected';

  @override
  String get connectedDirect => 'Direct';

  @override
  String get disconnecting => 'Disconnecting';

  @override
  String get pleaseWait => 'Please wait...';

  @override
  String get selectedProxy => 'Selected proxy';

  @override
  String get allProxies => 'All proxies';

  @override
  String get proxyGroup => 'Proxy group';

  @override
  String get expandAll => 'Expand all';

  @override
  String get collapseAll => 'Collapse all';

  @override
  String get proxyLogs => 'Proxy logs';

  @override
  String get defaultValue => 'Default';

  @override
  String get noSubscriptions => 'No subscriptions';

  @override
  String get importSubscriptionTip =>
      'Tap to import subscription to get started.';

  @override
  String get serviceNotInstalledTitle => 'System service not detected';

  @override
  String get serviceNotInstalledMessage =>
      'Clash Sing needs it to connect. Installing it asks for administrator permission.';

  @override
  String get desktopSection => 'Desktop';

  @override
  String get minimizeToTrayTitle => 'Minimize to tray on close';

  @override
  String get minimizeToMenuBarTitle => 'Minimize to menu bar on close';

  @override
  String get allowInsecureTitle =>
      'Allow insecure connections (global default)';

  @override
  String get allowInsecureSubtitle =>
      'Skip HTTPS certificate validation when downloading subscriptions. Enable only temporarily for sites with certificate issues; traffic could be intercepted';

  @override
  String errCertVerifyFailed(String host) {
    return 'Certificate verification failed for $host: the site’s certificate chain may be incomplete or untrusted. If you trust it, enable \"Allow insecure connections\" in Settings.';
  }

  @override
  String get launchAtLoginTitle => 'Launch at startup';

  @override
  String get launchAtLoginSubtitle => 'Start when you sign in to your computer';

  @override
  String get launchAtLoginNotAllowed =>
      'Couldn’t turn on Launch at startup. Allow Clash Sing in System Settings › General › Login Items';

  @override
  String get keepProxyOnExitTitle => 'Keep proxy on when exiting';

  @override
  String get keepProxyOnExitSubtitle =>
      'The proxy keeps running in the background after you exit';

  @override
  String get trayNextNode => 'Next proxy';

  @override
  String get trayChooseNode => 'Choose a proxy';

  @override
  String switchedToNode(String name) {
    return 'Switched to $name';
  }

  @override
  String get notificationChannelName => 'Connection status';

  @override
  String get lostNoticeTitle => 'VPN disconnected';

  @override
  String get lostNoticeText =>
      'Couldn’t reconnect. Your traffic isn’t going through the proxy now. Tap to open the app.';

  @override
  String get stoppedNoticeTitle => 'Proxy disconnected';

  @override
  String get stoppedNoticeText =>
      'The connection stopped unexpectedly. Your traffic isn’t going through the proxy now. Click to open the app.';

  @override
  String get lostNoticeChannel => 'Unexpected disconnects';

  @override
  String get trayShowWindow => 'Show main window';

  @override
  String get trayExit => 'Exit';

  @override
  String get menuAbout => 'About Clash Sing';

  @override
  String get menuSettings => 'Settings…';

  @override
  String get menuServices => 'Services';

  @override
  String get menuHide => 'Hide Clash Sing';

  @override
  String get menuHideOthers => 'Hide Others';

  @override
  String get menuShowAll => 'Show All';

  @override
  String get menuQuit => 'Quit Clash Sing';

  @override
  String get menuFile => 'File';

  @override
  String get menuAddSubscription => 'Add Subscription…';

  @override
  String get menuClose => 'Close';

  @override
  String get menuEdit => 'Edit';

  @override
  String get menuUndo => 'Undo';

  @override
  String get menuRedo => 'Redo';

  @override
  String get menuCut => 'Cut';

  @override
  String get menuCopy => 'Copy';

  @override
  String get menuPaste => 'Paste';

  @override
  String get menuPasteAndMatchStyle => 'Paste and Match Style';

  @override
  String get menuDelete => 'Delete';

  @override
  String get menuSelectAll => 'Select All';

  @override
  String get menuSearch => 'Search Proxies or Logs';

  @override
  String get menuView => 'View';

  @override
  String get menuTestLatency => 'Test Latency';

  @override
  String get menuWindow => 'Window';

  @override
  String get menuMinimize => 'Minimize';

  @override
  String get menuZoom => 'Zoom';

  @override
  String get menuBringAllToFront => 'Bring All to Front';

  @override
  String get menuHelp => 'Help';

  @override
  String get menuHelpDocs => 'Clash Sing Help';

  @override
  String get optionalInput => 'Optional';

  @override
  String get proxyMode => 'Proxy mode';

  @override
  String get proxyModeTun => 'Tun mode';

  @override
  String get proxyModeSystemProxy => 'System proxy';

  @override
  String get systemProxyPort => 'System proxy port';

  @override
  String get localProxyPort => 'Local proxy port';

  @override
  String systemProxyPortActual(String actual) {
    return 'Currently using $actual';
  }

  @override
  String get sortBy => 'Sort';

  @override
  String get sortDefault => 'Default';

  @override
  String get sortByName => 'Name';

  @override
  String get sortByDelay => 'Latency';

  @override
  String get checkUpdate => 'Check for updates';

  @override
  String get autoCheckUpdateTitle => 'Auto-check for updates';

  @override
  String get autoCheckUpdateSubtitle =>
      'Check for new versions at startup and get notified when one is available';

  @override
  String get checkingUpdate => 'Checking for updates…';

  @override
  String get updateAvailableTitle => 'Update available';

  @override
  String updateAvailableMessage(String latest, String current) {
    return 'Latest version $latest, current version $current';
  }

  @override
  String get alreadyLatest => 'You’re on the latest version';

  @override
  String get checkUpdateFailed =>
      'Failed to check for updates. Please try again later';

  @override
  String get goToDownload => 'Download';

  @override
  String get updateNow => 'Update';

  @override
  String updateDownloading(String version) {
    return 'Downloading $version';
  }

  @override
  String updateReady(String version) {
    return '$version downloaded';
  }

  @override
  String get updateInstallNote =>
      'Installing disconnects the VPN. When it finishes, open the app and connect again.';

  @override
  String get updateInstallNoteWindows =>
      'Installing closes the app and disconnects the VPN. The app reopens by itself when it finishes; then connect again.';

  @override
  String get updateInstallNoteKeepProxy =>
      'Installing closes the app. It reopens by itself when the update is installed.';

  @override
  String updateInstalling(String version) {
    return 'Installing $version';
  }

  @override
  String get updateInstall => 'Install';

  @override
  String get updateAllowInstallTitle => 'Allow app installs';

  @override
  String get updateAllowInstallMessage =>
      'The new version is downloaded. Before it can be installed, the system needs you to allow Clash Sing to install apps: turn on the switch on the next page, then come back here. This permission is only used to update Clash Sing.\n\nWhen you turn on the switch, some systems close the app and drop the connection: open the app again and update once more. Nothing is downloaded again.';

  @override
  String get updateFailedTitle => 'Update didn’t finish';

  @override
  String get updateFailedMessage =>
      'You can download the installer from the download page and install it yourself.';

  @override
  String get updateFailedMessageWindows =>
      'Try again, or download the installer from the download page and install it yourself.';

  @override
  String get updateFailedInterrupted => 'The download was interrupted.';

  @override
  String get updateFailedMismatch => 'The installer didn’t pass verification.';

  @override
  String get updateFailedNoPermission => 'No permission to open the installer.';

  @override
  String get webImport => 'Add from phone';

  @override
  String get webImportSuccess => 'Imported';

  @override
  String get webImportFailed => 'Import failed';

  @override
  String get webImportTimeout => 'Timed out, please retry';

  @override
  String get webImportImporting => 'Importing subscription…';

  @override
  String get webImportNoLanAddress =>
      'Couldn’t get the TV’s local network address. Check that the TV is connected to Wi-Fi or Ethernet.';

  @override
  String get webImportDeniedLocalNetworkTip =>
      'No local network permission: your phone may not be able to open the TV’s import page.';

  @override
  String get webImportPermanentlyDeniedLocalNetworkTip =>
      'Local network permission is off: your phone may not be able to open the TV’s import page. Allow it under Permissions > Nearby devices.';

  @override
  String get setAsCurrent => 'Set as current';

  @override
  String get syncSubscription => 'Update subscription';

  @override
  String get deleteSubscription => 'Delete subscription';

  @override
  String get clashMode => 'Outbound mode';

  @override
  String get port => 'Port';

  @override
  String get helperUpdateDialogTitle => 'System service update available';

  @override
  String get helperUpdateDialogMessage =>
      'The Clash Sing system service needs to update and restart before the new version takes effect. Updating asks for administrator permission.';

  @override
  String get helperUpdateRestartNow => 'Update now';

  @override
  String get helperUpdateSkip => 'Skip for now';

  @override
  String get helperUpdateNotDone =>
      'The system service wasn’t updated. Using the previous version this time';

  @override
  String get helperUpdateRestarting => 'Updating system service';

  @override
  String get serviceRestoreDialogTitle => 'System service not running';

  @override
  String get serviceRestoreDialogMessage =>
      'The Clash Sing system service has stopped and must be started before connecting. Starting it asks for administrator permission.';

  @override
  String get serviceRestoreStartNow => 'Start service';

  @override
  String get serviceRestoreCancel => 'Cancel';

  @override
  String get serviceRestoreStarting => 'Starting system service';

  @override
  String get serviceInstallNow => 'Install service';

  @override
  String get serviceInstallLater => 'Not now';

  @override
  String get adminPromptWaiting =>
      'Choose Yes in the Windows prompt, then wait.';

  @override
  String get serviceInstallingTitle => 'Installing system service';

  @override
  String get serviceInstallFailedTitle => 'System service not installed';

  @override
  String get serviceInstallFailed =>
      'Clash Sing cannot connect without the system service. You may have chosen No when asked for administrator permission.';

  @override
  String get close => 'Close';

  @override
  String get on => 'On';

  @override
  String get followGlobalDefault => 'Follow global';

  @override
  String followGlobalWith(String value) {
    return 'Follow global ($value)';
  }

  @override
  String get skipCertificateCheck => 'Allow insecure connections';

  @override
  String get subscriptionPersonalizationTitle =>
      'Override subscription defaults';

  @override
  String get subscriptionAppendRules => 'Append rules for this subscription';

  @override
  String get appendRulesGlobalTitle => 'Global rules';

  @override
  String get appendRulesProfileTitle => 'Subscription rules';

  @override
  String get globalSettingsDefaultUserAgent => 'Default User-Agent';

  @override
  String get globalSettingsDefaultTestUrl => 'Default test URL';

  @override
  String get vpnRuleSetDownloadFailed =>
      'First connection needs to download routing rules. Download failed; check your network and try again.';

  @override
  String get notConnected => 'Not connected';

  @override
  String get ipFetchFailed => 'Could not get IP address';

  @override
  String get refreshIp => 'Refresh IP';

  @override
  String get exitIpHidden => 'Hidden';

  @override
  String get hideExitIp => 'Hide exit IP';

  @override
  String get showExitIp => 'Show exit IP';

  @override
  String get testLatency => 'Test latency';

  @override
  String get connectFailed => 'Connection failed';

  @override
  String get navHome => 'Home';

  @override
  String get navProxies => 'Proxies';

  @override
  String get navProfiles => 'Profiles';

  @override
  String get navSettings => 'Settings';

  @override
  String get navRules => 'Rules';

  @override
  String get ipUnavailable => 'Unavailable';

  @override
  String get retryHint => 'Tap again to retry';

  @override
  String get retryHintAllowVpn => 'Tap again, then tap OK in the system prompt';

  @override
  String connectFailThen(String reason, String retry) {
    return '$reason. $retry';
  }

  @override
  String get connectFailNoPermission => 'VPN not allowed';

  @override
  String get connectFailRuleSet => 'Rules not loaded';

  @override
  String get connectFailNoConfig =>
      'Can’t read this subscription’s config file. Update it or switch to another one';

  @override
  String get connectFailNoService =>
      'Can’t reach the system service. Try again, and follow any prompt to install or start it.';

  @override
  String get connectFailKernelFiles =>
      'Can’t write the core files, so you can’t connect now. Check your disk space and security software, then retry.';

  @override
  String get connectFailKernel =>
      'An error occurred while starting the core. The full reason is in the logs.';

  @override
  String get connectFailRuleSetHint =>
      'The first connection downloads routing rules, and the download failed. Check your network, then retry.';

  @override
  String get connectFailPortInUseCloseApp =>
      'A local port is taken by another program. Close it, then connect again.';

  @override
  String connectFailPortInUseAt(String port) {
    return 'Port $port is taken by another program. Close it, then connect again.';
  }

  @override
  String get connectFailBadConfig =>
      'The subscription has settings the core cannot read. Update the subscription; if that does not help, send the line below to its provider.';

  @override
  String get connectFailBadConfigTouch =>
      'Couldn’t connect: there’s a problem with the subscription’s configuration. Update it first; if that doesn’t help, contact your provider.';

  @override
  String daysUnit(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: 'days',
      one: 'day',
    );
    return '$_temp0';
  }

  @override
  String get neverExpires => 'Never';

  @override
  String get noExpiryDate => 'No expiry date';

  @override
  String get unlimitedData => 'Unlimited';

  @override
  String get noDataCap => 'No data cap';

  @override
  String get expiredWord => 'Expired';

  @override
  String get todayWord => 'Today';

  @override
  String get expiresToday => 'Expires today';

  @override
  String get noUsageInfo => 'This subscription reports no usage or expiry';

  @override
  String get willUse => 'Will use';

  @override
  String get directNoProxy => 'Direct, no proxy';

  @override
  String get directNodesHint => 'Switch to Rule or Global to pick a proxy here';

  @override
  String get noSubscriptionsYet => 'No subscriptions yet';

  @override
  String get firstRunHint =>
      'Add a subscription to connect. Your provider gives you the subscription link.';

  @override
  String shortcutHint(String keys) {
    return 'Shortcut $keys';
  }

  @override
  String get subscriptionAddedNext => 'Subscription added. You can connect now';

  @override
  String get nodesNeedSubscription =>
      'Proxies from your subscription appear here';

  @override
  String get nodesNeedSubscriptionTip =>
      'Add a subscription, then pick proxies and test latency here.';

  @override
  String get nodesNotConnectedNote =>
      'Not connected. Connect to switch proxies and test latency.';

  @override
  String get nodesSection => 'Proxies';

  @override
  String get addOneToConnect => 'Paste the link from your provider to connect';

  @override
  String get connectToSeeProxies => 'Connect to see proxies';

  @override
  String get tapPowerHint => 'Tap the power button, bottom right';

  @override
  String get latencyTimeout => 'Timeout';

  @override
  String get nodeTimedOutTap => 'Latency test timed out. Tap to switch';

  @override
  String get nodeTimedOutPickBelow => 'Timed out. Pick another below';

  @override
  String get activeTag => 'Active';

  @override
  String get moreActions => 'More actions';

  @override
  String remainingOf(String total) {
    return 'left of $total';
  }

  @override
  String allDataUsed(String total) {
    return 'All $total used';
  }

  @override
  String expiresOn(String date) {
    return 'Expires $date';
  }

  @override
  String proxyGroupNamed(String name, int count) {
    return '$name · $count options';
  }

  @override
  String proxyGroupCount(int count) {
    return 'Proxy group · $count options';
  }

  @override
  String get updateAll => 'Update all';

  @override
  String get columnName => 'Name';

  @override
  String get columnTrafficLeft => 'Data left';

  @override
  String get columnExpiry => 'Expires';

  @override
  String get columnUpdated => 'Updated';

  @override
  String nodeTotal(String count) {
    return '$count proxies';
  }

  @override
  String nodeTotalAndUpdated(String count, String time) {
    return '$count proxies · $time';
  }

  @override
  String todayAt(String time) {
    return 'Today $time';
  }

  @override
  String proxiesAndUpdated(String count, String time) {
    return '$count proxies · Updated $time';
  }

  @override
  String get save => 'Save';

  @override
  String get syncFailed => 'Update failed';

  @override
  String selectedNodeGone(String node) {
    return '“$node” is no longer in the updated subscription. Switched to another proxy';
  }

  @override
  String get configFileMissing =>
      'Can’t read the config file. Update to use it.';

  @override
  String get homeSubSyncFailed => 'Last subscription update failed';

  @override
  String homeSubSyncFailedBecause(String reason) {
    return 'Last subscription update failed: $reason';
  }

  @override
  String syncFailedBecause(String reason) {
    return 'Update failed: $reason';
  }

  @override
  String get syncFailureUnreachable => 'can’t reach the server';

  @override
  String get syncFailureTimeout => 'timed out';

  @override
  String get syncFailureLinkInvalid => 'link no longer valid';

  @override
  String get syncFailureServerError => 'server error';

  @override
  String get syncFailureTooManyRequests => 'too many requests';

  @override
  String get syncFailureCertificate => 'certificate problem';

  @override
  String get syncFailureNotSubscription => 'not a subscription';

  @override
  String get syncFailureOther => 'unknown reason';

  @override
  String get retry => 'Retry';

  @override
  String get syncActionEdit => 'Edit';

  @override
  String get saveFailed => 'Couldn’t save';

  @override
  String saveFailedBecause(String reason) {
    return 'Couldn’t save: $reason';
  }

  @override
  String saveFailedBecauseAskProvider(String reason) {
    return 'Couldn’t save: $reason. Contact your provider';
  }

  @override
  String saveFailedCertificate(String device) {
    String _temp0 = intl.Intl.selectLogic(device, {
      'phone': 'phone',
      'other': 'device',
    });
    return 'Certificate problem: check the date and time on this $_temp0. Turn on \"Allow insecure connections\" below only if your provider says you can skip certificate checks';
  }

  @override
  String get saveFailedTimeout =>
      'The server didn’t respond. Check your network';

  @override
  String get saveFailedUnreachable =>
      'Can’t reach the server. Check your network';

  @override
  String get saveFailedNoNodes =>
      'No proxies could be read from the response. Check the link and the plan expiry date';

  @override
  String get saveFailedNotFound =>
      'Link not found (404). Copy it again from your provider';

  @override
  String get saveFailedGone =>
      'Link no longer valid (410). Copy it again from your provider';

  @override
  String saveFailedAccessDenied(int code) {
    return 'Access denied ($code). Copy the link again from your provider';
  }

  @override
  String get saveFailedTooManyRequests =>
      'Too many requests (429). Try again in a few minutes';

  @override
  String saveFailedHttpStatus(int code) {
    return 'The server returned $code. Copy the link again from your provider';
  }

  @override
  String saveFailedServerError(int code) {
    return 'Server error ($code). Try again in a few minutes';
  }

  @override
  String get saveFailedNodeLink =>
      'This is a single-proxy link. Enter the subscription link from your provider';

  @override
  String get syncFailureNodeLink =>
      'a single-proxy link, not a subscription link';

  @override
  String get syncFailureFileUnreadable => 'can’t read the file';

  @override
  String get syncFailureNoUsableNodes =>
      'no usable proxies in the subscription';

  @override
  String syncFailureNodeRejected(String name) {
    return 'proxy $name is misconfigured or unsupported';
  }

  @override
  String syncFailureNodesRejected(String names) {
    return 'proxies $names are misconfigured or unsupported';
  }

  @override
  String get syncFailureNodesRejectedUnnamed =>
      'some proxies are misconfigured or unsupported';

  @override
  String syncFailureNodesRejectedMore(String names, int count) {
    return 'proxies $names and others ($count in all) are misconfigured or unsupported';
  }

  @override
  String get syncFailureConfigRejected =>
      'the subscription’s config has errors';

  @override
  String get syncFailureSelectedNodeRejected =>
      'the selected proxy is misconfigured, so the previous version was kept. Switch to another, then update';

  @override
  String syncFailureSelectedNodeRejectedIn(String group) {
    return 'the proxy selected in “$group” is misconfigured, so the previous version was kept. Switch to another, then update';
  }

  @override
  String get nodeNameSeparator => ', ';

  @override
  String skippedNodesRow(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Skipped $count misconfigured or unsupported proxies',
      one: 'Skipped 1 misconfigured or unsupported proxy',
    );
    return '$_temp0';
  }

  @override
  String get skippedNodesView => 'View';

  @override
  String get skippedNodesTitle => 'Skipped proxies';

  @override
  String get skippedNodesNote =>
      'Their config has errors or isn’t supported by the core. This is not about whether they can connect. Other proxies work as usual. Once the subscription’s config is fixed, update or re-import it to get them back. Reasons are the original text from the import check.';

  @override
  String get a11ySyncAllDone => 'All subscriptions updated';

  @override
  String a11ySyncAllFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count subscriptions failed to update',
      one: '1 subscription failed to update',
    );
    return '$_temp0';
  }

  @override
  String get paste => 'Paste';

  @override
  String get clipboardEmpty => 'Nothing on the clipboard';

  @override
  String get clipboardHasProblem =>
      'The clipboard still has the text you copied for AI. Copy the subscription link first';

  @override
  String get unsupportedSubscriptionFile =>
      'Pick a json, yaml, yml or txt file';

  @override
  String get addedTapPower =>
      'Added. Tap the power button at the bottom right to connect';

  @override
  String get subscriptionAdded => 'Added';

  @override
  String get scanHint => 'Point the camera at the subscription QR code';

  @override
  String get cameraNotAllowed =>
      'No camera permission, so the QR code can’t be scanned';

  @override
  String get cameraFailed => 'Couldn’t open the camera. Paste the link instead';

  @override
  String get autoGroupHint => 'This group picks a proxy automatically';

  @override
  String get splitOffDesc => 'All apps go through the proxy';

  @override
  String get searchApps => 'Search apps';

  @override
  String get savedReconnect => 'Saved. Reconnect to apply.';

  @override
  String get noMatchingApps => 'No apps found';

  @override
  String get appsLoadFailed => 'Couldn’t read the app list';

  @override
  String get a11yLoadingApps => 'Reading the app list';

  @override
  String get ruleTargetProxy => 'Proxy';

  @override
  String get add => 'Add';

  @override
  String andMore(String first, int count) {
    return '$first and $count more';
  }

  @override
  String builtInRulesCount(int count) {
    return 'Rules from the subscription · $count';
  }

  @override
  String appDefaultRules(int count) {
    return 'App default rules · $count';
  }

  @override
  String get appDefaultRulesNote =>
      'Rules that came with the subscription are not used. Add the ones you need above.';

  @override
  String ruleGroupDefault(String group) {
    return 'Default ($group)';
  }

  @override
  String ruleGroupMissing(String group) {
    return 'The subscription no longer has the group “$group”. Using the default proxy for now.';
  }

  @override
  String get pauseLogs => 'Pause';

  @override
  String get noLogsYet => 'No logs yet';

  @override
  String get connectToSeeLogs => 'Connect to see logs';

  @override
  String get rulesPendingReconnect => 'Changes take effect after reconnecting';

  @override
  String get reconnect => 'Reconnect';

  @override
  String rulesApplyFailed(String reason) {
    return 'Rules were not applied: $reason';
  }

  @override
  String get speedTestShort => 'Test';

  @override
  String get viewMode => 'View';

  @override
  String get viewList => 'List';

  @override
  String get viewGrid => 'Grid';

  @override
  String moreValues(int count) {
    return '$count more';
  }

  @override
  String a11yExitIp(String ip) {
    return 'Exit IP $ip';
  }

  @override
  String get a11yExitIpLoading => 'Exit IP, loading';

  @override
  String get a11yExitIpFailed => 'Exit IP unavailable';

  @override
  String get a11yExitIpUnknown => 'Exit IP unknown';

  @override
  String get a11yExitIpHidden => 'Exit IP hidden';

  @override
  String get a11yExitIpShown => 'Exit IP shown';

  @override
  String a11ySpeed(String up, String down) {
    return 'Upload $up per second, download $down per second';
  }

  @override
  String a11yTrafficRemaining(String amount, String total) {
    return '$amount left of $total';
  }

  @override
  String a11yExpiresInDays(String days, String date) {
    return 'Days left: $days, expires $date';
  }

  @override
  String get a11ySyncing => 'Updating subscription';

  @override
  String get a11ySyncDone => 'Subscription updated';

  @override
  String a11yLatencyMs(String ms) {
    return 'Latency $ms milliseconds';
  }

  @override
  String get a11yNotTested => 'Not tested';

  @override
  String get a11yLatencyTesting => 'Testing latency';

  @override
  String a11yVia(String node) {
    return 'Using $node';
  }

  @override
  String a11yOutboundMode(String mode) {
    return 'Outbound mode $mode';
  }

  @override
  String get a11yOpenSubscriptionSite => 'Open subscription website';

  @override
  String openSubscriptionSiteAt(String host) {
    return 'Open subscription website ($host)';
  }

  @override
  String get a11yCopyRawReason => 'Copy error message';

  @override
  String get syncAllSubscriptions => 'Update all subscriptions';

  @override
  String get a11ySaving => 'Saving';

  @override
  String get a11yDisconnecting => 'Disconnecting';

  @override
  String a11yMoreActionsFor(String name) {
    return 'More actions for $name';
  }

  @override
  String a11yRuleTarget(String target) {
    return 'Goes to $target';
  }

  @override
  String get resumeLogs => 'Resume';

  @override
  String get clearLogs => 'Clear logs';

  @override
  String get savedMark => 'Saved';

  @override
  String get ruleLabelIpIsPrivate => 'Private IP';

  @override
  String get ruleLabelProcessName => 'Process name';

  @override
  String get ruleLabelRuleSet => 'Rule set';

  @override
  String get yes => 'Yes';

  @override
  String get no => 'No';

  @override
  String connectFailedWith(String reason) {
    return 'Could not connect: $reason';
  }

  @override
  String get selectAllShown => 'Select all';

  @override
  String get clearSelection => 'Clear';

  @override
  String get startProxyFirst => 'Start the proxy first';

  @override
  String get connectFirst => 'Connect first';

  @override
  String get exitIpShort => 'Exit IP';

  @override
  String detectedServiceStatus(String status) {
    return 'Detected status: $status';
  }

  @override
  String get a11ySeparator => ', ';

  @override
  String get syncActionCertificate => 'Certificate settings';

  @override
  String get notALinkHint => 'This doesn’t look like a subscription link';

  @override
  String get linkNeedsScheme =>
      'This doesn’t look like a subscription link. It should start with http:// or https://';

  @override
  String get viewHelp => 'How to fix this';

  @override
  String get opensInBrowser => 'Open in browser';

  @override
  String get copyProblem => 'Copy for AI';

  @override
  String get problemCopied => 'Copied. Paste it into an AI chat to ask.';

  @override
  String get syncActionCertificateShort => 'Certificate';

  @override
  String tvOpenForHelp(String address) {
    return 'or open $address';
  }

  @override
  String tvImportCertificateFailed(String host) {
    return 'The certificate for $host did not pass verification. Check the date and time on this TV, then try again. If it still fails, contact your provider.';
  }

  @override
  String get tvScanForHelp => 'Scan for help';

  @override
  String get discardChangesTitle => 'Discard changes?';

  @override
  String get discardChangesMessage => 'Changes you haven’t saved will be lost.';

  @override
  String get discardAddTitle => 'Stop adding?';

  @override
  String get discardAddMessage => 'What you’ve entered will be lost.';

  @override
  String get keepEditing => 'Keep editing';

  @override
  String get discard => 'Discard';

  @override
  String get whitelistNoneSelected =>
      'No apps selected: all apps use the proxy';

  @override
  String get appearanceAndLanguage => 'Appearance & language';

  @override
  String switchSubscriptionTitle(String name) {
    return 'Switch to “$name”?';
  }

  @override
  String get switchSubscriptionTitleNoName => 'Switch subscription?';

  @override
  String get switchSubscriptionMessage =>
      'The current connection will drop, then reconnect with the new subscription.';

  @override
  String get switchAction => 'Switch';

  @override
  String get allowInsecureOnNote =>
      'On: certificates are not checked when downloading any subscription';

  @override
  String get saved => 'Saved';

  @override
  String logLevelGloss(String level) {
    String _temp0 = intl.Intl.selectLogic(level, {'other': ''});
    return '$_temp0';
  }

  @override
  String get testGroupLatency => 'Test latency of this group';

  @override
  String get switchToListView => 'Switch to list view';

  @override
  String get switchToGridView => 'Switch to grid view';

  @override
  String get importSubscription => 'Import';

  @override
  String get applyAppendRules => 'Apply rules';

  @override
  String get selectAll => 'Select all';

  @override
  String get deselectAll => 'Deselect all';

  @override
  String get filterLogLevel => 'Filter log levels';

  @override
  String get noProxies => 'No proxies yet';

  @override
  String get noProxiesTip =>
      'Proxies appear here after you import a subscription.';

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
  String get rulesSelect => 'Select';

  @override
  String get rulesSelectDone => 'Done';

  @override
  String rulesSelectedCount(int count) {
    return '$count selected';
  }

  @override
  String confirmDeleteRules(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Delete these $count rules?',
      one: 'Delete this rule?',
    );
    return '$_temp0';
  }

  @override
  String get actionConnect => 'Connect';

  @override
  String get actionDisconnect => 'Disconnect';

  @override
  String get actionCancelConnect => 'Cancel connection';

  @override
  String get searchProxies => 'Search proxies';

  @override
  String get noMatchingProxies => 'No matching proxies';

  @override
  String get copy => 'Copy';

  @override
  String get copied => 'Copied';

  @override
  String get copyLink => 'Copy link';

  @override
  String get copyAll => 'Copy all';

  @override
  String get searchLogs => 'Search logs';

  @override
  String get keyboardShortcuts => 'Keyboard shortcuts';

  @override
  String get shortcutToggle => 'Connect or disconnect';

  @override
  String get shortcutBack => 'Go back';

  @override
  String get noMatchingLogs => 'No matching logs';

  @override
  String get viewLogs => 'View logs';

  @override
  String get copyName => 'Copy name';

  @override
  String get copyAddress => 'Copy address';

  @override
  String get viewMulti => 'Columns';

  @override
  String get shortcutSearch => 'Search proxies or logs';

  @override
  String get modeRuleHint => 'Each connection follows the routing rules';

  @override
  String get modeGlobalHint => 'All connections go through the proxy';

  @override
  String get modeDirectHint => 'No connection goes through the proxy';

  @override
  String get allGroups => 'All groups';

  @override
  String get quickSwitch => 'Quick switch';

  @override
  String quickSwitchShown(int shown, int count) {
    return 'Showing $shown of $count';
  }

  @override
  String quickSwitchUntested(int count) {
    return 'Test to list the fastest 8 · $count total';
  }

  @override
  String quickSwitchTotal(int count) {
    return '$count proxies';
  }

  @override
  String get allNodes => 'All proxies';

  @override
  String sessionDuration(String duration) {
    return 'This session $duration';
  }

  @override
  String sessionMinutes(int minutes) {
    return '$minutes min';
  }

  @override
  String sessionHours(int hours, int minutes) {
    return '$hours h $minutes min';
  }

  @override
  String get sessionUnderMinute => 'under 1 min';

  @override
  String get colName => 'Name';

  @override
  String get colType => 'Type';

  @override
  String get colLatency => 'Latency';

  @override
  String secondsAgo(int count) {
    return '${count}s ago';
  }

  @override
  String get groupManual => 'Manual';

  @override
  String get groupAuto => 'Auto';

  @override
  String nodesCount(int count) {
    return 'Proxies · $count';
  }

  @override
  String viewGroupNodes(String name) {
    return 'Show proxies in $name';
  }

  @override
  String viaAuto(String name) {
    return 'Auto-selected by $name';
  }

  @override
  String viaGroup(String name) {
    return 'Via $name';
  }

  @override
  String get windowMinimize => 'Minimize';

  @override
  String get windowMaximize => 'Maximize';

  @override
  String get windowRestore => 'Restore';

  @override
  String get windowClose => 'Close';

  @override
  String get nodeInUse => 'In use';

  @override
  String remainingShort(String amount) {
    return '$amount left';
  }

  @override
  String expiresInDays(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: 'Expires in $days days',
      one: 'Expires in 1 day',
    );
    return '$_temp0';
  }

  @override
  String get dataUsedUp => 'Data used up';

  @override
  String get tvPressToConnect => 'Press OK to connect';

  @override
  String get tvPressToDisconnect => 'Press OK to disconnect';

  @override
  String get tvPressToRetry => 'Press OK to retry';

  @override
  String get tvPressToRetryAllowVpn =>
      'Press OK, then choose OK in the system prompt';

  @override
  String get tvAddByPhone => 'Scan with your phone to add';

  @override
  String get tvConnectToSwitchNode => 'Connect to switch proxies';

  @override
  String get tvSubUpdate => 'Update';

  @override
  String get tvSubUpdating => 'Updating';

  @override
  String get tvLogFilterNote =>
      'Unchecked levels are hidden and not collected; checking them again brings back the lines from before they were unchecked. Press Back to close.';

  @override
  String get tvLogLevel => 'Level';

  @override
  String get tvImportStep1 =>
      'Scan the QR code on the right with your phone camera';

  @override
  String get tvImportStep2 =>
      'Paste the subscription link on the page that opens, then tap the send button';

  @override
  String get tvImportStep3 => 'The TV imports it automatically';

  @override
  String get tvImportManual => 'Can’t scan? Open this in your phone’s browser';

  @override
  String tvImportWaitingFor(String time) {
    return 'Waiting for phone · expires in $time';
  }

  @override
  String get tvImportPreparing => 'Preparing…';

  @override
  String get tvImportImportingNote =>
      'Downloading the subscription, usually a few seconds. You can press Back to leave; the import finishes in the background.';

  @override
  String tvImportAutoBack(int seconds) {
    return 'Going back automatically in $seconds s';
  }

  @override
  String get tvImportDone => 'Done';

  @override
  String get tvImportImportedToast => 'Subscription imported';

  @override
  String tvImportFailedBecause(String reason) {
    return 'Import failed: $reason';
  }

  @override
  String tvImportReasonAskProvider(String reason) {
    return '$reason. Contact your provider';
  }

  @override
  String get tvNotificationDeniedTip =>
      'No notification permission: you won’t see the proxy status notification. You’ll be asked again next time you connect.';

  @override
  String get tvNotificationOffTip =>
      'Notifications are off: in the TV’s system settings, open Apps, find Clash Sing and turn notifications on.';

  @override
  String get tvLocalNetworkTip =>
      'No local network permission: while the VPN is on, routers, NAS and other local devices can’t be reached. In the TV’s system settings, open Apps, find Clash Sing and allow \"Nearby devices\".';

  @override
  String get tvWebImportLocalNetworkTip =>
      'No local network permission: your phone may not be able to open the TV’s import page. In the TV’s system settings, open Apps, find Clash Sing and allow \"Nearby devices\".';

  @override
  String get tvUpdateScanTip =>
      'Scan the QR code on the right with your phone to open the download page';

  @override
  String get tvUpdateGotIt => 'Got it';

  @override
  String get settingsConnection => 'Connection';

  @override
  String get settingsSubscriptionDefaults =>
      'Subscription defaults (each subscription can override)';

  @override
  String get proxyModeTunNote => 'Handles all traffic on this computer';

  @override
  String get proxyModeSystemProxyNote =>
      'Only apps that use the system proxy settings';

  @override
  String get systemProxyPortInvalid => 'Enter a number from 1024 to 65535';

  @override
  String get allowInsecure => 'Allow insecure connections';

  @override
  String get allowInsecureNote =>
      'Skip HTTPS certificate checks when downloading subscriptions. Turn on only while a site has certificate problems';

  @override
  String get officialSite => 'Official website';

  @override
  String get helpDocs => 'Help';

  @override
  String get shortcutPages => 'Pages';

  @override
  String get shortcutActions => 'Actions';

  @override
  String get userAgentNote => 'Tells the server which client is downloading';

  @override
  String get testUrlNote => 'The address visited when testing latency';

  @override
  String get testUrlInvalid => 'Start with http:// or https://';

  @override
  String get appendRulesOrderNote =>
      'Apply before the subscription’s built-in rules; first match wins';

  @override
  String labeledValue(String label, String value) {
    return '$label: $value';
  }

  @override
  String get shortcutContextMenu => 'Open menu';

  @override
  String get logsPausedEmpty =>
      'Paused. Click Resume at the top right to continue';

  @override
  String get logsPausedNote => 'Paused';

  @override
  String get followDefault => 'Follow default';

  @override
  String followDefaultWith(String value) {
    return 'Follow default ($value)';
  }
}
