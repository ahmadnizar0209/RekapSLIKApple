// Screen 2, option B (wide): brand panel with the progress ring; file card, three steps, the on-device
// note and "Batal".
import SwiftUI
import SLIKEngine

struct ProcessingScreenWide: View {
    @Environment(AppEnvironment.self) private var env

    var body: some View {
        let vm = env.processing!
        let p = vm.progress
        HStack(spacing: 0) {
            BrandPanel {
                BrandHeader()
                Spacer()
                VStack(spacing: 28) {
                    ProgressRing(fraction: vm.fraction, percent: vm.percentText,
                                 caption: Messages.f("M-205", p.page, max(p.totalPages, p.page)))
                    Text(Messages.t("M-201")).font(.title3).foregroundStyle(Theme.onBrand)
                }
                .frame(maxWidth: .infinity)
                Spacer()
                Spacer()
            }
            .frame(width: 400)

            VStack(alignment: .leading, spacing: 16) {
                Text(Messages.t("M-201")).sectionLabelStyle()
                FileCard(systemImage: "doc.text", name: vm.fileName,
                         detail: [Messages.typeName(vm.debtorType),
                                  p.totalPages > 0 ? Messages.f("X-010", p.totalPages) : nil,
                                  Messages.fileSize(vm.fileSize)].compactMap { $0 }.joined(separator: " · "))
                VStack(alignment: .leading, spacing: 12) {
                    step(.readingPDF, "M-202", current: p.step)
                    step(.readingFacilities, "M-203", current: p.step)
                    step(.preparingPreview, "M-204", current: p.step)
                }
                Text(Messages.t("M-206")).font(.callout).foregroundStyle(Theme.secondaryLabel)
                    .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: Theme.smallRadius).fill(Theme.accentSoft))
                Button(Messages.t("M-207")) { env.processing.cancel() }
                    .buttonStyle(SecondaryButtonStyle())
                    .keyboardShortcut(.cancelAction)
                Spacer()
            }
            .padding(.horizontal, 44).padding(.vertical, 40)
            .frame(maxWidth: 760, maxHeight: .infinity, alignment: .topLeading)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.background)
        }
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
            .frame(width: 20)
            Text(Messages.t(id)).font(s == current ? .body.weight(.semibold) : .body)
                .foregroundStyle(s > current ? Theme.secondaryLabel : Theme.label)
        }
    }
}
