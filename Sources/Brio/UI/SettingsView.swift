import AppKit
import BrioCore
import SwiftUI

enum SettingsTab: String, CaseIterable, Identifiable {
    case general, displays, automations, eclipse, shortcuts, updates, about
    var id: String { rawValue }

    var title: String {
        switch self {
        case .general: tr("Général", "General")
        case .displays: tr("Écrans", "Displays")
        case .automations: tr("Automatisations", "Automations")
        case .eclipse: tr("Éclipse et anneau", "Eclipse & ring light")
        case .shortcuts: tr("Raccourcis", "Shortcuts")
        case .updates: tr("Mises à jour", "Updates")
        case .about: tr("À propos", "About")
        }
    }

    var symbol: String {
        switch self {
        case .general: "gearshape"
        case .displays: "display.2"
        case .automations: "bolt.badge.clock"
        case .eclipse: "moon.circle"
        case .shortcuts: "keyboard"
        case .updates: "arrow.down.circle"
        case .about: "info.circle"
        }
    }
}

@MainActor
final class SettingsNavigation: ObservableObject {
    static let shared = SettingsNavigation()
    @Published var tab: SettingsTab = .general
}

struct SettingsView: View {
    @ObservedObject var navigation = SettingsNavigation.shared
    @ObservedObject var localization = Localization.shared

    var body: some View {
        NavigationSplitView {
            List(SettingsTab.allCases, selection: Binding(get: { navigation.tab }, set: { if let t = $0 { navigation.tab = t } })) { tab in
                Label(tab.title, systemImage: tab.symbol).tag(tab)
            }
            .navigationSplitViewColumnWidth(210)
        } detail: {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(navigation.tab.title).font(.title2.weight(.semibold))
                    switch navigation.tab {
                    case .general: GeneralPane()
                    case .displays: DisplaysPane()
                    case .automations: AutomationsPane()
                    case .eclipse: EclipsePane()
                    case .shortcuts: ShortcutsPane()
                    case .updates: UpdatesPane()
                    case .about: AboutPane()
                    }
                }
                .padding(24)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .frame(minWidth: 760, minHeight: 520)
    }
}

private struct Row<Trailing: View>: View {
    var title: String
    var detail: String?
    @ViewBuilder var trailing: Trailing
    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                if let detail { Text(detail).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
            }
            Spacer(minLength: 12)
            trailing
        }
    }
}

struct GeneralPane: View {
    @ObservedObject var prefs = Preferences.shared
    @ObservedObject var localization = Localization.shared

    var body: some View {
        Card {
            Row(title: tr("Activer Brio", "Enable Brio"), detail: tr("Jusqu’à ≈ 1200 nits au lieu de 500 sur les écrans XDR.", "Up to ≈ 1200 nits instead of 500 on XDR displays.")) {
                Toggle("", isOn: $prefs.enabled).toggleStyle(.switch).labelsHidden()
            }
            Divider()
            LevelSlider(title: tr("Luminosité maximale", "Maximum brightness"), value: $prefs.level, ceiling: prefs.ceiling)
            Divider()
            Row(title: tr("Luminosité à 100 %", "Brightness at 100%"),
                detail: tr("À luminosité maximale de macOS (500 nits sans Brio). L’écran tient ≈ 1000 nits en plein écran et 1600 nits dans les zones claires ; au-delà de 1200 nits les tons très clairs se confondent.",
                           "At full macOS brightness (500 nits without Brio). The panel holds ≈ 1000 nits full-screen and 1600 nits in highlights; above 1200 nits the lightest tones start to merge.")) {
                Picker("", selection: $prefs.ceiling) {
                    ForEach(BoostMath.ceilingPresets, id: \.self) { nits in
                        Text("≈ \(Int(nits)) nits" + (nits == 1200 ? tr(" (recommandé)", " (recommended)") : nits == 1600 ? " (max)" : ""))
                            .tag(BoostMath.tableFactor(nits: nits))
                    }
                }
                .labelsHidden().frame(width: 220)
            }
        }
        Card {
            Row(title: tr("À l’ouverture de session", "At login"), detail: tr("Ce que fait Brio quand vous redémarrez votre Mac.", "What Brio does when you restart your Mac.")) {
                Picker("", selection: $prefs.launchBehavior) {
                    ForEach(LaunchBehavior.allCases, id: \.self) { Text(Labels.launch($0)).tag($0) }
                }
                .labelsHidden().frame(width: 200)
                .onChange(of: prefs.launchBehavior) { _, new in LoginItem.apply(new) }
            }
            Divider()
            Row(title: tr("Indicateur à l’écran", "On-screen indicator"), detail: tr("Le rond qui s’affiche quand la luminosité change.", "The circle shown when the brightness changes.")) {
                Toggle("", isOn: $prefs.showIndicator).toggleStyle(.switch).labelsHidden()
            }
            Divider()
            Row(title: tr("Icône dans le Dock", "Dock icon"), detail: nil) {
                Toggle("", isOn: $prefs.showDockIcon).toggleStyle(.switch).labelsHidden()
                    .onChange(of: prefs.showDockIcon) { _, show in AppDelegate.applyDockIcon(show) }
            }
            Divider()
            Row(title: tr("Langue", "Language"), detail: nil) {
                Picker("", selection: $localization.language) {
                    ForEach(AppLanguage.allCases, id: \.self) { Text(localization.label($0)).tag($0) }
                }
                .labelsHidden().frame(width: 200)
            }
        }
    }
}

