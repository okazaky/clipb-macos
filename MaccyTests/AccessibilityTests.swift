import XCTest

@testable import Maccy

// `Accessibility.check()` asks the system to show the permission dialog, which is
// a window this process does not own and cannot dismiss. A test run must never
// reach that call, so the suppression it relies on is pinned here.
class AccessibilityTests: XCTestCase {
  // The signal has to be readable at `applicationDidFinishLaunching`, which can
  // run before the test bundle is loaded - so the class lookup alone is not
  // enough, and this environment variable is what covers that window.
  func testTheUnitTestHostIsIdentifiableFromItsEnvironment() {
    XCTAssertNotNil(
      ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"],
      "without this, launching the test host can put the permission dialog on screen"
    )
  }

  // Belt and braces: once the bundle is in, the class lookup works too.
  func testTheTestBundleIsLoadedIntoThisProcess() {
    XCTAssertNotNil(NSClassFromString("XCTestCase"))
  }

  // The two above only say the signals are readable. This one says the suppression
  // actually reads them, which is the part that keeps the dialog off the screen.
  func testTheRunIsRecognisedAsATestRun() {
    XCTAssertTrue(
      Accessibility.isRunningTests,
      "the suppression cannot fire if the run is not recognised as a test run"
    )
  }

  // The conclusion, stated directly: whatever the accessibility permission happens
  // to be on this machine, a test run must not reach the prompt.
  //
  // On a machine where the permission is already granted `allowed` is true and this
  // would hold either way - which is why the assertion above exists as well.
  func testCheckWouldNotPromptDuringATestRun() {
    XCTAssertFalse(
      Accessibility.wouldPrompt,
      "check() would show the system permission dialog during a test run"
    )
  }
}
