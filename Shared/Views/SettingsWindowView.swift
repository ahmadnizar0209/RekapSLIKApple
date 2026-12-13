// Screen 5 (revised), wide: the Mac Settings window and the iPad landscape settings sheet. Green sidebar
// with the tabs Umum / Lisensi / Riwayat / Tentang and the licence line at the bottom; "Selesai" top right.
// Umum: app language (the Excel file stays in Indonesian), appearance, save folder (Ubah on the Mac).
// Lisensi: status, Buy, Restore. Riwayat: export history with per-entry delete and "Kosongkan daftar"
// (only the list, never the Excel files). Tentang: version and the on-device processing line.
// Also holds the small building blocks the iPhone settings screen reuses (row, two-option switch).
import SwiftUI
import SLIKEngine

struct SettingsWindowView: View {
    @Environment(AppEnvironment.self) private var env
    @Environment(\.colorScheme) private var scheme
    var close: () -> Void
    @State private var confirmClear = false
    /// Bumped after "Ubah" so the folder row shows the new folder.
    @State private var folderVersion = 0

    var body: some View {
        let vm = env.settingsModel!
        HStack(spacing: 0) {
            sidebar(vm).frame(width: 210)
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text(Self.title(vm.tab)).font(Theme.screenTitle).foregroundStyle(Theme.label)
                    Spacer()
                    Button(Messages.t("M-515"), action: close)
                        .buttonStyle(SecondaryButtonStyle()).fixedSize()
                        .keyboardShortcut(.cancelAction)
                }
                ScrollView {
                    content(vm).frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Theme.background)
        }
        .alert(Messages.t("X-123"), isPresented: $confirmClear) {
            Button(Messages.t("X-125"), role: .destructive) { env.start.clearRecent() }
            Button(Messages.t("M-207"), role: .cancel) {}
        } message: {
            Text(Messages.t("X-124"))
        }
    }

    // MARK: sidebar

    func sidebar(_ vm: SettingsViewModel) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 10) {
                BrandMark(size: 32)
                Text(Messages.t("X-080")).font(.headline).foregroundStyle(Theme.onBrand)
            }
            .padding(.bottom, 18)
            ForEach(SettingsViewModel.Tab.allCases, id: \.self) { t in
                Button { vm.tab = t } label: {
                    Label(Self.title(t), systemImage: Self.icon(t))
                        .font(.callout.weight(.semibold)).foregroundStyle(Theme.onBrand)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 10).padding(.vertical, 7)
                        .background(RoundedRectangle(cornerRadius: Theme.smallRadius).fill(.white.opacity(vm.tab == t ? 0.16 : 0)))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(vm.tab == t ? .isSelected : [])
            }
            Spacer()
            Text(vm.shortStatusText).font(.caption).foregroundStyle(Theme.onBrandSecondary)
        }
        .padding(16).padding(.top, 8)
        .frame(maxHeight: .infinity, alignment: .topLeading)
        .background(Theme.brandGradient)
    }

    static func title(_ t: SettingsViewModel.Tab) -> String {
        switch t {
        case .umum: Messages.t("X-130")
        case .lisensi: Messages.t("X-131")
        case .riwayat: Messages.t("X-132")
        case .tentang: Messages.t("X-133")
        }
    }

    static func icon(_ t: SettingsViewModel.Tab) -> String {
        switch t {
        case .umum: "gearshape"
        case .lisensi: "star"
        case .riwayat: "clock"
        case .tentang: "info.circle"
        }
    }

    // MARK: tabs

    @ViewBuilder
    func content(_ vm: SettingsViewModel) -> some View {
        switch vm.tab {
        case .umum: umum(vm)
        case .lisensi: lisensi(vm)
        case .riwayat: riwayat(vm)
        case .tentang: tentang(vm)
        }
    }

    func umum(_ vm: SettingsViewModel) -> some View {
        let _ = folderVersion
        return SettingsGroup {
            SettingsRow(title: Messages.t("X-134"), subtitle: Messages.t("X-135")) {
                SegmentPicker(options: SettingsChoices.languages(short: false), selection: SettingsChoices.language(vm))
            }
            Divider()
            SettingsRow(title: Messages.t("X-136")) {
                SegmentPicker(options: SettingsChoices.appearances, selection: SettingsChoices.appearance(vm, scheme: scheme))
            }
            Divider()
            SettingsRow(title: Messages.t("X-139"), subtitle: vm.saveFolderName) {
                #if os(macOS)
                Button(Messages.t("X-140")) {
                    Task { if await env.platform.chooseSaveFolder() { folderVersion += 1 } }
                }
                .buttonStyle(SecondaryButtonStyle()).fixedSize()
                #endif
            }
        }
    }

    func lisensi(_ vm: SettingsViewModel) -> some View {
        SettingsGroup {
            SettingsRow(title: Messages.t("X-141"), subtitle: vm.licenceDetail) {
                StatusBadge(text: Messages.t(vm.isPaid ? "X-143" : "X-142"), paid: vm.isPaid)
            }
            if !vm.isPaid {
                Divider()
                SettingsRow(title: vm.buyRowTitle, subtitle: vm.buyRowDetail) {
                    Button(Messages.f("X-162", vm.priceText)) { env.settingsModel.buy() }
                        .buttonStyle(GoldButtonStyle()).fixedSize()
                        .disabled(!vm.canPurchase || vm.isPurchasing)
                }
            }
            Divider()
            SettingsRow(title: Messages.t("M-608")) {
                Button(Messages.t("X-146")) { env.settingsModel.restore() }
                    .buttonStyle(SecondaryButtonStyle()).fixedSize()
                    .disabled(vm.isRestoring)
            }
        }
    }

    func riwayat(_ vm: SettingsViewModel) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if vm.recentExports.isEmpty {
                Text(Messages.t("X-007")).font(.callout).foregroundStyle(Theme.secondaryLabel)
            } else {
                ForEach(vm.recentExports) { r in RecentExportRow(item: r) }
                Button(Messages.t("X-156")) { confirmClear = true }
                    .buttonStyle(SecondaryButtonStyle()).fixedSize()
            }
            Text(Messages.t("X-147")).font(.caption).foregroundStyle(Theme.secondaryLabel)
        }
    }

    func tentang(_ vm: SettingsViewModel) -> some View {
        SettingsGroup {
            VStack(spacing: 10) {
                BrandMark(size: 56)
                Text(verbatim: AppConfig.appName).font(.title3.weight(.bold)).foregroundStyle(Theme.label)
                Text(vm.versionLine).font(.callout).foregroundStyle(Theme.secondaryLabel)
                Text(Messages.t("X-151")).font(.callout).foregroundStyle(Theme.secondaryLabel)
                    .multilineTextAlignment(.center)
                SettingsLinks()
            }
            .frame(maxWidth: .infinity).padding(24)
        }
    }
}

