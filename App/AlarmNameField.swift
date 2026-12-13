import SwiftUI
import UIKit

/// A stable UIKit first responder for the alarm draft name.
/// The field and clear control are created once per editor, not reconstructed
/// when focus or emptiness changes. No test-only input path.
struct AlarmNameField: UIViewRepresentable {
    @Binding var text: String
    @Environment(\.isEnabled) private var isEnabled

    final class Control: UIView {
        let field = UITextField()
        let clear = UIButton(type: .system)

        override init(frame: CGRect) {
            super.init(frame: frame)
            isAccessibilityElement = false
            field.translatesAutoresizingMaskIntoConstraints = false
            clear.translatesAutoresizingMaskIntoConstraints = false
            field.font = UIFont.preferredFont(forTextStyle: .headline)
            field.adjustsFontForContentSizeCategory = true
            field.textColor = .label
            field.placeholder = "Будильник"
            field.accessibilityIdentifier = "g.editor.name"
            field.accessibilityLabel = "Название будильника"
            field.autocorrectionType = .no
            field.spellCheckingType = .no
            field.autocapitalizationType = .none
            field.returnKeyType = .done
            field.clearButtonMode = .never
            field.setContentHuggingPriority(.defaultLow, for: .horizontal)
            field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            clear.setImage(UIImage(systemName: "xmark",
                                   withConfiguration: UIImage.SymbolConfiguration(pointSize: 12, weight: .semibold)),
                           for: .normal)
            clear.tintColor = .secondaryLabel
            clear.accessibilityIdentifier = "g.editor.name.clear"
            clear.accessibilityLabel = "Очистить название"
            clear.isAccessibilityElement = true
            clear.isHidden = true
            addSubview(field)
            addSubview(clear)
            // Reserve the trailing slot even when empty. Clearing does not
            // resize or replace the focused text input.
            NSLayoutConstraint.activate([
                field.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
                field.trailingAnchor.constraint(equalTo: clear.leadingAnchor),
                field.topAnchor.constraint(equalTo: topAnchor, constant: 12),
                field.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -12),
                clear.trailingAnchor.constraint(equalTo: trailingAnchor),
                clear.centerYAnchor.constraint(equalTo: centerYAnchor),
                clear.widthAnchor.constraint(equalToConstant: 44),
                clear.heightAnchor.constraint(equalToConstant: 44)
            ])
        }

        required init?(coder: NSCoder) { nil }

        override var intrinsicContentSize: CGSize {
            CGSize(width: UIView.noIntrinsicMetric,
                   height: max(44, (field.font?.lineHeight ?? 20).rounded(.up) + 24))
        }

        func refreshClear() {
            let hidden = !field.isFirstResponder
            let enabled = field.isEnabled && !(field.text ?? "").isEmpty
            if clear.isHidden != hidden { clear.isHidden = hidden }
            if clear.isEnabled != enabled { clear.isEnabled = enabled }
        }
    }

    final class Coordinator: NSObject, UITextFieldDelegate {
        var parent: AlarmNameField
        weak var control: Control?

        init(_ parent: AlarmNameField) { self.parent = parent }

        @objc func changed(_ sender: UITextField) {
            let value = sender.text ?? ""
            if parent.text != value { parent.text = value }
            control?.refreshClear()
        }

        @objc func clearName() {
            guard let control, control.field.isEnabled, control.field.isFirstResponder else { return }
            control.field.unmarkText()
            control.field.text = ""
            // A real user action follows the same binding as keyboard edits.
            control.field.sendActions(for: .editingChanged)
        }

        func textFieldDidBeginEditing(_ textField: UITextField) { control?.refreshClear() }
        func textFieldDidEndEditing(_ textField: UITextField) {
            // Publish the final committed native value before the editor saves.
            changed(textField)
        }
        func textFieldShouldReturn(_ textField: UITextField) -> Bool {
            textField.resignFirstResponder()
            return true
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> Control {
        let control = Control(frame: .zero)
        context.coordinator.control = control
        control.field.text = text
        control.field.isEnabled = isEnabled
        control.field.delegate = context.coordinator
        control.field.addTarget(context.coordinator, action: #selector(Coordinator.changed(_:)), for: .editingChanged)
        control.clear.addTarget(context.coordinator, action: #selector(Coordinator.clearName), for: .touchUpInside)
        return control
    }

    func updateUIView(_ control: Control, context: Context) {
        context.coordinator.parent = self
        let field = control.field
        if field.isEnabled != isEnabled {
            if !isEnabled { field.resignFirstResponder() }
            field.isEnabled = isEnabled
        }
        // While editing, the native buffer owns the text. SwiftUI may deliver
        // a render snapshot older than the latest editingChanged event.
        // Never write that snapshot back into the active responder or reset
        // its caret/IME. This draft has no other writer during name editing.
        if !field.isFirstResponder && field.markedTextRange == nil && field.text != text {
            field.text = text
        }
        control.refreshClear()
        // Dynamic Type affects intrinsic size, not each keystroke. Avoid
        // invalidating the whole editor layout on every binding update.
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: Control, context: Context) -> CGSize? {
        guard let width = proposal.width, width.isFinite else { return nil }
        return CGSize(width: width, height: uiView.intrinsicContentSize.height)
    }

    static func dismantleUIView(_ control: Control, coordinator: Coordinator) {
        control.field.delegate = nil
        control.field.removeTarget(coordinator, action: #selector(Coordinator.changed(_:)), for: .editingChanged)
        control.clear.removeTarget(coordinator, action: #selector(Coordinator.clearName), for: .touchUpInside)
        control.field.resignFirstResponder()
        coordinator.control = nil
    }
}
