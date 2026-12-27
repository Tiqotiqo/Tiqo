import SwiftUI
import UIKit
import WidgetKit

let tiqoGroup = "group.app.inlitx.tiqo"

struct DayImage: TimelineEntry {
  let date: Date
  let image: UIImage?
}

struct DayProvider: TimelineProvider {
  let kind: String

  private func entry(_ date: Date) -> DayImage {
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_US_POSIX")
    f.dateFormat = "yyyyMMdd"
    let path = UserDefaults(suiteName: tiqoGroup)?.string(forKey: "w_\(kind)_\(f.string(from: date))")
    return DayImage(date: date, image: path.flatMap(UIImage.init(contentsOfFile:)))
  }

  func placeholder(in context: Context) -> DayImage { DayImage(date: Date(), image: nil) }

  func getSnapshot(in context: Context, completion: @escaping (DayImage) -> Void) { completion(entry(Date())) }

  func getTimeline(in context: Context, completion: @escaping (Timeline<DayImage>) -> Void) {
    let now = Date()
    let next = Calendar.current.startOfDay(for: now.addingTimeInterval(86_400))
    completion(Timeline(entries: [entry(now), entry(next)], policy: .after(next.addingTimeInterval(86_400))))
  }
}

struct DayView: View {
  let entry: DayImage
  let link: String

  var body: some View {
    Group {
      if let image = entry.image {
        Image(uiImage: image).resizable().scaledToFill()
      } else {
        Text("Tiqotiqo").font(.system(size: 15, weight: .semibold)).foregroundStyle(.secondary)
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .widgetURL(URL(string: "tiqo://\(link)?homeWidget"))
    .plainBackground()
  }
}

private extension View {
  @ViewBuilder
  func plainBackground() -> some View {
    if #available(iOS 17.0, *) {
      containerBackground(Color(uiColor: .secondarySystemGroupedBackground), for: .widget)
    } else {
      background(Color(uiColor: .secondarySystemGroupedBackground))
    }
  }
}

private func day(_ kind: String, _ id: String, _ link: String, _ name: LocalizedStringKey, _ about: LocalizedStringKey, _ sizes: [WidgetFamily]) -> some WidgetConfiguration {
  StaticConfiguration(kind: id, provider: DayProvider(kind: kind)) { DayView(entry: $0, link: link) }
    .configurationDisplayName(name)
    .description(about)
    .supportedFamilies(sizes)
    .contentMarginsDisabled()
}

struct TodayWidget: Widget {
  var body: some WidgetConfiguration { day("today", "TodayWidget", "today", "Today", "Today's tasks at a glance.", [.systemMedium]) }
}

struct WeekWidget: Widget {
  var body: some WidgetConfiguration { day("week", "WeekWidget", "calendar", "Week", "The next 7 days at a glance.", [.systemMedium]) }
}

struct FocusWidget: Widget {
  var body: some WidgetConfiguration { day("focus", "FocusWidget", "focus", "Focus", "Your focus time for the day.", [.systemSmall]) }
}

struct CountdownWidget: Widget {
  var body: some WidgetConfiguration { day("countdown", "CountdownWidget", "countdowns", "Countdown", "The days left until your date.", [.systemSmall]) }
}

@main
struct TiqoWidgetsBundle: WidgetBundle {
  var body: some Widget {
    TodayWidget()
    WeekWidget()
    FocusWidget()
    CountdownWidget()
    if #available(iOS 16.2, *) { TiqoLiveView() }
  }
}
