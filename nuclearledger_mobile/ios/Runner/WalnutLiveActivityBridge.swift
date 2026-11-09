import ActivityKit
import Flutter
import UIKit

@MainActor
final class WalnutLiveActivityBridge {
  static let shared = WalnutLiveActivityBridge()
  private var channel: FlutterMethodChannel?
  private var pendingQuickEntry = false
  private var pendingOperation: Task<Void, Never>?

  func register(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(
      name: "nuclearledger/walnut_live_activity", binaryMessenger: messenger)
    self.channel = channel
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self else { return }
      let previous = self.pendingOperation
      self.pendingOperation = Task { @MainActor in
        await previous?.value
        await self.handle(call, result: result)
      }
    }
  }

  @discardableResult
  func open(_ url: URL) -> Bool {
    guard url.scheme == "nuclearledger", url.host == "quick-entry" else { return false }
    pendingQuickEntry = true
    channel?.invokeMethod("quickEntry", arguments: nil)
    return true
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) async {
    if call.method == "takeQuickEntry" {
      let pending = pendingQuickEntry
      pendingQuickEntry = false
      result(pending)
      return
    }
    guard #available(iOS 16.2, *) else {
      if call.method == "status" {
        result(["supported": false, "enabled": false, "active": false])
      } else if call.method == "update" || call.method == "end" {
        result(nil)
      } else {
        result(FlutterError(code: "unsupported", message: "需要 iOS 16.2", details: nil))
      }
      return
    }
    let activities = Activity<WalnutActivityAttributes>.activities.filter {
      $0.activityState == .active || $0.activityState == .stale
    }
    switch call.method {
    case "status":
      result([
        "supported": true,
        "enabled": ActivityAuthorizationInfo().areActivitiesEnabled,
        "active": !activities.isEmpty,
      ])
    case "end":
      for activity in Activity<WalnutActivityAttributes>.activities {
        await activity.end(nil, dismissalPolicy: .immediate)
      }
      result(nil)
    case "start", "update":
      guard let args = call.arguments as? [String: Any],
            let stage = args["stage"] as? String,
            ["seed", "cracked", "leaves", "sapling", "tree"].contains(stage),
            let growth = args["growth"] as? Int, (0...60).contains(growth),
            let count = args["count"] as? Int, count >= 0 else {
        result(FlutterError(code: "invalid", message: "核桃状态无效", details: nil))
        return
      }
      if let activity = activities.first {
        let state = WalnutActivityAttributes.ContentState(
          stage: stage, growth: growth,
          entries: max(0, count - activity.attributes.initialCount))
        await activity.update(ActivityContent(state: state, staleDate: nil))
        for duplicate in activities.dropFirst() {
          await duplicate.end(nil, dismissalPolicy: .immediate)
        }
        result(nil)
      } else if call.method == "update" {
        result(nil)
      } else {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else {
          result(FlutterError(code: "disabled", message: "实时活动已关闭", details: nil))
          return
        }
        guard UIApplication.shared.applicationState == .active else {
          result(FlutterError(code: "background", message: "请在前台开启", details: nil))
          return
        }
        do {
          let state = WalnutActivityAttributes.ContentState(
            stage: stage, growth: growth, entries: 0)
          _ = try Activity.request(
            attributes: WalnutActivityAttributes(initialCount: count),
            content: ActivityContent(state: state, staleDate: nil), pushType: nil)
          result(nil)
        } catch {
          result(FlutterError(code: "requestFailed", message: error.localizedDescription, details: nil))
        }
      }
    default:
      result(FlutterMethodNotImplemented)
    }
  }
}
