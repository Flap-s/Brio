import AppKit
import BrioCore
import SwiftUI

/// The panel that opens from the menu bar.
struct MenuView: View {
    @ObservedObject var prefs = Preferences.shared
    @ObservedObject var engine = BrightnessEngine.shared
    @ObservedObject var localization = Localization.shared
    @ObservedObject var updater = Updater.shared
    var openSettings: () -> Void = {}
    var quit: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            if !engine.hasCompatibleDisplay {
                noDisplay
            } else {
                levels
            }
            Divider()
            eclipse
            ringLight
            if engine.colorConflict {
                Label(tr("Une autre app modifie sans cesse les couleurs de l’écran. Quittez-la pour que Brio fonctionne correctement.",
                         "Another app keeps changing the display colors. Quit it so Brio can work properly."),
                      systemImage: "exclamationmark.triangle.fill")
                    .font(.caption).foregroundStyle(.orange)
            }
            let conflicts = Conflicts.running()
            if !conflicts.isEmpty {
                Label(tr("\(conflicts.joined(separator: ", ")) est ouvert et peut entrer en conflit avec Brio.",
                         "\(conflicts.joined(separator: ", ")) is running and may conflict with Brio."),
                      systemImage: "exclamationmark.triangle.fill")
                    .font(.caption).foregroundStyle(.orange)
            }
            if let release = updater.availableRelease, !UpdateKeys.autoInstall {
                Button {
                    Task { await updater.install() }
                } label: {
                    Label(tr("Installer Brio \(release.version?.description ?? release.tagName)", "Install Brio \(release.version?.description ?? release.tagName)"),
                          systemImage: "arrow.down.circle.fill")
                }
                .buttonStyle(.borderless)
            }
            Divider()
            HStack {
                Button(tr("Réglages…", "Settings…"), action: openSettings)
                Spacer()
                Button(tr("Quitter", "Quit"), action: quit)
            }
            .buttonStyle(.borderless)
        }
        .padding(16)
        .frame(width: 320)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var header: some View {
        HStack(spacing: 10) {
            ZStack {
                Circle().fill(prefs.enabled ? Color.orange.gradient : Color.gray.opacity(0.35).gradient)
                Image(systemName: prefs.enabled ? "sun.max.fill" : "sun.min").foregroundStyle(.white)
                    .font(.system(size: 17, weight: .bold))
            }
            .frame(width: 34, height: 34)
            VStack(alignment: .leading, spacing: 1) {
                Text("Brio").font(.headline)
                Text(subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            Toggle("", isOn: $prefs.enabled).toggleStyle(.switch).labelsHidden().controlSize(.large)
                .disabled(!engine.hasCompatibleDisplay)
        }
    }

    private var subtitle: String {
        if let reason = engine.pauseReason, prefs.enabled { return Labels.pause(reason) }
        guard prefs.enabled else { return tr("Luminosité standard", "Standard brightness") }
        let factors = engine.status.values.compactMap { if case .boosted(let f) = $0 { f } else { nil } }
        if let best = factors.max() {
            return tr("Lumière ×", "Light ×") + String(format: "%.1f", BoostMath.luminanceGain(tableFactor: best)) + " · " + Labels.nits(best)
        }
        return tr("Ouverture du HDR…", "Opening HDR…")
    }

    @ViewBuilder private var levels: some View {
        let boostable = engine.displays.filter { $0.supportsBoost }
        if prefs.syncLevels || boostable.count <= 1 {
            LevelSlider(title: tr("Luminosité maximale", "Maximum brightness"), value: $prefs.level, ceiling: prefs.ceiling)
        } else {
            ForEach(boostable) { display in
                LevelSlider(title: display.name, value: Binding(
                    get: { prefs.level(for: display) }, set: { prefs.setLevel($0, for: display) }), ceiling: prefs.ceiling)
            }
        }
        if engine.displays.count > 1 || engine.displays.contains(where: { !$0.supportsBoost }) {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(engine.displays) { display in
                    HStack {
                        Image(systemName: display.isBuiltIn ? "laptopcomputer" : "display").frame(width: 18)
                        Text(display.name).lineLimit(1)
                        Spacer()
                        StatusChip(status: engine.status[display.id])
                    }
                    .font(.callout)
                }
            }
        }
    }

    private var noDisplay: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(tr("Aucun écran HDR compatible", "No compatible HDR display"), systemImage: "display.trianglebadge.exclamationmark")
                .font(.callout.weight(.semibold))
            Text(tr("Brio fonctionne sur les écrans Liquid Retina XDR, Pro Display XDR et Studio Display XDR. Sur un écran XDR, choisissez un préréglage « XDR » (1600 nits) dans Réglages Système › Écrans.",
                    "Brio works on Liquid Retina XDR, Pro Display XDR and Studio Display XDR screens. On an XDR screen, pick an “XDR” (1600 nits) preset in System Settings › Displays."))
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Button(tr("Ouvrir les réglages Écrans", "Open Displays settings")) { Labels.openDisplaySettings() }
                .controlSize(.small)
        }
    }

    private var eclipse: some View {
        VStack(alignment: .leading, spacing: 6) {
            SwitchRow(title: tr("Éclipse", "Eclipse"), detail: tr("Plus sombre que le minimum", "Darker than the minimum"),
                      symbol: "moon.fill", isOn: $prefs.eclipseEnabled)
            if prefs.eclipseEnabled {
                Slider(value: Binding(get: { 1 - prefs.eclipseLevel }, set: { prefs.eclipseLevel = 1 - $0 }), in: 0...0.9)
                    .controlSize(.small)
            }
        }
    }

    private var ringLight: some View {
        VStack(alignment: .leading, spacing: 6) {
            SwitchRow(title: tr("Anneau lumineux", "Ring light"), detail: tr("Éclaire votre visage en visio", "Lights your face in video calls"),
                      symbol: "circle.dashed.inset.filled", isOn: $prefs.ringLightEnabled)
            if prefs.ringLightEnabled {
                HStack {
                    Image(systemName: "line.3.horizontal").foregroundStyle(.secondary)
                    Slider(value: $prefs.ringThickness, in: 16...220).controlSize(.small)
                }
                HStack {
                    Image(systemName: "thermometer.sun").foregroundStyle(.secondary)
                    Slider(value: $prefs.ringKelvin, in: 2700...6500).controlSize(.small)
                }
            }
        }
    }
}

struct LevelSlider: View {
    var title: String
    @Binding var value: Double
    var ceiling: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title).font(.callout).lineLimit(1)
                Spacer()
                let factor = BoostMath.targetFactor(level: value, ceiling: ceiling)
                Text(Labels.nits(factor)).font(.callout.monospacedDigit()).foregroundStyle(.secondary)
            }
            HStack(spacing: 8) {
                Image(systemName: "sun.min").foregroundStyle(.secondary)
                Slider(value: $value, in: 0...1)
                Image(systemName: "sun.max.fill").foregroundStyle(.orange)
            }
        }
    }
}

struct SwitchRow: View {
    var title: String
    var detail: String
    var symbol: String
    @Binding var isOn: Bool

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: symbol).frame(width: 20).foregroundStyle(isOn ? Color.orange : Color.secondary)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Toggle("", isOn: $isOn).toggleStyle(.switch).labelsHidden().controlSize(.small)
        }
    }
}
