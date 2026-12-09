import SwiftUI

struct RingingView: View {
    let alarm: AlarmRecord
    let busy: Bool
    let respond: (Bool) -> Void
    @AppStorage("g.haptics.enabled") private var hapticsEnabled = true
    @State private var feedback = 0
    var body: some View {
        VStack(spacing: 24) {
            Spacer()
            Image(systemName: "bell.fill").font(.system(size: 44)).foregroundStyle(.cyan)
            Text("Будильник").font(.headline).foregroundStyle(.secondary)
            Text(alarm.clockText).font(.system(size: 86, weight: .light, design: .rounded)).monospacedDigit().minimumScaleFactor(0.5).lineLimit(1)
            Text(alarm.label).font(.title2)
            Spacer()
            if let snooze = alarm.snooze {
                Button { feedback += 1; respond(true) } label: { Label("Отложить на \(snooze.title)", systemImage: "clock.arrow.circlepath").frame(maxWidth: .infinity).padding(18) }.buttonStyle(.bordered)
            }
            Button { feedback += 1; respond(false) } label: { Label("Остановить", systemImage: "stop.circle").frame(maxWidth: .infinity).padding(18) }.buttonStyle(.borderedProminent)
        }
        .padding(28).frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(GDesign.ringingSurface)
        .sensoryFeedback(.selection, trigger: feedback) { _, _ in hapticsEnabled }
        .disabled(busy).tint(GDesign.ringingAccent)
    }
}
