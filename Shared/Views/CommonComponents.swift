// Small shared pieces: RS brand mark (= home), debtor type tiles, error card, check chip, multi-part notice,
// progress ring,
// flag and edited badges, summary tile, file card and the brand panel.
import SwiftUI
import SLIKEngine

/// "RS" mark; as a button it goes home.
struct BrandMark: View {
    var size: CGFloat = 28
    var body: some View {
        Text(verbatim: "RS")
            .font(.system(size: size * 0.4, weight: .heavy))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(RoundedRectangle(cornerRadius: size * 0.28).fill(Color(light: 0x10241B, dark: 0x0B1712)))
            .accessibilityHidden(true)
    }
}

/// Mark + app name, as on the brand panel.
struct BrandHeader: View {
    var body: some View {
        HStack(spacing: 10) {
            BrandMark()
            Text(verbatim: AppConfig.appName).font(.title3.weight(.semibold)).foregroundStyle(Theme.onBrand)
        }
    }
}

/// Emerald gradient panel used on Start and Processing.
struct BrandPanel<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content }
            .padding(36)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Theme.brandGradient)
    }
}

/// Hero tile on the brand panel ("<10 dtk / per iDeb").
struct HeroTile: View {
    var value: String
    var caption: String
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value).font(.title2.weight(.bold)).foregroundStyle(Theme.onBrandGold)
                .lineLimit(1).minimumScaleFactor(0.7)
            Text(caption).font(.caption).foregroundStyle(Theme.onBrandSecondary)
                .lineLimit(2, reservesSpace: true).fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        // Same width (shared equally) and same height (tallest tile) for every tile in the row.
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: Theme.cornerRadius).fill(.white.opacity(0.08)))
        .overlay(RoundedRectangle(cornerRadius: Theme.cornerRadius).stroke(.white.opacity(0.14)))
    }
}

/// Individu / Badan Usaha choice.
struct TypeTile: View {
    var type: DebtorType
    var selected: Bool
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .top) {
                    Image(systemName: type == .individu ? "person" : "building.2").font(.title2).foregroundStyle(selected ? Theme.primary : Theme.secondaryLabel)
                    Spacer()
                    Image(systemName: selected ? "largecircle.fill.circle" : "circle").font(.title3)
                        .foregroundStyle(selected ? Theme.primary : Theme.line)
                }
                Text(Messages.typeName(type)).font(.headline).foregroundStyle(Theme.label)
            }
            .card(fill: selected ? Theme.accentSoft : Theme.surface, stroke: selected ? Theme.accent : Theme.line)
            .overlay(RoundedRectangle(cornerRadius: Theme.cornerRadius).stroke(selected ? Theme.accent : .clear, lineWidth: 2))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }
}

/// Red error card (Screen 6) shown in place of the drop zone.
struct ErrorCardView: View {
    var card: StartViewModel.ErrorCard
    var chooseAnother: () -> Void
    var update: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "exclamationmark.circle").font(.title2).foregroundStyle(Theme.error)
                VStack(alignment: .leading, spacing: 2) {
                    Text(card.text.title).font(.headline).foregroundStyle(Theme.error)
                    Text(card.fileName + (card.detail.map { " (\($0))" } ?? "")).font(.caption).foregroundStyle(Theme.secondaryLabel)
                        .lineLimit(1).truncationMode(.middle)
                }
            }
            Text(card.text.body).font(.callout).foregroundStyle(Theme.label).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                if card.offersUpdate {
                    Button(Messages.t("M-214"), action: chooseAnother).buttonStyle(SecondaryButtonStyle(tint: Theme.accent))
                    Button(Messages.t("M-905.button"), action: update).buttonStyle(GoldButtonStyle()).frame(maxWidth: .infinity)
                } else {
                    Button(action: chooseAnother) { Label(Messages.t("M-214"), systemImage: "doc").frame(maxWidth: .infinity) }
                        .buttonStyle(GoldButtonStyle())
                }
            }
        }
        .card(fill: Theme.errorBackground, stroke: Theme.error.opacity(0.5))
    }
}

/// "Cocok dengan total iDeb" / "Selisih Rp …" chip.
struct CheckChip: View {
    var check: CheckResult
    var body: some View {
        switch check.status {
        case .cocok:
            Label(Messages.t("M-307"), systemImage: "checkmark").font(.callout.weight(.semibold))
                .foregroundStyle(Theme.accent).padding(.horizontal, 10).padding(.vertical, 5)
                .background(Capsule().fill(Theme.accentSoft))
        case .selisih:
            Label(Messages.f("M-308", Messages.amount(check.difference)), systemImage: "exclamationmark.triangle")
                .font(.callout.weight(.semibold)).foregroundStyle(Theme.flag)
                .padding(.horizontal, 10).padding(.vertical, 5).background(Capsule().fill(Theme.flagBackground))
                .lineLimit(1)
        case .notAvailable:
            EmptyView()
        }
    }
}

