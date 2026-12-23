import Cocoa
import FlutterMacOS
import XCTest

class RunnerTests: XCTestCase {

  func testDoesNotTerminateAfterLastWindowClosed() {
    guard let delegate = NSApplication.shared.delegate as? FlutterAppDelegate else {
      XCTFail("Expected NSApplication.shared.delegate to be FlutterAppDelegate")
      return
    }
    XCTAssertFalse(
      delegate.applicationShouldTerminateAfterLastWindowClosed(NSApplication.shared),
      "Hiding the main window to the menu bar must not terminate the app"
    )
  }

  func testReopenRestoresHiddenMainWindow() {
    guard let delegate = NSApplication.shared.delegate as? FlutterAppDelegate else {
      XCTFail("Expected NSApplication.shared.delegate to be FlutterAppDelegate")
      return
    }
    guard let window = delegate.mainFlutterWindow else {
      XCTFail("Expected mainFlutterWindow to exist")
      return
    }

    window.orderOut(nil)
    XCTAssertFalse(window.isVisible)

    let handled = delegate.applicationShouldHandleReopen(
      NSApplication.shared,
      hasVisibleWindows: false
    )
    XCTAssertTrue(handled)
    XCTAssertTrue(window.isVisible)
  }
}
