import AppKit

struct Accessibility {
  static var allowed: Bool { AXIsProcessTrustedWithOptions(nil) }

  /// The test host walks the same code paths as the app - `enqueue`, `paste` -
  /// and the system dialog is not a window this process controls, so it would
  /// take over the screen of whoever is running the tests.
  static var isRunningTests: Bool {
    // Three signals, because no single one covers both kinds of test run at the
    // moment the app finishes launching:
    // - the environment variable is set on a unit-test host before it starts,
    //   which matters because the test bundle is not necessarily loaded yet when
    //   `applicationDidFinishLaunching` asks;
    // - the class is visible once that bundle is in;
    // - UI tests launch the app as a separate process, where neither holds, so
    //   the launch argument is the only signal.
    ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
      || NSClassFromString("XCTestCase") != nil
      || AppDelegate.isTesting
  }

  /// Whether `check()` would put the system dialog on screen right now.
  ///
  /// Split out of `check()` so a test can assert the answer instead of asserting
  /// that the ingredients exist: the dialog is not a window this process owns, so
  /// there is nothing else to observe once it has been shown.
  static var wouldPrompt: Bool { !allowed && !isRunningTests }

  /// Shows the system's accessibility permission dialog when the permission is
  /// missing (decision D14, AC-G-4).
  ///
  /// Passing the prompt option is also what puts clipb into the list in System
  /// Settings, so without this call there is no switch for the user to turn on.
  static func check() {
    guard wouldPrompt else {
      return
    }

    let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true]
    _ = AXIsProcessTrustedWithOptions(options as CFDictionary)
  }
}
