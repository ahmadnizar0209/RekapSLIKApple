// iPhone edit form for one facility (Tanggal Akad Termuda, Plafond, Outstanding, Pricing, Tenor (bln),
// Kol Terburuk / Terkini, Restruktur Ke-, Jaminan) with Simpan and "Tandai sudah dicek", plus the
// quick peek of the iDeb page in a half sheet (M-404, M-405) with "Buka halaman penuh" (M-406) and
// Sebelumnya / Berikutnya (M-407).
import SwiftUI
import SLIKEngine

struct FacilityEditSheet: View {
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss
    @State private var peek = false
    @State private var detent: PresentationDetent = .medium

    var body: some View {
        let vm = env.review!
        @Bindable var bvm = vm
        NavigationStack {
            if let f = vm.selectedFacility {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(f.namaBank + " · " + f.jenisFasilitas.replacingOccurrences(of: "Kredit/Pembiayaan - ", with: ""))
                            .font(.subheadline).foregroundStyle(Theme.secondaryLabel)
                        if let msg = vm.flagMessage(f) {
                            Label(msg, systemImage: "flag.fill").font(.footnote.weight(.semibold)).foregroundStyle(Theme.flag)
                                .padding(10).frame(maxWidth: .infinity, alignment: .leading)
                                .background(RoundedRectangle(cornerRadius: Theme.smallRadius).fill(Theme.flagBackground))
                        }
                        field("X-041", $bvm.draft.akad, .tanggalAkadTermuda, f, placeholder: Messages.t("X-050"),
                              flagged: f.flags.contains(.akadEmpty) && f.tanggalAkadTermuda == nil, keyboard: .numbersAndPunctuation)
                        HStack(spacing: 10) {
                            field("X-033", $bvm.draft.plafond, .plafond, f, keyboard: .numberPad)
                            field("X-034", $bvm.draft.outstanding, .outstanding, f, keyboard: .numberPad)
                        }
                        HStack(spacing: 10) {
                            field("X-042", $bvm.draft.pricing, .pricing, f, keyboard: .decimalPad)
                            field("X-043", $bvm.draft.tenor, .tenor, f, keyboard: .numberPad)
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            Text(Messages.t("X-044")).font(.caption).foregroundStyle(Theme.secondaryLabel)
                            HStack(spacing: 6) {
                                input($bvm.draft.kolTerburuk, .kolTerburuk, f, keyboard: .numberPad)
                                Text(verbatim: "/").foregroundStyle(Theme.secondaryLabel)
                                input($bvm.draft.kolTerkini, .kolTerkini, f, keyboard: .numberPad)
                            }
                        }
                        HStack(spacing: 10) {
                            field("X-045", $bvm.draft.restrukturKe, .restrukturKe, f, keyboard: .numberPad)
                            field("X-046", $bvm.draft.jaminan, .jaminan, f)
                        }
                        if !vm.invalidFields.isEmpty {
                            Text(vm.invalidFields.contains(.tanggalAkadTermuda) ? Messages.t("X-051") : Messages.t("X-052"))
                                .font(.caption).foregroundStyle(Theme.error)
                        }
                        HStack {
                            if !f.flags.isEmpty && !f.checked {
                                Button(Messages.t("M-316")) { env.review.markChecked() }.buttonStyle(ChipButtonStyle())
                            } else if !f.edited.isEmpty {
                                EditedBadge()
                            }
                            Spacer()
                            Button { env.review.openPage(f.page); detent = .medium; peek = true } label: {
                                Text(Messages.f("M-317", f.page) + " ›")
                            }
                            .buttonStyle(LinkButtonStyle())
                        }
                    }
                    .padding(16)
                }
                .safeAreaInset(edge: .bottom) {
                    Button { env.review.saveDraft(); if env.review.invalidFields.isEmpty { dismiss() } } label: {
                        Text(Messages.t("M-318")).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(GoldButtonStyle())
                    .padding(16)
                    .background(Theme.background)
                }
                .navigationTitle(Messages.f("X-120", vm.rowNumber(of: f)))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button(Messages.t("M-805")) { dismiss() } }
                    ToolbarItem(placement: .primaryAction) {
                        Button { env.review.openPage(f.page); detent = .medium; peek = true } label: {
                            Text(Messages.t("X-103") + " \(f.page)").underline()
                        }
                    }
                }
                .sheet(isPresented: $peek, onDismiss: { env.review.closePage() }) {
                    PagePeek(detent: $detent, total: vm.document?.source.pageCount ?? 0)
                        .presentationDetents([.medium, .large], selection: $detent)
                        // Passed on explicitly: on a Mac the sheet does not inherit AppEnvironment.
                        .environment(env)
                        .environment(\.locale, AppLanguage.shared.locale)
                }
            }
        }
        .background(Theme.background)
    }

    func field(_ label: String, _ text: Binding<String>, _ c: FacilityColumn, _ f: Facility, placeholder: String = "",
               flagged: Bool = false, keyboard: UIKeyboardType = .default) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(Messages.t(label)).font(.caption).foregroundStyle(Theme.secondaryLabel)
            input(text, c, f, placeholder: placeholder, flagged: flagged, keyboard: keyboard)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    func input(_ text: Binding<String>, _ c: FacilityColumn, _ f: Facility, placeholder: String = "",
               flagged: Bool = false, keyboard: UIKeyboardType = .default) -> some View {
        let invalid = env.review.invalidFields.contains(c)
        let edited = f.edited.contains(c)
        return TextField(placeholder, text: text)
            .keyboardType(keyboard)
            .font([.plafond, .outstanding, .pricing, .tenor].contains(c) ? Theme.amountSmall : .callout)
            .padding(.horizontal, 10).padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 8).fill(edited ? Theme.edited : (flagged ? Theme.flagBackground : Theme.surface)))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(invalid ? Theme.error : (edited ? Theme.editedBorder : (flagged ? Theme.flag : Theme.line))))
    }
}