/// Warning bar on the review screen for a multi-part iDeb ("bagian ke X dari Y"): the Ringkasan covers every
/// part, so a difference against this file alone is expected.
struct MultiPartNotice: View {
    var part: Int
    var total: Int
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: "exclamationmark.triangle")
            Text(Messages.f("X-166", part, total))
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .font(.callout)
        .foregroundStyle(Theme.flag)
        .padding(.horizontal, 12).padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: Theme.smallRadius).fill(Theme.flagBackground))
        .accessibilityElement(children: .combine)
    }
}

/// Ring with percentage and page counter (Processing).
struct ProgressRing: View {
    var fraction: Double
    var percent: String
    var caption: String
    var body: some View {
        ZStack {
            Circle().stroke(.white.opacity(0.18), lineWidth: 14)
            Circle().trim(from: 0, to: max(0.02, fraction))
                .stroke(Theme.onBrandGold, style: StrokeStyle(lineWidth: 14, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.easeOut(duration: 0.25), value: fraction)
            VStack(spacing: 4) {
                Text(percent).font(.system(size: 40, weight: .bold).monospacedDigit()).foregroundStyle(Theme.onBrand)
                Text(caption).font(.callout).foregroundStyle(Theme.onBrandSecondary)
            }
        }
        .frame(width: 210, height: 210)
        .accessibilityElement(children: .combine)
    }
}

/// "Perlu dicek" badge: word + icon, never colour alone.
struct FlagBadge: View {
    var text: String = Messages.t("M-310")
    var body: some View {
        Label(text, systemImage: "flag").font(.caption.weight(.semibold)).foregroundStyle(Theme.flag)
    }
}

/// "Sudah diedit" badge.
struct EditedBadge: View {
    var body: some View {
        Label(Messages.t("M-311"), systemImage: "pencil").font(.caption.weight(.semibold)).foregroundStyle(Theme.editedBorder)
    }
}

/// Legend under the facility table.
struct ReviewLegend: View {
    var body: some View {
        HStack(spacing: 18) {
            legendBox(Theme.flagBackground, Theme.flag, Messages.t("M-310"))
            legendBox(Theme.edited, Theme.editedBorder, Messages.t("M-311"))
            HStack(spacing: 4) {
                Text(Messages.dot("M-312", 0)).underline().font(.caption.weight(.bold)).foregroundStyle(Theme.accent)
                Text(Messages.dot("M-312", 1)).font(.caption).foregroundStyle(Theme.secondaryLabel)
            }
        }
    }
    func legendBox(_ fill: Color, _ stroke: Color, _ text: String) -> some View {
        HStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 3).fill(fill).overlay(RoundedRectangle(cornerRadius: 3).stroke(stroke)).frame(width: 12, height: 12)
            Text(text).font(.caption).foregroundStyle(Theme.secondaryLabel)
        }
    }
}

/// Summary tile on the review screen.
struct SummaryTile: View {
    var label: String
    var value: String
    var highlight = false
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.caption).foregroundStyle(Theme.secondaryLabel)
            Text(value).font(Theme.tileValue.monospacedDigit()).foregroundStyle(highlight ? Theme.buttonGold : Theme.label)
                .lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(padding: 12)
    }
}

/// File row: spreadsheet or PDF icon, name, detail line.
struct FileCard: View {
    var systemImage: String
    var name: String
    var detail: String
    /// Room kept free on the right (the history row's x button).
    var trailingInset: CGFloat = 0
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: systemImage).font(.title3).foregroundStyle(Theme.accent)
                .frame(width: 34, height: 34).background(RoundedRectangle(cornerRadius: 8).fill(Theme.accentSoft))
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(.callout.weight(.semibold)).foregroundStyle(Theme.label).lineLimit(1).truncationMode(.middle)
                Text(detail).font(.caption).foregroundStyle(Theme.secondaryLabel).lineLimit(1)
            }
            Spacer(minLength: trailingInset)
        }
        .card(padding: 12)
    }
}

/// "Ekspor terbaru" on the start screen: header with "Hapus semua" (asks first), up to five rows, each
/// removable with its x button (on hover on the Mac) or the context menu. Only the history entry goes;
/// the Excel file stays where it is.
struct RecentExportsSection: View {
    @Environment(AppEnvironment.self) private var env
    @State private var confirmClear = false

