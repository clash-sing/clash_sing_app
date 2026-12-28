import Cocoa

extension NSEvent {
  /// ⌘. 在 Mac 上就是「取消」，和 Esc 一样。Flutter 只认 Esc：这一下是 ⌘. 时，返回等同的一次 Esc
  /// （按下和松开），不是时返回 nil。
  ///
  /// 在窗口这里换一次，对话框、菜单、输入框、二级页面里处理 Esc 的地方就都认 ⌘. 了。
  var escapeForCommandPeriod: [NSEvent]? {
    guard type == .keyDown, charactersIgnoringModifiers == ".",
          // 不看 ⇧：有的键盘布局上句点要按着 ⇧ 才打得出来
          modifierFlags.intersection([.command, .option, .control]) == .command else {
      return nil
    }
    // 一直按着时只算第一下
    if isARepeat { return [] }
    return [NSEvent.EventType.keyDown, .keyUp].compactMap {
      NSEvent.keyEvent(
        with: $0,
        location: locationInWindow,
        modifierFlags: [],
        timestamp: timestamp,
        windowNumber: windowNumber,
        context: nil,
        characters: "\u{1b}",
        charactersIgnoringModifiers: "\u{1b}",
        isARepeat: false,
        keyCode: 53
      )
    }
  }
}