struct DisplaysPane: View {
    @ObservedObject var prefs = Preferences.shared
    @ObservedObject var engine = BrightnessEngine.shared

    var body: some View {
        Card {
            Row(title: tr("Écrans concernés", "Displays to boost"), detail: tr("Choisissez sur quels écrans Brio est actif.", "Choose which displays Brio works on.")) {
                Picker("", selection: $prefs.scope) {
                    ForEach(DisplayScope.allCases, id: \.self) { Text(Labels.scope($0)).tag($0) }
                }
                .labelsHidden().frame(width: 230)
            }
            Divider()
            Row(title: tr("Synchroniser la luminosité", "Sync brightness"), detail: tr("Le même niveau sur tous vos écrans.", "The same level on all your displays.")) {
                Toggle("", isOn: $prefs.syncLevels).toggleStyle(.switch).labelsHidden()
            }
        }
        ForEach(engine.displays) { display in
            Card {
                HStack(spacing: 10) {
                    Image(systemName: display.isBuiltIn ? "laptopcomputer" : "display").font(.title2).frame(width: 30)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(display.name).font(.headline)
                        Text(display.supportsBoost
                             ? tr("Marge HDR possible : ×", "Possible HDR headroom: ×") + String(format: "%.1f", display.potentialHeadroom)
                             : tr("Pas de marge HDR", "No HDR headroom"))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    StatusChip(status: engine.status[display.id])
                }
                if display.supportsBoost {
                    Divider()
                    Row(title: tr("Activer sur cet écran", "Enable on this display"), detail: nil) {
                        Toggle("", isOn: Binding(
                            get: { !prefs.excludedDisplays.contains(display.uuid) },
                            set: { on in if on { prefs.excludedDisplays.remove(display.uuid) } else { prefs.excludedDisplays.insert(display.uuid) } }))
                            .toggleStyle(.switch).labelsHidden()
                    }
                    if !prefs.syncLevels {
                        LevelSlider(title: tr("Luminosité de cet écran", "This display’s brightness"),
                                    value: Binding(get: { prefs.level(for: display) }, set: { prefs.setLevel($0, for: display) }),
                                    ceiling: prefs.ceiling)
                    }
                } else if display.isBuiltIn {
                    Divider()
                    Text(tr("Si c’est un écran Liquid Retina XDR, il est réglé sur un préréglage 500 nits. Choisissez « Apple XDR Display (P3-1600 nits) » dans Réglages Système › Écrans › Préréglage.",
                            "If this is a Liquid Retina XDR display, it is set to a 500-nit preset. Pick “Apple XDR Display (P3-1600 nits)” in System Settings › Displays › Preset."))
                        .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    Button(tr("Ouvrir les réglages Écrans", "Open Displays settings")) { Labels.openDisplaySettings() }
                }
            }
        }
    }
}

struct AutomationsPane: View {
    @ObservedObject var prefs = Preferences.shared
    @ObservedObject var automations = Automations.shared

