import UIKit

@MainActor
final class HapticManager {
    static let shared = HapticManager()

    private let lightGenerator = UIImpactFeedbackGenerator(style: .light)
    private let mediumGenerator = UIImpactFeedbackGenerator(style: .medium)
    private let softGenerator = UIImpactFeedbackGenerator(style: .soft)
    private let selectionGenerator = UISelectionFeedbackGenerator()
    private let notificationGenerator = UINotificationFeedbackGenerator()

    private var lastStreamTick: TimeInterval = 0

    private init() {
        lightGenerator.prepare()
        softGenerator.prepare()
    }

    func streamTick(enabled: Bool) {
        guard enabled else { return }
        let now = Date.timeIntervalSinceReferenceDate
        guard now - lastStreamTick >= 0.085 else { return }
        lastStreamTick = now
        softGenerator.impactOccurred(intensity: 0.42)
    }

    func impact(_ style: UIImpactFeedbackGenerator.FeedbackStyle = .medium, enabled: Bool = true) {
        guard enabled else { return }
        switch style {
        case .light:
            lightGenerator.impactOccurred(intensity: 0.7)
        case .soft:
            softGenerator.impactOccurred(intensity: 0.75)
        default:
            mediumGenerator.impactOccurred(intensity: 0.85)
        }
    }

    func selection(enabled: Bool = true) {
        guard enabled else { return }
        selectionGenerator.selectionChanged()
    }

    func notify(_ type: UINotificationFeedbackGenerator.FeedbackType, enabled: Bool = true) {
        guard enabled else { return }
        notificationGenerator.notificationOccurred(type)
    }
}
