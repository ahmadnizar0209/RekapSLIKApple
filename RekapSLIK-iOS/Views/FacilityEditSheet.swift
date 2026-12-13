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
struct PagePeek: View {
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss
    @Binding var detent: PresentationDetent
    var total: Int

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
                Button(Messages.t("M-515")) { dismiss() }
                    .buttonStyle(.borderedProminent).tint(Theme.accent)
                    .keyboardShortcut(.cancelAction)
            }
            Text(Messages.t("M-405")).font(.caption).foregroundStyle(Theme.secondaryLabel)
            ScrollView([.vertical, .horizontal]) {
                if let img = pv?.image, let image = PageViewer.image(img.png) {
                    image.resizable().interpolation(.high).aspectRatio(contentMode: .fit)
                        .containerRelativeFrame(.horizontal)
                        .background(.white)
                } else if pv?.failed == true {
                    Image(systemName: "doc.questionmark").font(.largeTitle).foregroundStyle(Theme.secondaryLabel).padding(40)
                } else {
                    ProgressView().padding(40)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(RoundedRectangle(cornerRadius: Theme.smallRadius).fill(Theme.background))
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
