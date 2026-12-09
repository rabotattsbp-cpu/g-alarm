import SwiftUI
import WidgetKit
import ActivityKit
import AlarmKit

@main struct GAlarmWidgets: WidgetBundle {
    var body: some Widget { SnoozeActivity(); QuickAlarmWidget() }
}

struct SnoozeActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: AlarmAttributes<GAlarmMetadata>.self) { context in
            HStack(spacing: 16) {
                Image(systemName: "alarm").font(.title2).foregroundStyle(.cyan)
                VStack(alignment: .leading) {
                    Text(context.attributes.metadata?.label ?? "G Alarm").font(.headline).lineLimit(1)
                    Text("Повторный сигнал").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                remaining(context.state).font(.title2.monospacedDigit()).multilineTextAlignment(.trailing)
            }.padding(16).activityBackgroundTint(Color(red: 0.05, green: 0.08, blue: 0.13)).activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { Image(systemName: "alarm").foregroundStyle(.cyan) }
                DynamicIslandExpandedRegion(.trailing) { remaining(context.state).monospacedDigit() }
                DynamicIslandExpandedRegion(.bottom) { Text(context.attributes.metadata?.label ?? "G Alarm").lineLimit(1) }
            } compactLeading: { Image(systemName: "alarm").foregroundStyle(.cyan) }
              compactTrailing: { remaining(context.state).monospacedDigit().frame(maxWidth: 55) }
              minimal: { Image(systemName: "alarm").foregroundStyle(.cyan) }
        }
    }
    @ViewBuilder private func remaining(_ state: AlarmPresentationState) -> some View {
        switch state.mode {
        case .countdown(let value):
            // Clamp the timer to zero rather than count upward if presentation lingers.
            if value.fireDate > .now { Text(timerInterval: min(value.startDate, value.fireDate)...value.fireDate, countsDown: true) }
            else { Text("0:00") }
        case .paused: Text("Пауза")
        case .alert: Image(systemName: "bell.fill")
        @unknown default: Text("—")
        }
    }
}
