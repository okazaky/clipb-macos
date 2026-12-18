import XCTest

@testable import Maccy

// `History.searchQuery` runs every keystroke through a `Throttler(minimumDelay: 0.2)`,
// so this class - not `Search` - is what decides whether typing in the panel feels
// immediate (AC-F4-2 asks for 100ms).
class ThrottlerTests: XCTestCase {
  // The class documents itself as running the block at once when more than
  // `minimumDelay` has passed since the previous run, and only delaying it when the
  // caller is typing quickly. That is the branch this pins.
  @MainActor
  func testTheFirstCallAfterAnIdlePeriodRunsImmediately() {
    let throttler = Throttler(minimumDelay: 0.2)
    let ran = expectation(description: "block ran")

    let started = Date()
    throttler.throttle { ran.fulfill() }
    wait(for: [ran], timeout: 1)

    let milliseconds = Date().timeIntervalSince(started) * 1000
    print("AC-F4-2 throttler first keystroke: \(String(format: "%.1f", milliseconds))ms")
    XCTAssertLessThan(
      milliseconds, 100,
      "the first keystroke waited \(milliseconds)ms, so the panel cannot answer within 100ms"
    )
  }

  // The other half of the contract: while the user is still typing, the work is
  // coalesced instead of running once per character.
  @MainActor
  func testASecondCallWhileTypingIsDelayedAndOnlyTheLastOneRuns() {
    let throttler = Throttler(minimumDelay: 0.2)
    let first = expectation(description: "first block ran")
    throttler.throttle { first.fulfill() }
    wait(for: [first], timeout: 1)

    var ranSuperseded = false
    let last = expectation(description: "last block ran")
    throttler.throttle { ranSuperseded = true }
    throttler.throttle { last.fulfill() }
    wait(for: [last], timeout: 1)

    XCTAssertFalse(ranSuperseded, "a superseded keystroke still did its work")
  }
}
