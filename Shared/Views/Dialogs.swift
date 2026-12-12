// Pop-ups, one at a time (AppRouter.dialog): type mismatch, "iDeb ini berisi {n} identitas",
// "{n} baris masih perlu dicek", "Hapus rekap ini?" with three choices, save failed (M-520..M-522) and
// the weekly-limit panel (macOS), "Terima kasih!", purchase failed and restore result. Esc closes a
// pop-up (its cancel choice). Also hosts the export result card (Mac and iPad).
import SwiftUI
import SLIKEngine

/// Dim layer + the current pop-up or result card, placed over the whole window.
struct DialogHost: View {
    @Environment(AppEnvironment.self) private var env
    /// False on iPhone, where the result is a full screen (ExportResultScreen).
    var showsResultCard = true

    var body: some View {
        ZStack {
            if let d = env.router.dialog {
                Color.black.opacity(0.35).ignoresSafeArea().transition(.opacity)
                dialog(d).padding(.horizontal, 16).transition(.scale(scale: 0.96).combined(with: .opacity))
            } else if showsResultCard, let r = env.export.result {
                Color.black.opacity(0.35).ignoresSafeArea()
                ExportResultCard(outcome: r)
            }
        }
        .animation(.easeOut(duration: 0.15), value: env.router.dialog)
    }

    @ViewBuilder
    func dialog(_ d: Dialog) -> some View {
        switch d {
        case .typeMismatch(let detected):
            DialogCard(icon: "exclamationmark", tint: Theme.flag, title: Messages.t("M-210"),
                       message: Messages.mismatchBody(detected: detected),
                       secondary: (Messages.t("M-214"), { env.processing.chooseAnotherFile() }),
                       primary: (Messages.switchButton(to: detected), { env.processing.switchType(to: detected) }))
        case .multiIdentity(let n):
            DialogCard(icon: nil, badge: "\(n)", tint: Theme.flag, title: Messages.f("M-301", n), message: Messages.t("M-302"),
                       secondary: nil, primary: (Messages.t("M-303"), { env.router.dismissDialog() }))
        case .flagsConfirm(let n):
            DialogCard(icon: "flag", tint: Theme.flag, title: Messages.f("M-501", n), message: Messages.t("M-502"),
                       secondary: (Messages.pair("M-503", 0), { env.router.dismissDialog() }),
                       primary: (Messages.pair("M-503", 1), { env.router.dismissDialog(); env.export.perform(force: true) }))
        case .discard(let name, let intent):
            DiscardCard(name: name, intent: intent)
        case .saveFailed(let failure):
            DialogCard(icon: "exclamationmark", tint: Theme.error, title: Messages.t("M-520"), message: Messages.saveFailedBody(failure),
                       secondary: (Messages.pair("M-523", 0), { env.router.dismissDialog() }),
                       primary: (Messages.pair("M-523", 1), { env.export.chooseAnotherLocation() }), primaryIcon: "folder")
        case .weeklyLimit:
            #if os(macOS)
            WeeklyLimitPanel()
            #else
            EmptyView()
            #endif
        case .thanks:
            DialogCard(icon: "heart", tint: Theme.accent, title: Messages.t("M-701"),
                       message: ([Messages.t("M-702")] + Messages.purchaseBenefits).joined(separator: "\n"),
                       secondary: nil, primary: (env.settingsModel.thanksButtonTitle, { env.settingsModel.closeThanks() }))
        case .purchaseFailed:
            DialogCard(icon: "exclamationmark", tint: Theme.flag, title: Messages.t("M-710"), message: Messages.t("M-711"),
                       secondary: (Messages.pair("M-712", 0), { env.router.dismissDialog() }),
                       primary: (Messages.pair("M-712", 1), { env.router.dismissDialog(); env.settingsModel.buy() }))
        case .restoreResult(let found):
            DialogCard(icon: found ? "checkmark" : "magnifyingglass", tint: found ? Theme.accent : Theme.secondaryLabel,
                       title: Messages.dot(found ? "M-713" : "M-714", 0), message: Messages.dot(found ? "M-713" : "M-714", 1),
                       secondary: nil, primary: (Messages.t("M-303"), { env.router.dismissDialog() }))
        }
    }
}

/// Standard pop-up: icon, title, message, one or two buttons (gold = main action).
struct DialogCard: View {
    var icon: String?
    var badge: String? = nil
    var tint: Color
    var title: String
    var message: String
    var secondary: (String, () -> Void)?
    var primary: (String, () -> Void)
    var primaryIcon: String? = nil

    var body: some View {
        VStack(spacing: 14) {
            ZStack {
                Circle().fill(tint.opacity(0.15)).frame(width: 48, height: 48)
                if let icon { Image(systemName: icon).font(.title3.weight(.bold)).foregroundStyle(tint) }
                if let badge { Text(badge).font(.title3.weight(.bold)).foregroundStyle(tint) }
            }
            Text(title).font(.title3.weight(.bold)).foregroundStyle(Theme.label).multilineTextAlignment(.center)
            if !message.isEmpty {
                Text(message).font(.callout).foregroundStyle(Theme.secondaryLabel).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 10) {
                if let s = secondary {
                    Button(s.0, action: s.1).buttonStyle(SecondaryButtonStyle()).keyboardShortcut(.cancelAction)
                }
                Button(action: primary.1) {
                    Group {
                        if let primaryIcon { Label(primary.0, systemImage: primaryIcon) } else { Text(primary.0) }
                    }.frame(maxWidth: .infinity)
                }
                .buttonStyle(GoldButtonStyle())
                .keyboardShortcut(secondary == nil ? .cancelAction : .defaultAction)
            }
        }
        .padding(24)
        .frame(maxWidth: 440)
        .background(RoundedRectangle(cornerRadius: 18).fill(Theme.surface))
        .shadow(color: .black.opacity(0.25), radius: 24, y: 8)
    }
}

/// "Hapus rekap ini?": export then delete / delete without exporting / cancel.
struct DiscardCard: View {
    @Environment(AppEnvironment.self) private var env
    var name: String
    var intent: DiscardIntent

    var body: some View {
        VStack(spacing: 14) {
            ZStack {
                Circle().fill(Theme.error.opacity(0.15)).frame(width: 48, height: 48)
                Image(systemName: "trash").font(.title3.weight(.bold)).foregroundStyle(Theme.error)
            }
            Text(Messages.t("M-801")).font(.title3.weight(.bold)).foregroundStyle(Theme.label)
            Text(Messages.f("M-802", name)).font(.callout).foregroundStyle(Theme.secondaryLabel).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Button { env.router.dismissDialog(); env.exportThenLeave(intent) } label: { Text(Messages.t("M-803")).frame(maxWidth: .infinity) }
                .buttonStyle(GoldButtonStyle()).keyboardShortcut(.defaultAction)
            Button { env.router.dismissDialog(); env.perform(intent) } label: { Text(Messages.t("M-804")).frame(maxWidth: .infinity) }
                .buttonStyle(SecondaryButtonStyle(tint: Theme.error))
            Button(Messages.t("M-805")) { env.router.dismissDialog() }
                .buttonStyle(SecondaryButtonStyle()).keyboardShortcut(.cancelAction)
        }
        .padding(24)
        .frame(maxWidth: 400)
        .background(RoundedRectangle(cornerRadius: 18).fill(Theme.surface))
        .shadow(color: .black.opacity(0.25), radius: 24, y: 8)
    }
}