/// Quick peek of the iDeb page (half sheet); "Buka halaman penuh" opens it to full height; "Selesai" closes it.
/// Zoom: pinch on the page, or − / + (also Cmd - / Cmd + with a keyboard), 50% to 300%; 100% = sheet width.
struct PagePeek: View {
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss
    @Binding var detent: PresentationDetent
    var total: Int
    /// What "Selesai" does; nil = close the sheet. The iPad's floating panel passes its own.
    var close: (() -> Void)? = nil
    /// Zoom when the pinch started; nil while no pinch is going on.
    @State private var pinchStart: Double?

    var body: some View {
        let pv = env.review.pageViewer
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(Messages.f("M-404", pv?.page ?? 0)).font(.headline).foregroundStyle(Theme.label)
                Spacer()
                if detent != .large {
                    Button(Messages.t("M-406")) { detent = .large }.buttonStyle(LinkButtonStyle())
                }
                // "Selesai" closes the page and returns to the review (iPad) or the edit form (iPhone);
                // the sheet's dismissal clears the page viewer.
                Button(Messages.t("M-515")) { if let close { close() } else { dismiss() } }
                    .buttonStyle(.borderedProminent).tint(Theme.accent)
                    .keyboardShortcut(.cancelAction)
            }
            HStack(spacing: 6) {
                Text(Messages.t("M-405")).font(.caption).foregroundStyle(Theme.secondaryLabel)
                Spacer()
                Button { env.review.zoom(-0.25) } label: { Image(systemName: "minus.magnifyingglass") }
                    .disabled((pv?.zoom ?? 1) <= 0.5)
                    .keyboardShortcut("-", modifiers: .command)
                    .accessibilityLabel(Messages.t("X-094"))
                Text(verbatim: "\(Int((pv?.zoom ?? 1) * 100))%").font(.caption.monospacedDigit())
                    .foregroundStyle(Theme.secondaryLabel).frame(minWidth: 40)
                Button { env.review.zoom(0.25) } label: { Image(systemName: "plus.magnifyingglass") }
                    .disabled((pv?.zoom ?? 1) >= 3)
                    .keyboardShortcut("=", modifiers: .command)
                    .accessibilityLabel(Messages.t("X-093"))
            }
            .font(.body.weight(.semibold)).tint(Theme.accent)
            // Scrolls, and on a Mac the page can also be moved by click-and-drag.
            PageScrollView {
                if let img = pv?.image, let image = PageViewer.image(img.png) {
                    image.resizable().interpolation(.high).aspectRatio(contentMode: .fit)
                        .containerRelativeFrame(.horizontal) { w, _ in w * (pv?.zoom ?? 1) }
                        .background(.white)
                } else if pv?.failed == true {
                    Image(systemName: "doc.questionmark").font(.largeTitle).foregroundStyle(Theme.secondaryLabel).padding(40)
                } else {
                    ProgressView().padding(40)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(RoundedRectangle(cornerRadius: Theme.smallRadius).fill(Theme.background))
            // Pinch to zoom (trackpad pinch on a Mac); the view model keeps it within 50%–300%.
            .simultaneousGesture(
                MagnifyGesture()
                    .onChanged { g in
                        let start = pinchStart ?? (pv?.zoom ?? 1)
                        if pinchStart == nil { pinchStart = start }
                        env.review.zoom(start * g.magnification - (env.review.pageViewer?.zoom ?? 1))
                    }
                    .onEnded { _ in pinchStart = nil }
            )
            HStack {
                Button { env.review.stepPage(-1) } label: { Label(Messages.pair("M-407", 0), systemImage: "chevron.left") }
                    .disabled((pv?.page ?? 1) <= 1)
                Spacer()
                Text(Messages.f("M-402", pv?.page ?? 0, total)).font(.footnote.monospacedDigit()).foregroundStyle(Theme.secondaryLabel)
                Spacer()
                Button { env.review.stepPage(1) } label: { Label(Messages.pair("M-407", 1), systemImage: "chevron.right") }
                    .disabled((pv?.page ?? total) >= total)
            }
            .font(.callout.weight(.semibold))
        }
        .padding(16)
    }
}