    var body: some View {
        Card {
            Row(title: tr("Éteindre Brio après un délai", "Turn Brio off after a while"),
                detail: automations.turnOffDate.map { tr("Extinction prévue à ", "Turns off at ") + $0.formatted(date: .omitted, time: .shortened) }) {
                Toggle("", isOn: $prefs.rules.turnOffAfterTime).toggleStyle(.switch).labelsHidden()
            }
            if prefs.rules.turnOffAfterTime {
                Stepper(value: $prefs.rules.turnOffAfterMinutes, in: 5...480, step: 5) {
                    Text(tr("Après \(prefs.rules.turnOffAfterMinutes) minutes", "After \(prefs.rules.turnOffAfterMinutes) minutes"))
                }
            }
        }
        Card {
            Row(title: tr("Pause sous un niveau de batterie", "Pause below a battery level"),
                detail: batteryDetail) {
                Toggle("", isOn: $prefs.rules.pauseBelowBattery).toggleStyle(.switch).labelsHidden()
            }
            if prefs.rules.pauseBelowBattery {
                HStack {
                    Slider(value: Binding(get: { Double(prefs.rules.batteryThreshold) }, set: { prefs.rules.batteryThreshold = Int($0) }),
                           in: 5...90, step: 5)
                    Text("\(prefs.rules.batteryThreshold) %").monospacedDigit().frame(width: 44)
                }
            }
            Divider()
            Row(title: tr("Pause en mode économie d’énergie", "Pause in Low Power Mode"), detail: nil) {
                Toggle("", isOn: $prefs.rules.pauseInLowPowerMode).toggleStyle(.switch).labelsHidden()
            }
            Divider()
            Row(title: tr("Pause quand le Mac chauffe", "Pause when your Mac is hot"),
                detail: tr("Protège l’écran et la batterie quand macOS signale une température élevée.", "Protects the panel and battery when macOS reports high temperature.")) {
                Toggle("", isOn: $prefs.rules.pauseWhenHot).toggleStyle(.switch).labelsHidden()
            }
        }
    }

    private var batteryDetail: String {
        let c = automations.conditions
        guard let p = c.batteryPercent else { return tr("Pas de batterie", "No battery") }
        return c.onBattery ? tr("Sur batterie, \(p) %", "On battery, \(p)%") : tr("Sur secteur, \(p) %", "On power adapter, \(p)%")
    }
}

struct EclipsePane: View {
    @ObservedObject var prefs = Preferences.shared

    var body: some View {
        Card {
            Row(title: tr("Éclipse", "Eclipse"),
                detail: tr("Rend l’écran plus sombre que la luminosité minimale de macOS, pour la nuit.", "Makes the screen darker than macOS’s lowest brightness, for night time.")) {
                Toggle("", isOn: $prefs.eclipseEnabled).toggleStyle(.switch).labelsHidden()
            }
            HStack {
                Image(systemName: "moon").foregroundStyle(.secondary)
                Slider(value: Binding(get: { 1 - prefs.eclipseLevel }, set: { prefs.eclipseLevel = 1 - $0 }), in: 0...0.9)
                Image(systemName: "moon.fill").foregroundStyle(.secondary)
                Text("−\(Int(((1 - BoostMath.luminanceGain(tableFactor: prefs.eclipseLevel)) * 100).rounded())) %").monospacedDigit().frame(width: 52)
            }
        }
        Card {
            Row(title: tr("Anneau lumineux", "Ring light"),
                detail: tr("Un cadre lumineux autour de l’écran pour éclairer votre visage en visio.", "A bright frame around the screen to light your face in video calls.")) {
                Toggle("", isOn: $prefs.ringLightEnabled).toggleStyle(.switch).labelsHidden()
            }
            HStack {
                Text(tr("Épaisseur", "Thickness")).frame(width: 90, alignment: .leading)
                Slider(value: $prefs.ringThickness, in: 16...220)
                Text("\(Int(prefs.ringThickness)) pt").monospacedDigit().frame(width: 52)
            }
            HStack {
                Text(tr("Teinte", "Tone")).frame(width: 90, alignment: .leading)
                Slider(value: $prefs.ringKelvin, in: 2700...6500)
                Text("\(Int(prefs.ringKelvin)) K").monospacedDigit().frame(width: 52)
            }
        }
    }
}

struct ShortcutsPane: View {
    @ObservedObject var prefs = Preferences.shared

    var body: some View {
        Card {
            ForEach(Array(ShortcutAction.allCases.enumerated()), id: \.element) { index, action in
                if index > 0 { Divider() }
                Row(title: Labels.action(action), detail: nil) {
                    ShortcutRecorder(shortcut: Binding(get: { prefs.shortcuts[action] }, set: { prefs.shortcuts[action] = $0 }))
                        .frame(width: 130, height: 24)
                }
            }
        }
        Text(tr("Cliquez sur un champ puis tapez le raccourci (avec ⌃, ⌥ ou ⌘). ⌫ l’efface.",
                "Click a field, then type the shortcut (with ⌃, ⌥ or ⌘). ⌫ clears it."))
            .font(.caption).foregroundStyle(.secondary)
    }
}

