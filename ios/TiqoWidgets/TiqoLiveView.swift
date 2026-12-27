import ActivityKit
import SwiftUI
import WidgetKit

@available(iOS 16.2, *)
private extension TiqoLiveAttributes.ContentState {
  var tint: Color {
    let v = UInt32(truncatingIfNeeded: color)
    return Color(.sRGB, red: Double(v >> 16 & 255) / 255, green: Double(v >> 8 & 255) / 255, blue: Double(v & 255) / 255)
  }

  var range: ClosedRange<Date> { start...max(end ?? .distantFuture, start) }

  static func clock(_ s: Int) -> String {
    s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60)
  }
}

@available(iOS 16.2, *)
private struct Clock: View {
  let s: TiqoLiveAttributes.ContentState

  var body: some View {
    Group {
      if !s.running {
        Text(TiqoLiveAttributes.ContentState.clock(s.held))
      } else if s.end != nil {
        Text(timerInterval: s.range, countsDown: true)
      } else {
        Text(s.start, style: .timer)
      }
    }
    .monospacedDigit()
    .multilineTextAlignment(.trailing)
    .lineLimit(1)
  }
}

@available(iOS 16.2, *)
private struct Bar: View {
  let s: TiqoLiveAttributes.ContentState

  var body: some View {
    Group {
      if s.running, s.end != nil {
        ProgressView(timerInterval: s.range, countsDown: false, label: { EmptyView() }, currentValueLabel: { EmptyView() })
      } else if s.end != nil {
        ProgressView(value: s.fraction)
      }
    }
    .progressViewStyle(.linear)
    .tint(s.tint)
  }
}

@available(iOS 16.2, *)
private struct Mark: View {
  let kind: TiqoLiveAttributes.Kind
  let s: TiqoLiveAttributes.ContentState

  var body: some View {
    Image(systemName: kind == .lesson ? "book.closed.fill" : s.running ? "timer" : "pause.fill")
      .font(.system(size: 15, weight: .semibold))
      .foregroundStyle(s.tint)
  }
}

@available(iOS 16.2, *)
private struct Actions: View {
  let s: TiqoLiveAttributes.ContentState

  var body: some View {
    if #available(iOS 17.0, *) {
      HStack(spacing: 8) {
        if !s.running {
          Button(intent: ResumeFocusIntent()) { label(s.resume, "play.fill", main: true) }
        } else if !s.strict {
          Button(intent: PauseFocusIntent()) { label(s.pause, "pause.fill", main: true) }
        }
        Button(intent: FinishFocusIntent()) { label(s.finish, "stop.fill", main: false) }
      }
      .buttonStyle(.plain)
    }
  }

  private func label(_ text: String, _ icon: String, main: Bool) -> some View {
    Label(text, systemImage: icon)
      .font(.system(size: 14, weight: .semibold))
      .lineLimit(1)
      .frame(maxWidth: .infinity, minHeight: 40)
      .foregroundStyle(main ? Color.black : Color.white)
      .background(main ? Color.white : Color.white.opacity(0.16), in: Capsule())
  }
}

@available(iOS 16.2, *)
struct TiqoLiveView: Widget {
  var body: some WidgetConfiguration {
    ActivityConfiguration(for: TiqoLiveAttributes.self) { context in
      let s = context.state
      VStack(alignment: .leading, spacing: 12) {
        HStack(spacing: 12) {
          Mark(kind: context.attributes.kind, s: s)
          VStack(alignment: .leading, spacing: 2) {
            Text(context.isStale && !s.doneTitle.isEmpty ? s.doneTitle : s.title).font(.system(size: 16, weight: .semibold)).lineLimit(1)
            if !s.sub.isEmpty { Text(s.sub).font(.system(size: 13, weight: .medium)).foregroundStyle(.white.opacity(0.6)).lineLimit(1) }
          }
          Spacer(minLength: 8)
          if !context.isStale { Clock(s: s).font(.system(size: 28, weight: .semibold)).frame(maxWidth: 120, alignment: .trailing) }
        }
        Bar(s: s)
        if context.attributes.kind == .focus, !context.isStale { Actions(s: s) }
      }
      .padding(16)
      .foregroundStyle(.white)
      .activityBackgroundTint(.black)
      .activitySystemActionForegroundColor(.white)
      .widgetURL(Self.link(context.attributes.kind))
    } dynamicIsland: { context in
      let s = context.state
      return DynamicIsland {
        DynamicIslandExpandedRegion(.leading) {
          HStack(spacing: 8) {
            Mark(kind: context.attributes.kind, s: s)
            Text(s.title).font(.system(size: 15, weight: .semibold)).lineLimit(1)
          }
          .padding(.leading, 4)
        }
        DynamicIslandExpandedRegion(.trailing) {
          Clock(s: s).font(.system(size: 22, weight: .semibold)).frame(maxWidth: 96, alignment: .trailing).padding(.trailing, 4)
        }
        DynamicIslandExpandedRegion(.bottom) {
          VStack(alignment: .leading, spacing: 10) {
            if !s.sub.isEmpty { Text(s.sub).font(.system(size: 13, weight: .medium)).foregroundStyle(.white.opacity(0.6)).lineLimit(1) }
            Bar(s: s)
            if context.attributes.kind == .focus { Actions(s: s) }
          }
          .padding(.horizontal, 4)
        }
      } compactLeading: {
        Mark(kind: context.attributes.kind, s: s)
      } compactTrailing: {
        Clock(s: s).font(.system(size: 14, weight: .semibold)).frame(maxWidth: 52)
      } minimal: {
        Mark(kind: context.attributes.kind, s: s)
      }
      .keylineTint(s.tint)
      .widgetURL(Self.link(context.attributes.kind))
    }
  }

  static func link(_ kind: TiqoLiveAttributes.Kind) -> URL? {
    URL(string: kind == .focus ? "tiqo://focus?homeWidget" : "tiqo://calendar?homeWidget")
  }
}
