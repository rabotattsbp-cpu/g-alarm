import SwiftUI
import WidgetKit
struct QuickAlarmEntry: TimelineEntry { let date: Date }
struct QuickAlarmProvider: TimelineProvider {
    func placeholder(in context: Context) -> QuickAlarmEntry { .init(date: .now) }
    func getSnapshot(in context: Context, completion: @escaping (QuickAlarmEntry) -> Void) { completion(.init(date: .now)) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<QuickAlarmEntry>) -> Void) { completion(.init(entries: [.init(date: .now)], policy: .never)) }
}
struct QuickAlarmWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "GAlarmQuick", provider: QuickAlarmProvider()) { _ in
            VStack(alignment: .leading, spacing: 6) { Image(systemName: "alarm").font(.title2).foregroundStyle(.blue); Text("G Alarm").font(.headline); Text("Новый будильник").font(.caption) }
                .containerBackground(for: .widget) { Color(red: 0.06, green: 0.11, blue: 0.18) }.foregroundStyle(.white)
                .widgetURL(URL(string: "galarm://new"))
        }.configurationDisplayName("Новый будильник").description("Открывает редактор G Alarm.").supportedFamilies([.systemSmall, .accessoryRectangular])
    }
}