/// The iDeb page on the iPad (wide layout, also the iPad app on a Mac): a panel floating over the review
/// screen instead of a fixed sheet. Drag the bar on top to move it, the corner at bottom right to resize it;
/// the table stays usable behind it. Inside: the same page view as the iPhone (PagePeek), "Selesai" / Esc closes.
struct FloatingPagePanel: View {
    @Environment(AppEnvironment.self) private var env
    /// Panel centre relative to the screen centre, and its size; nil = not moved / resized yet.
    @State private var offset: CGSize = .zero
    @State private var size: CGSize?
    @State private var moveStart: CGSize?
    @State private var resizeStart: CGSize?
    static let minSize = CGSize(width: 380, height: 420)

    var body: some View {
        GeometryReader { geo in
            if let vm = env.review, vm.pageViewer != nil {
                let area = geo.size
                let s = clampSize(size ?? CGSize(width: min(760, area.width * 0.6), height: area.height - 40), in: area)
                let o = clampOffset(offset, size: s, in: area)
                VStack(spacing: 0) {
                    moveBar(area: area, size: s)
                    PagePeek(detent: .constant(.large), total: vm.document?.source.pageCount ?? 0,
                             close: { env.review?.closePage() })
                        .padding(.top, -8)
                }
                .frame(width: s.width, height: s.height)
                .overlay(alignment: .bottomTrailing) { resizeHandle(area: area, size: s) }
                .background(RoundedRectangle(cornerRadius: 16).fill(Theme.surface))
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(Theme.line))
                .shadow(color: .black.opacity(0.25), radius: 18, y: 6)
                .position(x: area.width / 2 + o.width, y: area.height / 2 + o.height)
                .transition(.opacity)
            }
        }
    }

    /// Grab bar: dragging it moves the panel (kept so the bar stays on screen).
    func moveBar(area: CGSize, size: CGSize) -> some View {
        Capsule().fill(Theme.secondaryLabel.opacity(0.5)).frame(width: 44, height: 5)
            .frame(maxWidth: .infinity).frame(height: 22)
            .contentShape(Rectangle())
            // Measured on the screen, not on the bar / handle itself: they move with the panel, so a local
            // translation fed back into itself and the panel flickered while being dragged.
            .gesture(DragGesture(minimumDistance: 1, coordinateSpace: .global)
                .onChanged { v in
                    let start = moveStart ?? clampOffset(offset, size: size, in: area)
                    if moveStart == nil { moveStart = start }
                    offset = clampOffset(CGSize(width: start.width + v.translation.width,
                                                height: start.height + v.translation.height), size: size, in: area)
                }
                .onEnded { _ in moveStart = nil })
            .accessibilityHidden(true)
    }

    /// Corner handle: dragging it resizes the panel, its top-left corner staying in place.
    func resizeHandle(area: CGSize, size: CGSize) -> some View {
        Image(systemName: "arrow.up.left.and.arrow.down.right")
            .font(.caption.weight(.bold)).foregroundStyle(Theme.secondaryLabel)
            .frame(width: 28, height: 28)
            .background(Circle().fill(Theme.background))
            .padding(6)
            .contentShape(Rectangle())
            // Measured on the screen, not on the bar / handle itself: they move with the panel, so a local
            // translation fed back into itself and the panel flickered while being dragged.
            .gesture(DragGesture(minimumDistance: 1, coordinateSpace: .global)
                .onChanged { v in
                    let start = resizeStart ?? size
                    if resizeStart == nil { resizeStart = start }
                    let new = clampSize(CGSize(width: start.width + v.translation.width,
                                               height: start.height + v.translation.height), in: area)
                    // Grow to the right / down: move the centre by half the change.
                    let cur = clampSize(self.size ?? size, in: area)
                    offset.width += (new.width - cur.width) / 2
                    offset.height += (new.height - cur.height) / 2
                    self.size = new
                }
                .onEnded { _ in resizeStart = nil })
            .accessibilityHidden(true)
    }

    func clampSize(_ s: CGSize, in area: CGSize) -> CGSize {
        CGSize(width: min(max(s.width, Self.minSize.width), max(Self.minSize.width, area.width - 16)),
               height: min(max(s.height, Self.minSize.height), max(Self.minSize.height, area.height - 16)))
    }

    /// Keeps the whole panel inside the screen.
    func clampOffset(_ o: CGSize, size: CGSize, in area: CGSize) -> CGSize {
        let mx = max(0, (area.width - size.width) / 2), my = max(0, (area.height - size.height) / 2)
        return CGSize(width: min(mx, max(-mx, o.width)), height: min(my, max(-my, o.height)))
    }
}
