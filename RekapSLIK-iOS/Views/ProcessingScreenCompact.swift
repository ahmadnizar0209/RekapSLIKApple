// iPhone processing screen (Screen 2, option B, compact): emerald panel with the progress ring, the
// file card, the three steps (M-202..M-204), the on-device note (M-206) and "Batal".
import SwiftUI
import SLIKEngine

struct ProcessingScreenCompact: View {
    @Environment(AppEnvironment.self) private var env

    var body: some View {
        let vm = env.processing!
        let p = vm.progress
        VStack(spacing: 0) {
            VStack(spacing: 18) {
                HStack { BrandHeader(); Spacer() }
                ProgressRing(fraction: vm.fraction, percent: vm.percentText,
                             caption: Messages.f("M-205", p.page, max(p.totalPages, p.page)))
                    .scaleEffect(0.85)
                Text(Messages.t("M-201")).font(.headline).foregroundStyle(Theme.onBrand)
            }
            .padding(.horizontal, 20).padding(.top, 12).padding(.bottom, 24)
            .frame(maxWidth: .infinity)
            .background(Theme.brandGradient.ignoresSafeArea(edges: .top))

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    FileCard(systemImage: "doc.text", name: vm.fileName,
                             detail: [Messages.typeName(vm.debtorType),
                                      p.totalPages > 0 ? Messages.f("X-010", p.totalPages) : nil,
                                      Messages.fileSize(vm.fileSize)].compactMap { $0 }.joined(separator: " · "))
                    VStack(alignment: .leading, spacing: 12) {
                        step(.readingPDF, "M-202", current: p.step)
                        step(.readingFacilities, "M-203", current: p.step)
                        step(.preparingPreview, "M-204", current: p.step)
                    }
                    Text(Messages.t("M-206")).font(.footnote).foregroundStyle(Theme.secondaryLabel)
                        .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: Theme.smallRadius).fill(Theme.accentSoft))
                    Button { env.processing.cancel() } label: { Text(Messages.t("M-207")).frame(maxWidth: .infinity) }
                        .buttonStyle(SecondaryButtonStyle())
                }
                .padding(20)
            }
        }
        .background(Theme.background)
    }

    func step(_ s: EngineProgress.Step, _ id: String, current: EngineProgress.Step) -> some View {
        HStack(spacing: 10) {
            Group {
                if s < current {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.accent)
                } else if s == current {
                    ProgressView().controlSize(.small)
                } else {
                    Image(systemName: "circle").foregroundStyle(Theme.line)
                }
            }
            .frame(width: 22)
            Text(Messages.t(id)).font(s == current ? .body.weight(.semibold) : .body)
                .foregroundStyle(s > current ? Theme.secondaryLabel : Theme.label)
        }
    }
}
