import ActivityKit
import SwiftUI
import WidgetKit

@main
struct WalnutActivityBundle: WidgetBundle {
  var body: some Widget {
    WalnutActivityWidget()
  }
}

struct WalnutActivityWidget: Widget {
  private let entryURL = URL(string: "nuclearledger://quick-entry")!

  var body: some WidgetConfiguration {
    ActivityConfiguration(for: WalnutActivityAttributes.self) { context in
      HStack(spacing: 12) {
        pet(context.state, size: 48)
        VStack(alignment: .leading, spacing: 4) {
          Text("核桃陪你记账").font(.headline)
          Text("\(context.state.stageName) · 成长 \(context.state.growth)/60")
            .font(.subheadline)
          Text("本次已记 \(context.state.entries) 笔 · 点此记一笔")
            .font(.caption)
        }
        Spacer(minLength: 0)
      }
      .padding(16)
      .activityBackgroundTint(Color(red: 0.98, green: 0.95, blue: 0.87))
      .activitySystemActionForegroundColor(.brown)
      .foregroundStyle(Color(red: 0.30, green: 0.22, blue: 0.15))
      .widgetURL(entryURL)
    } dynamicIsland: { context in
      DynamicIsland {
        DynamicIslandExpandedRegion(.leading) {
          pet(context.state, size: 40)
        }
        DynamicIslandExpandedRegion(.trailing) {
          Text("本次 \(context.state.entries) 笔")
            .font(.caption).monospacedDigit()
        }
        DynamicIslandExpandedRegion(.bottom) {
          VStack(alignment: .leading, spacing: 8) {
            HStack {
              Text("\(context.state.stageName) · \(context.state.growth)/60")
              Spacer()
              Link("记一笔 ›", destination: entryURL)
            }
            .font(.subheadline)
            ProgressView(value: Double(context.state.growth), total: 60)
              .tint(.green)
          }
          .padding(.bottom, 6)
        }
      } compactLeading: {
        pet(context.state, size: 22)
      } compactTrailing: {
        Text("\(context.state.growth)").font(.caption).monospacedDigit()
          .accessibilityLabel("成长值 \(context.state.growth)")
      } minimal: {
        pet(context.state, size: 20)
      }
      .widgetURL(entryURL)
      .keylineTint(.green)
    }
  }

  private func pet(_ state: WalnutActivityAttributes.ContentState, size: CGFloat) -> some View {
    Image("walnut-\(state.stage)-\(Int(size))")
      .resizable()
      .scaledToFit()
      .frame(width: size, height: size)
      .accessibilityLabel(state.stageName)
  }
}
