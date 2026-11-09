import Flutter
import UIKit
import XCTest
import ActivityKit
@testable import Runner

class RunnerTests: XCTestCase {

  @MainActor
  func testQuickEntryURLIsValidatedAndConsumedOnce() async {
    let bridge = WalnutLiveActivityBridge()
    XCTAssertFalse(bridge.open(URL(string: "https://example.com/quick-entry")!))
    XCTAssertFalse(bridge.open(URL(string: "nuclearledger://other")!))
    XCTAssertTrue(bridge.open(URL(string: "nuclearledger://quick-entry")!))
    let first = await invoke(bridge, "takeQuickEntry")
    let second = await invoke(bridge, "takeQuickEntry")
    XCTAssertEqual(first as? Bool, true)
    XCTAssertEqual(second as? Bool, false)
  }

  @MainActor
  func testLiveActivityStartsUpdatesAndEndsWithoutAutomaticRestart() async throws {
    guard #available(iOS 16.2, *) else { throw XCTSkip("需要 iOS 16.2") }
    guard ActivityAuthorizationInfo().areActivitiesEnabled else {
      throw XCTSkip("模拟器实时活动权限已关闭")
    }
    let bridge = WalnutLiveActivityBridge()
    _ = await invoke(bridge, "end")
    let initial: [String: Any] = ["stage": "seed", "growth": 3, "count": 7]
    _ = await invoke(bridge, "update", arguments: initial)
    XCTAssertTrue(Activity<WalnutActivityAttributes>.activities.isEmpty)
    let result = await invoke(bridge, "start", arguments: initial)
    XCTAssertNil(result as? FlutterError)
    let activity = try XCTUnwrap(Activity<WalnutActivityAttributes>.activities.first)
    XCTAssertEqual(activity.content.state.stage, "seed")
    XCTAssertEqual(activity.content.state.entries, 0)
    let receivedUpdate = expectation(description: "ActivityKit publishes updated growth")
    let observation = Task { @MainActor in
      for await content in activity.contentUpdates {
        if content.state.growth == 5 && content.state.entries == 2 {
          receivedUpdate.fulfill()
          break
        }
      }
    }
    defer { observation.cancel() }
    let updated: [String: Any] = ["stage": "cracked", "growth": 5, "count": 9]
    _ = await invoke(bridge, "update", arguments: updated)
    await fulfillment(of: [receivedUpdate], timeout: 10)
    let current = try XCTUnwrap(Activity<WalnutActivityAttributes>.activities.first)
    XCTAssertEqual(current.id, activity.id)
    XCTAssertEqual(current.content.state.growth, 5)
    XCTAssertEqual(current.content.state.entries, 2)
    _ = await invoke(bridge, "end")
    _ = await invoke(bridge, "update", arguments: updated)
    let status = await invoke(bridge, "status") as? [String: Bool]
    XCTAssertEqual(status?["active"], false)
  }

  @MainActor
  func testInvalidPetCannotStartActivity() async {
    let bridge = WalnutLiveActivityBridge()
    let result = await invoke(
      bridge, "start", arguments: ["stage": "unknown", "growth": -1, "count": 0])
    XCTAssertEqual((result as? FlutterError)?.code, "invalid")
  }

  @MainActor
  private func invoke(
    _ bridge: WalnutLiveActivityBridge, _ method: String, arguments: Any? = nil
  ) async -> Any? {
    await withCheckedContinuation { continuation in
      Task { @MainActor in
        await bridge.handle(FlutterMethodCall(methodName: method, arguments: arguments)) {
          continuation.resume(returning: $0)
        }
      }
    }
  }

}
