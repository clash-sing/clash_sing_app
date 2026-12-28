import 'package:clash_sing_app/generated/app_localizations.dart';

/// Mac 屏幕顶部菜单里每一项现在该写什么。键是原生文件（`macos/Runner/Base.lproj/MainMenu.xib`）里写的英文，
/// 原生侧照着换（见 `MainMenuTitles.swift`）。
///
/// 不用系统的 `.strings`：那个跟着系统的语言走，应用自己换了界面语言时菜单不会跟着换。「进入全屏幕」不在里面：那一项的文字系统自己写，进出全屏时还会换。
Map<String, String> macMenuTitles(S l10n) => {
  'About Clash Sing': l10n.menuAbout,
  'Settings…': l10n.menuSettings,
  'Services': l10n.menuServices,
  'Hide Clash Sing': l10n.menuHide,
  'Hide Others': l10n.menuHideOthers,
  'Show All': l10n.menuShowAll,
  'Quit Clash Sing': l10n.menuQuit,
  'File': l10n.menuFile,
  'Add Subscription…': l10n.menuAddSubscription,
  'Close': l10n.menuClose,
  'Edit': l10n.menuEdit,
  'Undo': l10n.menuUndo,
  'Redo': l10n.menuRedo,
  'Cut': l10n.menuCut,
  'Copy': l10n.menuCopy,
  'Paste': l10n.menuPaste,
  'Paste and Match Style': l10n.menuPasteAndMatchStyle,
  'Delete': l10n.menuDelete,
  'Select All': l10n.menuSelectAll,
  'View': l10n.menuView,
  'Window': l10n.menuWindow,
  'Minimize': l10n.menuMinimize,
  'Zoom': l10n.menuZoom,
  'Bring All to Front': l10n.menuBringAllToFront,
  'Help': l10n.menuHelp,
  'Clash Sing Help': l10n.menuHelpDocs,
};