struct AboutPane: View {
    var body: some View {
        Card {
            HStack(spacing: 14) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 64, height: 64)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Brio").font(.title3.weight(.semibold))
                    Text(tr("Version ", "Version ") + (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"))
                        .foregroundStyle(.secondary)
                }
            }
            Text(tr("Brio pose sur chaque écran XDR une couche HDR transparente aux clics qui multiplie l’image : macOS relève alors le rétroéclairage et tout le contenu profite de la luminosité supplémentaire. Aucune donnée ne quitte votre Mac.",
                    "Brio lays a click-through HDR layer over each XDR display that multiplies the picture: macOS raises the backlight and all content gets the extra brightness. No data leaves your Mac."))
                .fixedSize(horizontal: false, vertical: true)
            Text(tr("Si l’image paraît délavée ou trop contrastée, quittez Brio : macOS rétablit aussitôt l’écran.",
                    "If the picture looks washed out or clipped, quit Brio: macOS restores the display at once."))
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}

struct UpdatesPane: View {
    @ObservedObject private var updater = Updater.shared
    @AppStorage(UpdateKeys.autoCheckKey) private var autoCheck = true
    @AppStorage(UpdateKeys.autoInstallKey) private var autoInstall = true

    var body: some View {
        Card {
            Row(title: tr("Version installée", "Installed version"), detail: updater.repository.map { tr("Source : github.com/", "Source: github.com/") + $0 }) {
                Text(updater.currentVersion).monospacedDigit().foregroundStyle(.secondary)
            }
            Divider()
            Row(title: tr("Rechercher les mises à jour automatiquement", "Check for updates automatically"),
                detail: tr("Au démarrage puis toutes les 6 heures.", "At launch, then every 6 hours.")) {
                Toggle("", isOn: $autoCheck).toggleStyle(.switch).labelsHidden()
                    .onChange(of: autoCheck) { _, _ in updater.startAutomaticChecks() }
            }
            Divider()
            Row(title: tr("Installer automatiquement", "Install automatically"),
                detail: tr("Brio télécharge la nouvelle version, se remplace et se rouvre en une seconde. Vos réglages sont conservés.",
                           "Brio downloads the new version, replaces itself and reopens in a second. Your settings are kept.")) {
                Toggle("", isOn: $autoInstall).toggleStyle(.switch).labelsHidden().disabled(!autoCheck)
            }
        }
        Card {
            HStack(alignment: .firstTextBaseline) {
                status
                Spacer()
                Button(tr("Rechercher maintenant", "Check Now")) { Task { await updater.check(userInitiated: true) } }
                    .disabled(busy || updater.repository == nil)
            }
            if let last = updater.lastChecked {
                Text(tr("Dernière vérification ", "Last checked ") + last.formatted(.relative(presentation: .named)))
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        if let release = updater.availableRelease {
            Card {
                Text("Brio \(release.version?.description ?? release.tagName)").font(.headline)
                ScrollView {
                    Text(release.body?.isEmpty == false ? release.body! : tr("Pas de notes de version.", "No release notes."))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                }
                .frame(height: 120)
                HStack {
                    Link(tr("Voir sur GitHub", "View on GitHub"), destination: release.htmlUrl)
                    Spacer()
                    Button(tr("Télécharger et installer", "Download and Install")) { Task { await updater.install() } }
                        .buttonStyle(.borderedProminent)
                        .disabled(busy)
                }
            }
        }
    }

    private var busy: Bool { [.checking, .downloading, .installing].contains(updater.state) }

    @ViewBuilder private var status: some View {
        switch updater.state {
        case .idle:
            Text(tr("Pas encore vérifié", "Not checked yet")).foregroundStyle(.secondary)
        case .checking:
            HStack { ProgressView().controlSize(.small); Text(tr("Recherche…", "Checking…")) }
        case .upToDate:
            Label(tr("Brio est à jour", "Brio is up to date"), systemImage: "checkmark.circle.fill").foregroundStyle(.green)
        case .available(let release):
            Label(tr("La version \(release.version?.description ?? release.tagName) est disponible", "Version \(release.version?.description ?? release.tagName) is available"),
                  systemImage: "arrow.down.circle.fill").foregroundStyle(Color.accentColor)
        case .downloading:
            HStack { ProgressView().controlSize(.small); Text(tr("Téléchargement…", "Downloading…")) }
        case .installing:
            HStack { ProgressView().controlSize(.small); Text(tr("Installation…", "Installing…")) }
        case .failed(let message):
            Label(message, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
        }
    }
}
