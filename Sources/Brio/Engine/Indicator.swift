import AppKit
import BrioCore
import SwiftUI

/// The round on-screen indicator shown when the boost, its level, Eclipse or the ring light changes.
@MainActor
final class Indicator {
    static let shared = Indicator()

    enum Event {
        case boost(on: Bool, factor: Double)
        case level(Double)
        case eclipse(on: Bool)
        case ringLight(on: Bool)
        case updated(version: String)
    }

    private var panel: NSPanel?
    private var hideWork: DispatchWorkItem?
    private let model = IndicatorModel()

    func show(_ event: Event) {
        guard Preferences.shared.showIndicator else { return }
        switch event {
        case .boost(let on, let factor):
            model.symbol = on ? "sun.max.fill" : "sun.min"
            model.title = on ? "Brio" : tr("Brio désactivé", "Brio off")
            model.progress = on ? Preferences.shared.level : 0
            model.detail = on ? Labels.nits(factor) : nil
        case .level(let level):
            model.symbol = "sun.max.fill"
            model.title = tr("Luminosité", "Brightness")
            model.progress = level
            model.detail = Labels.nits(BoostMath.targetFactor(level: level, ceiling: Preferences.shared.ceiling))
        case .eclipse(let on):
            model.symbol = on ? "moon.fill" : "moon"
            model.title = on ? tr("Éclipse activée", "Eclipse on") : tr("Éclipse désactivée", "Eclipse off")
            model.progress = on ? 1 - Preferences.shared.eclipseLevel : 0
            model.detail = nil
        case .ringLight(let on):
            model.symbol = on ? "circle.dashed.inset.filled" : "circle.dashed"
            model.title = on ? tr("Anneau lumineux", "Ring light") : tr("Anneau éteint", "Ring light off")
            model.progress = on ? 1 : 0
            model.detail = nil
        case .updated(let version):
            model.symbol = "arrow.down.circle.fill"
            model.title = tr("Brio mis à jour", "Brio updated")
            model.progress = 1
            model.detail = tr("Version ", "Version ") + version
        }
        present()
    }

    private func present() {
        let panel = self.panel ?? makePanel()
        self.panel = panel
        let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
        if let screen {
            let size = panel.frame.size
            panel.setFrameOrigin(NSPoint(x: screen.frame.midX - size.width / 2, y: screen.frame.minY + screen.frame.height * 0.16))
        }
        panel.alphaValue = 1
        panel.orderFrontRegardless()
        hideWork?.cancel()
        let work = DispatchWorkItem { [weak panel] in
            NSAnimationContext.runAnimationGroup({ $0.duration = 0.35; panel?.animator().alphaValue = 0 }) {
                MainActor.assumeIsolated { panel?.orderOut(nil) }
            }
        }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.3, execute: work)
    }

    private func makePanel() -> NSPanel {
        let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 168, height: 168),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        panel.contentView = NSHostingView(rootView: IndicatorView(model: model))
        return panel
    }
}

final class IndicatorModel: ObservableObject {
    @Published var symbol = "sun.max.fill"
    @Published var title = ""
    @Published var detail: String?
    @Published var progress: Double = 1
}

struct IndicatorView: View {
    @ObservedObject var model: IndicatorModel

    var body: some View {
        ZStack {
            Circle().fill(.ultraThinMaterial)
            Circle().stroke(Color.primary.opacity(0.12), lineWidth: 7).padding(14)
            Circle()
                .trim(from: 0, to: max(0.001, model.progress))
                .stroke(AngularGradient(colors: [.orange, .yellow, .orange], center: .center),
                        style: StrokeStyle(lineWidth: 7, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .padding(14)
                .animation(.easeOut(duration: 0.25), value: model.progress)
            VStack(spacing: 4) {
                Image(systemName: model.symbol).font(.system(size: 34, weight: .semibold)).foregroundStyle(.yellow)
                Text(model.title).font(.system(size: 12, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.7)
                if let detail = model.detail {
                    Text(detail).font(.system(size: 11, weight: .medium).monospacedDigit()).foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 30)
        }
        .frame(width: 160, height: 160)
        .padding(4)
    }
}