    var body: some View {
        let vm = env.start!
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(Messages.t("M-109")).sectionLabelStyle()
                Spacer()
                if !vm.recentExports.isEmpty {
                    Button(Messages.t("X-122")) { confirmClear = true }
                        .buttonStyle(.plain).font(.caption.weight(.semibold)).foregroundStyle(Theme.accent)
                }
            }
            if vm.recentExports.isEmpty {
                Text(Messages.t("X-007")).font(.callout).foregroundStyle(Theme.secondaryLabel)
            } else {
                ForEach(vm.recentExports.prefix(5)) { r in RecentExportRow(item: r) }
            }
        }
        .alert(Messages.t("X-123"), isPresented: $confirmClear) {
            Button(Messages.t("X-125"), role: .destructive) { env.start.clearRecent() }
            Button(Messages.t("M-207"), role: .cancel) {}
        } message: {
            Text(Messages.t("X-124"))
        }
    }
}

struct RecentExportRow: View {
    @Environment(AppEnvironment.self) private var env
    var item: RecentExport
    @State private var hovering = false

    var body: some View {
        Button { env.start.showRecent(item) } label: {
            FileCard(systemImage: "tablecells", name: item.fileName,
                     detail: Messages.typeName(item.debtorType) + " · " + StartScreenWide.relative(item.date),
                     trailingInset: 32)
        }
        .buttonStyle(.plain)
        .overlay(alignment: .trailing) {
            #if os(macOS)
            let showX = hovering
            #else
            let showX = true
            #endif
            if showX {
                Button { env.start.removeRecent(item) } label: {
                    Image(systemName: "xmark.circle.fill").font(.title3).foregroundStyle(Theme.secondaryLabel)
                        .padding(12).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(Messages.t("X-121")).accessibilityLabel(Messages.t("X-121"))
            }
        }
        .onHover { hovering = $0 }
        .contextMenu {
            Button(role: .destructive) { env.start.removeRecent(item) } label: { Label(Messages.t("X-121"), systemImage: "trash") }
        }
    }
}

/// Gear button in the title area: opens Settings (Screen 5).
struct SettingsGearButton: View {
    var body: some View {
        #if os(macOS)
        SettingsLink { Image(systemName: "gearshape") }
            .buttonStyle(.plain).foregroundStyle(Theme.secondaryLabel)
            .help(Messages.t("X-080")).accessibilityLabel(Messages.t("X-080"))
        #else
        EmptyView()
        #endif
    }
}

/// Scroll view for the iDeb page that can also be moved by dragging it with the mouse (click and drag), in
/// every direction, which a plain ScrollView does not do on a Mac. Touch screens already move it with a
/// finger, so there `dragPans` is off. Trackpad / mouse-wheel scrolling works everywhere.
/// Drag-to-move needs iOS 18 / macOS 15; on macOS 14 the page only scrolls.
struct PageScrollView<Content: View>: View {
    var dragPans: Bool = PointerDevice.isMac
    @ViewBuilder var content: Content

    var body: some View {
        if #available(iOS 18, macOS 15, *) {
            DragPanScrollView(dragPans: dragPans, content: content)
        } else {
            ScrollView([.vertical, .horizontal]) { content }
        }
    }
}

enum PointerDevice {
    /// The Mac app, or the iPad app running on a Mac.
    static var isMac: Bool {
        #if os(macOS)
        return true
        #else
        return ProcessInfo.processInfo.isiOSAppOnMac || ProcessInfo.processInfo.isMacCatalystApp
        #endif
    }
}

@available(iOS 18, macOS 15, *)
private struct DragPanScrollView<Content: View>: View {
    var dragPans: Bool
    var content: Content
    @State private var position = ScrollPosition()
    @State private var geometry: ScrollGeometry?
    /// Scroll offset when the drag started; nil while no drag is going on.
    @State private var dragStart: CGPoint?

    var body: some View {
        ScrollView([.vertical, .horizontal]) { content }
            .scrollPosition($position)
            .onScrollGeometryChange(for: ScrollGeometry.self, of: { $0 }) { _, g in geometry = g }
            .gesture(
                DragGesture(minimumDistance: 2)
                    .onChanged { v in
                        guard let g = geometry else { return }
                        let start = dragStart ?? g.contentOffset
                        if dragStart == nil { dragStart = start }
                        // Keep the page inside the scroll range (the content moves with the pointer).
                        let minX = -g.contentInsets.leading, minY = -g.contentInsets.top
                        let maxX = max(minX, g.contentSize.width - g.containerSize.width + g.contentInsets.trailing)
                        let maxY = max(minY, g.contentSize.height - g.containerSize.height + g.contentInsets.bottom)
                        position.scrollTo(point: CGPoint(x: min(maxX, max(minX, start.x - v.translation.width)),
                                                         y: min(maxY, max(minY, start.y - v.translation.height))))
                    }
                    .onEnded { _ in dragStart = nil },
                including: dragPans ? .all : .subviews)
    }
}
