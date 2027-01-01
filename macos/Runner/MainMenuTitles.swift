import Cocoa

/// 屏幕顶部菜单的文字跟着应用的界面语言走：Dart 侧给「原文 → 现在的写法」，这里照着换。
///
/// 原文是 `MainMenu.xib` 里写的英文。换过一次以后项上的文字已经变了，所以先把每一项和它的原文记下来；
/// 系统后来自己加进菜单的项（听写、表情符号、窗口列表）不在里面，不动。
final class MainMenuTitles {
  private var items: [(item: NSMenuItem, original: String)] = []

  init(menu: NSMenu) {
    collect(menu)
  }

  private func collect(_ menu: NSMenu) {
    for item in menu.items where !item.isSeparatorItem {
      items.append((item, item.title))
      if let submenu = item.submenu { collect(submenu) }
    }
  }

  func apply(_ titles: [String: String]) {
    for (item, original) in items {
      guard let title = titles[original] else { continue }
      item.title = title
      // 菜单栏上显示的是子菜单自己的标题
      item.submenu?.title = title
    }
  }
}