// MARK: - building blocks shared with the iPhone settings screen

/// "Kebijakan Privasi · Bantuan": opens the public privacy policy and support pages in the browser.
struct SettingsLinks: View {
    var body: some View {
        HStack(spacing: 6) {
            Link(Messages.t("X-163"), destination: AppConfig.privacyPolicyURL)
            Text(verbatim: "·").foregroundStyle(Theme.secondaryLabel)
            Link(Messages.t("X-164"), destination: AppConfig.supportURL)
        }
        .font(.callout.weight(.semibold))
        .tint(Theme.accent)
    }
}

/// White rounded group of rows with dividers.
struct SettingsGroup<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        VStack(spacing: 0) { content }
            .background(RoundedRectangle(cornerRadius: Theme.cornerRadius).fill(Theme.surface))
            .overlay(RoundedRectangle(cornerRadius: Theme.cornerRadius).stroke(Theme.line))
    }
}

/// Title (and optional small line under it) on the left, a control on the right.
struct SettingsRow<Trailing: View>: View {
    var title: String
    var subtitle: String? = nil
    @ViewBuilder var trailing: Trailing
    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.callout.weight(.semibold)).foregroundStyle(Theme.label)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle).font(.caption).foregroundStyle(Theme.secondaryLabel)
                }
            }
            Spacer(minLength: 8)
            trailing
        }
        .padding(.horizontal, 14).padding(.vertical, 11)
    }
}

struct SegmentOption: Identifiable, Hashable {
    var id: String
    var label: String
}

/// Two-option switch of the design (Indonesia | English, Terang | Gelap).
struct SegmentPicker: View {
    var options: [SegmentOption]
    @Binding var selection: String
    var body: some View {
        HStack(spacing: 2) {
            ForEach(options) { o in
                let on = selection == o.id
                Button { selection = o.id } label: {
                    Text(verbatim: o.label).font(.caption.weight(.semibold))
                        .foregroundStyle(on ? Color.white : Theme.secondaryLabel)
                        .padding(.horizontal, 12).padding(.vertical, 5)
                        .background(RoundedRectangle(cornerRadius: 6).fill(on ? Theme.accent : Color.clear))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(2)
        .background(RoundedRectangle(cornerRadius: 8).stroke(Theme.line))
        .fixedSize()
    }
}

/// "Gratis" / "Berbayar" pill.
struct StatusBadge: View {
    var text: String
    var paid: Bool
    var body: some View {
        Text(text).font(.caption2.weight(.bold))
            .foregroundStyle(paid ? Theme.accent : Theme.flag)
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(Capsule().fill(paid ? Theme.accentSoft : Theme.flagBackground))
    }
}

/// Options and bindings for the language and appearance switches. "Sistem" (the default) shows the
/// option in use now; choosing one stores it.
@MainActor
enum SettingsChoices {
    static func languages(short: Bool) -> [SegmentOption] {
        short ? [SegmentOption(id: "id", label: "ID"), SegmentOption(id: "en", label: "EN")]
              : [SegmentOption(id: "id", label: "Indonesia"), SegmentOption(id: "en", label: "English")]
    }
    static var appearances: [SegmentOption] {
        [SegmentOption(id: "light", label: Messages.t("X-137")), SegmentOption(id: "dark", label: Messages.t("X-138"))]
    }
    static func language(_ vm: SettingsViewModel) -> Binding<String> {
        Binding(get: { vm.language == .system ? AppLanguage.shared.effectiveCode : vm.language.rawValue },
                set: { vm.language = $0 == "en" ? .en : .id })
    }
    static func appearance(_ vm: SettingsViewModel, scheme: ColorScheme) -> Binding<String> {
        Binding(get: {
                    switch vm.appearance {
                    case .light: "light"
                    case .dark: "dark"
                    case .system: scheme == .dark ? "dark" : "light"
                    }
                },
                set: { vm.appearance = $0 == "dark" ? .dark : .light })
    }
}
