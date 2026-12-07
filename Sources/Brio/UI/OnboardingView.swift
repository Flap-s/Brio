import AppKit
import BrioCore
import SwiftUI

/// The first-launch window.
struct OnboardingView: View {
    @ObservedObject var prefs = Preferences.shared
    @ObservedObject var engine = BrightnessEngine.shared
    @ObservedObject var localization = Localization.shared
    var finish: () -> Void = {}
    @State private var moveError: String?

    var body: some View {
        VStack(spacing: 18) {
            ZStack {
                Circle().fill(RadialGradient(colors: [.yellow, .orange, .orange.opacity(0)], center: .center, startRadius: 4, endRadius: 70))
                    .frame(width: 140, height: 140)
                Image(systemName: "sun.max.fill").font(.system(size: 54, weight: .bold)).foregroundStyle(.white)
            }
            .frame(height: 120)
            Text(tr("Doublez la luminosité de votre écran", "Double your screen’s brightness")).font(.title.weight(.bold))
                .multilineTextAlignment(.center)
            Text(tr("Les écrans XDR peuvent monter jusqu’à 1000 nits en plein écran (1600 en pointe), mais macOS les bride à 500 nits hors vidéos HDR. Brio libère cette réserve pour toutes vos apps.",
                    "XDR displays can reach 1000 nits full-screen (1600 peak), but macOS caps them at 500 nits outside HDR videos. Brio unlocks that reserve for every app."))
                .multilineTextAlignment(.center).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)

            Card {
                if engine.hasCompatibleDisplay {
                    Label(tr("Écran compatible détecté : ", "Compatible display found: ") + engine.displays.filter(\.supportsBoost).map(\.name).joined(separator: ", "),
                          systemImage: "checkmark.seal.fill").foregroundStyle(.green)
                } else {
                    Label(tr("Aucun écran HDR détecté. Sur un écran XDR, choisissez le préréglage « Apple XDR Display (P3-1600 nits) ».",
                             "No HDR display found. On an XDR display, pick the “Apple XDR Display (P3-1600 nits)” preset."),
                          systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    Button(tr("Ouvrir les réglages Écrans", "Open Displays settings")) { Labels.openDisplaySettings() }
                }
                Divider()
                HStack {
                    Text(tr("À l’ouverture de session", "At login"))
                    Spacer()
                    Picker("", selection: $prefs.launchBehavior) {
                        ForEach(LaunchBehavior.allCases, id: \.self) { Text(Labels.launch($0)).tag($0) }
                    }
                    .labelsHidden().frame(width: 200)
                }
                Text(tr("Astuce : poussez la luminosité de macOS au maximum, puis réglez Brio depuis la barre des menus (☀︎).",
                        "Tip: raise macOS brightness to the max, then adjust Brio from the menu bar (☀︎)."))
                    .font(.caption).foregroundStyle(.secondary)
            }

            if AppMover.shouldOffer {
                VStack(spacing: 6) {
                    Button(tr("Installer dans Applications", "Move to Applications")) {
                        do { try AppMover.moveToApplications() } catch { moveError = error.localizedDescription }
                    }
                    if let moveError { Text(moveError).font(.caption).foregroundStyle(.red) }
                }
            }

            Button {
                finish()
            } label: {
                Text(tr("Activer Brio", "Enable Brio")).frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent).controlSize(.large).keyboardShortcut(.defaultAction)
        }
        .padding(28)
        .frame(width: 520)
    }
}
