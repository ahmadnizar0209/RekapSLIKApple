// Side panel of the review screen: the selected facility's fields, flag reason, "Tandai sudah dicek",
// "Buka halaman {n}" and Save. The iDeb page ("Hal." / "Buka halaman {n}") opens over the screen in a
// sheet instead of in the side panel, which was too small to read: on the iPad (landscape) the iPhone's
// page sheet (PagePeek); on the Mac a resizable sheet (PageViewer) with zoom, Sebelumnya / Berikutnya and
// "Selesai" (Esc).
import SwiftUI
import SLIKEngine
#if canImport(AppKit)
import AppKit
#elseif canImport(UIKit)
import UIKit
#endif

struct FacilityDetailPanel: View {
    @Environment(AppEnvironment.self) private var env
    #if os(iOS)
    @State private var detent: PresentationDetent = .large
    #endif

    var body: some View {
        let vm = env.review!
        #if os(iOS)
        panel(vm)
            .sheet(isPresented: Binding(get: { env.review?.pageViewer != nil },
                                        set: { if !$0 { env.review?.closePage() } })) {
                // Same view as the iPhone peek; on the iPad it opens at full page size, so the
                // "Buka halaman penuh" link (shown only below .large) stays hidden.
                PagePeek(detent: $detent, total: vm.document?.source.pageCount ?? 0)
                    .presentationDetents([.medium, .large], selection: $detent)
                    .presentationSizing(.page)
            }
        #else
        panel(vm)
            .sheet(isPresented: Binding(get: { env.review?.pageViewer != nil },
                                        set: { if !$0 { env.review?.closePage() } })) {
                if let pv = env.review?.pageViewer {
                    PageViewer(state: pv, total: vm.document?.source.pageCount ?? 0)
                        .environment(env)
                }
            }
        #endif
    }

    func panel(_ vm: ReviewViewModel) -> some View {
        Group {
            if let f = vm.selectedFacility {
                editor(vm, f)
            } else {
                VStack {
                    Spacer()
                    Text(Messages.t("X-049")).font(.callout).foregroundStyle(Theme.secondaryLabel)
                    Spacer()
                }.frame(maxWidth: .infinity)
            }
        }
        .card(padding: 14)
        .frame(maxHeight: .infinity)
    }

    func editor(_ vm: ReviewViewModel, _ f: Facility) -> some View {
        @Bindable var vm = vm
        return ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text(Messages.f("X-040", vm.rowNumber(of: f), f.page)).sectionLabelStyle()
                Text(f.namaBank + " · " + f.jenisFasilitas.replacingOccurrences(of: "Kredit/Pembiayaan - ", with: ""))
                    .font(.headline).foregroundStyle(Theme.label).fixedSize(horizontal: false, vertical: true)
                if let msg = vm.flagMessage(f) {
                    HStack(alignment: .top, spacing: 6) {
                        Image(systemName: "flag.fill").font(.caption)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(msg).font(.caption.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                            if f.checked { Text(Messages.t("M-316")).font(.caption2) }
                        }
                    }
                    .foregroundStyle(Theme.flag).padding(10).frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: Theme.smallRadius).fill(Theme.flagBackground))
                }
                field("X-041", $vm.draft.akad, .tanggalAkadTermuda, f, placeholder: Messages.t("X-050"), flagged: f.flags.contains(.akadEmpty) && f.tanggalAkadTermuda == nil)
                HStack(spacing: 10) {
                    field("X-033", $vm.draft.plafond, .plafond, f)
                    field("X-034", $vm.draft.outstanding, .outstanding, f)
                }
                HStack(spacing: 10) {
                    field("X-042", $vm.draft.pricing, .pricing, f)
                    field("X-043", $vm.draft.tenor, .tenor, f)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(Messages.t("X-044")).font(.caption).foregroundStyle(Theme.secondaryLabel)
                    HStack(spacing: 6) {
                        input($vm.draft.kolTerburuk, .kolTerburuk, f)
                        Text(verbatim: "/").foregroundStyle(Theme.secondaryLabel)
                        input($vm.draft.kolTerkini, .kolTerkini, f)
                    }
                }
                HStack(spacing: 10) {
                    field("X-045", $vm.draft.restrukturKe, .restrukturKe, f)
                    field("X-046", $vm.draft.jaminan, .jaminan, f)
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
                    Button { env.review.openPage(f.page) } label: { Text(Messages.f("M-317", f.page) + " ›") }
                        .buttonStyle(LinkButtonStyle())
                }
                Button(Messages.t("M-318")) { env.review.saveDraft() }
                    .buttonStyle(SecondaryButtonStyle(tint: Theme.accent))
                    .disabled(vm.draft == FacilityDraft(f))
            }
        }
    }

    func field(_ label: String, _ text: Binding<String>, _ c: FacilityColumn, _ f: Facility, placeholder: String = "", flagged: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(Messages.t(label)).font(.caption).foregroundStyle(Theme.secondaryLabel)
            input(text, c, f, placeholder: placeholder, flagged: flagged)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    func input(_ text: Binding<String>, _ c: FacilityColumn, _ f: Facility, placeholder: String = "", flagged: Bool = false) -> some View {
        let invalid = env.review.invalidFields.contains(c)
        let edited = f.edited.contains(c)
        return TextField(placeholder, text: text)
            .textFieldStyle(.plain)
            .font([.plafond, .outstanding, .pricing, .tenor].contains(c) ? Theme.amountSmall : .callout)
            .padding(.horizontal, 8).padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 6).fill(edited ? Theme.edited : (flagged ? Theme.flagBackground : Theme.background)))
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(invalid ? Theme.error : (edited ? Theme.editedBorder : (flagged ? Theme.flag : Theme.line))))
    }
}

