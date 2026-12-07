import AppKit
import BrioCore
import SwiftUI

@MainActor
enum Labels {
    static func status(_ status: DisplayStatus?) -> String {
        switch status {
        case .unsupported: tr("Pas de HDR", "No HDR")
        case .skipped: tr("Ignoré", "Skipped")
        case .off, nil: tr("Éteint", "Off")
        case .paused: tr("En pause", "Paused")
        case .waiting: tr("Ouverture du HDR…", "Opening HDR…")
        case .unavailable: tr("HDR indisponible", "HDR unavailable")
        case .boosted(let factor): Labels.nits(factor)
        }
    }

    static func pause(_ reason: PauseReason) -> String {
        switch reason {
        case .screensAsleep: tr("En pause : écrans en veille", "Paused: screens asleep")
        case .lowBattery(let p): tr("En pause : batterie à \(p) %", "Paused: battery at \(p)%")
        case .lowPowerMode: tr("En pause : mode économie d’énergie", "Paused: Low Power Mode")
        case .thermal: tr("En pause : le Mac chauffe", "Paused: your Mac is hot")
        }
    }

    static func scope(_ scope: DisplayScope) -> String {
        switch scope {
        case .all: tr("Tous les écrans", "All displays")
        case .builtInOnly: tr("Écran du MacBook uniquement", "MacBook display only")
        case .externalOnly: tr("Écrans externes uniquement", "External displays only")
        }
    }

    static func launch(_ behavior: LaunchBehavior) -> String {
        switch behavior {
        case .launchAndEnable: tr("Ouvrir et activer", "Open and enable")
        case .launchDisabled: tr("Ouvrir sans activer", "Open but don’t enable")
        case .doNotLaunch: tr("Ne pas ouvrir", "Don’t open")
        }
    }

    static func action(_ action: ShortcutAction) -> String {
        switch action {
        case .toggle: tr("Activer / désactiver Brio", "Turn Brio on / off")
        case .brighter: tr("Augmenter la luminosité", "Increase brightness")
        case .dimmer: tr("Diminuer la luminosité", "Decrease brightness")
        case .eclipse: tr("Activer / désactiver Éclipse", "Toggle Eclipse")
        case .ringLight: tr("Allumer / éteindre l’anneau lumineux", "Toggle ring light")
        }
    }

    /// White at full macOS brightness with this table factor.
    static func nits(_ factor: Double) -> String {
        "≈ \(BoostMath.approximateNits(factor: factor)) nits"
    }

    static func openDisplaySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.Displays-Settings.extension") {
            NSWorkspace.shared.open(url)
        }
    }
}

/// A rounded group like System Settings'.
struct Card<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 10) { content }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 12).fill(Color.primary.opacity(0.045)))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.primary.opacity(0.07)))
    }
}

struct StatusChip: View {
    var status: DisplayStatus?
    var body: some View {
        Text(Labels.status(status))
            .font(.system(size: 11, weight: .semibold).monospacedDigit())
            .padding(.horizontal, 7).padding(.vertical, 2)
            .background(Capsule().fill(color.opacity(0.18)))
            .foregroundStyle(color)
    }
    private var color: Color {
        switch status {
        case .boosted: .orange
        case .waiting: .yellow
        case .paused: .blue
        case .unsupported, .skipped: .secondary
        default: .secondary
        }
    }
}
