import SwiftUI
import WidgetKit

struct QuickAlarmEntry: TimelineEntry { let date: Date }
struct QuickAlarmProvider: TimelineProvider {
    func placeholder(in context: Context) -> QuickAlarmEntry { .init(date: .now) }
    func getSnapshot(in context: Context, completion: @escaping (QuickAlarmEntry) -> Void) { completion(.init(date: .now)) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<QuickAlarmEntry>) -> Void) { completion(.init(entries: [.init(date: .now)], policy: .never)) }
}
private struct GQuickWidgetContent: View {
    @Environment(\.widgetFamily) private var family
    let title: String
    let symbol: String
    let destination: GAlarmRoute
    var body: some View {
        Group {
            if family == .accessoryCircular {
                ZStack { AccessoryWidgetBackground(); Image(systemName: symbol).font(.title2) }.accessibilityLabel(title)
            } else if family == .accessoryInline {
                Label(title, systemImage: symbol)
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    Image(systemName: symbol).font(.title2).foregroundStyle(.blue)
                    Text("G Alarm").font(.headline)
                    Text(title).font(.caption)
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .containerBackground(for: .widget) { GDesign.widgetBackground }
        .foregroundStyle(.white)
        .widgetURL(destination.url)
    }
}
struct QuickAlarmWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "GAlarmQuick", provider: QuickAlarmProvider()) { _ in
            GQuickWidgetContent(title: "Новый будильник", symbol: "alarm", destination: .new)
        }.configurationDisplayName("Новый будильник").description("Открывает редактор G Alarm.").supportedFamilies([.systemSmall, .accessoryRectangular, .accessoryCircular, .accessoryInline])
    }
}
struct GCommandWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "GAlarmCommand", provider: QuickAlarmProvider()) { _ in
            GQuickWidgetContent(title: "Команда G", symbol: "mic.fill", destination: .command)
        }.configurationDisplayName("Команда G").description("Открывает ввод команды без автоматического включения микрофона.").supportedFamilies([.systemSmall, .accessoryRectangular, .accessoryCircular, .accessoryInline])
    }
}