/// The iDeb page in a sheet on the Mac (rendered from the PDF in memory; nothing is saved). Same layout
/// as the iPhone / iPad page sheet (PagePeek): title and green "Selesai" on top, the page at the sheet's
/// width, Sebelumnya / Halaman x / y / Berikutnya below; plus the Mac's zoom buttons.
struct PageViewer: View {
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss
    var state: PageViewerState
    var total: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Text(Messages.f("M-401", state.page)).font(.headline).foregroundStyle(Theme.label)
                Spacer()
                Button { env.review.zoom(-0.25) } label: { Image(systemName: "minus") }
                    .help(Messages.t("X-094")).accessibilityLabel(Messages.t("X-094"))
                Text(verbatim: "\(Int(state.zoom * 100))%").font(.caption.monospacedDigit()).foregroundStyle(Theme.secondaryLabel).frame(width: 44)
                Button { env.review.zoom(0.25) } label: { Image(systemName: "plus") }
                    .help(Messages.t("X-093")).accessibilityLabel(Messages.t("X-093"))
                // "Selesai" (or Esc) closes the page and returns to the review; the sheet's dismissal
                // clears the page viewer.
                Button(Messages.t("M-515")) { dismiss() }
                    .buttonStyle(.borderedProminent).tint(Theme.accent)
                    .keyboardShortcut(.cancelAction)
                    .padding(.leading, 8)
            }
            ScrollView([.vertical, .horizontal]) {
                if let img = state.image, let image = Self.image(img.png) {
                    // 100% = the page fills the sheet's width; zoom scales from there.
                    image.resizable().interpolation(.high).aspectRatio(contentMode: .fit)
                        .containerRelativeFrame(.horizontal) { w, _ in max(100, (w - 16) * state.zoom) }
                        .background(.white)
                        .shadow(color: .black.opacity(0.12), radius: 4, y: 1)
                        .padding(8)
                } else if state.failed {
                    Image(systemName: "doc.questionmark").font(.largeTitle).foregroundStyle(Theme.secondaryLabel).padding(40)
                } else {
                    ProgressView().padding(40)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(RoundedRectangle(cornerRadius: Theme.smallRadius).fill(Theme.background))
            HStack {
                Button { env.review.stepPage(-1) } label: { Label(Messages.pair("M-407", 0), systemImage: "chevron.left") }
                    .disabled(state.page <= 1)
                Spacer()
                Text(Messages.f("M-402", state.page, total)).font(.callout.weight(.semibold).monospacedDigit())
                    .foregroundStyle(Theme.secondaryLabel)
                Spacer()
                Button { env.review.stepPage(1) } label: { Label(Messages.pair("M-407", 1), systemImage: "chevron.right") }
                    .disabled(state.page >= total)
            }
        }
        .padding(16)
        .frame(minWidth: 620, idealWidth: 760, maxWidth: .infinity, minHeight: 560, idealHeight: 860, maxHeight: .infinity)
        .background(Theme.surface)
    }

    static func image(_ png: Data) -> Image? {
        #if canImport(AppKit)
        return NSImage(data: png).map { Image(nsImage: $0) }
        #elseif canImport(UIKit)
        return UIImage(data: png).map { Image(uiImage: $0) }
        #endif
    }
}
