import ActivityKit
import Foundation

@available(iOS 16.2, *)
struct WalnutActivityAttributes: ActivityAttributes {
  struct ContentState: Codable, Hashable {
    var stage: String
    var growth: Int
    var entries: Int

    var stageName: String {
      switch stage {
      case "cracked": return "破壳"
      case "leaves": return "长叶"
      case "sapling": return "小树"
      case "tree": return "大树"
      default: return "核桃"
      }
    }
  }

  var initialCount: Int
}
