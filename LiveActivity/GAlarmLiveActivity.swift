import SwiftUI
import WidgetKit
import ActivityKit
import AlarmKit

@main struct GAlarmWidgets: WidgetBundle {
    var body: some Widget { SnoozeActivity(); QuickAlarmWidget(); GCommandWidget() }
}

struct SnoozeActivity: Widget {
    private let accent = Color(red: 0.34, green: 0.68, blue: 0.96)
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: AlarmAttributes<GAlarmMetadata>.self) { context in
            HStack(spacing: 14) {
                statusIcon(context.state).font(.title2).foregroundStyle(accent)
                VStack(alignment: .leading, spacing: 4) {
                    Text(context.attributes.metadata?.label ?? "G Alarm").font(.headline).lineLimit(1)
                    Text(statusTitle(context.state)).font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 4)
                remaining(context.state).font(.title2.monospacedDigit()).multilineTextAlignment(.trailing)
            }
            .padding(16)
            .activityBackgroundTint(Color(red: 0.05, green: 0.08, blue: 0.13))
            .activitySystemActionForegroundColor(.white)
            .widgetURL(GAlarmRoute.home.url)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    statusIcon(context.state).font(.title2).foregroundStyle(accent)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    remaining(context.state).font(.title2.monospacedDigit()).minimumScaleFactor(0.65)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(context.attributes.metadata?.label ?? "G Alarm").font(.headline).lineLimit(1)
                        Text(statusTitle(context.state)).font(.caption).foregroundStyle(.secondary)
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }
            } compactLeading: {
                statusIcon(context.state).foregroundStyle(accent)
            } compactTrailing: {
                remaining(context.state).font(.caption.monospacedDigit()).minimumScaleFactor(0.6).lineLimit(1).frame(maxWidth: 60)
            } minimal: {
                statusIcon(context.state).foregroundStyle(accent)
            }
            .widgetURL(GAlarmRoute.home.url)
            .keylineTint(accent)
        }
    }

    private func statusTitle(_ state: AlarmPresentationState) -> String {
        switch state.mode {
        case .countdown: "До сигнала"
        case .paused: "Отсчёт приостановлен"
        case .alert: "Будильник"
        @unknown default: "G Alarm"
        }
    }
    private func statusIcon(_ state: AlarmPresentationState) -> Image {
        switch state.mode {
        case .countdown: Image(systemName: "timer")
        case .paused: Image(systemName: "pause.circle")
        case .alert: Image(systemName: "bell.fill")
        @unknown default: Image(systemName: "alarm")
        }
    }
    @ViewBuilder private func remaining(_ state: AlarmPresentationState) -> some View {
        switch state.mode {
        case .countdown(let value):
            // System-owned interval. No app timer, network or Activity.request.
            if value.fireDate > .now {
                Text(timerInterval: min(value.startDate, value.fireDate)...value.fireDate, countsDown: true, showsHours: false)
                    .accessibilityLabel("До сигнала")
            } else { Text("0:00") }
        case .paused: Image(systemName: "pause.fill").accessibilityLabel("Пауза")
        case .alert: Image(systemName: "bell.fill").accessibilityLabel("Сигнал")
        @unknown default: Text("—")
        }
    }
}
