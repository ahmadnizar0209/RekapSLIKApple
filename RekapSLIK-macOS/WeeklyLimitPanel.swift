// Upgrade panel when the free Mac version has used its 7 exports this week (approved design
// "Popup-WeeklyLimit B"): brand side with the benefits, "KUOTA GRATIS HABIS", countdown to Monday 00:00,
// price, gold "Beli RekapSLIK", "Nanti saja" and "Pulihkan pembelian". Reading and preview stay usable.
import SwiftUI

struct WeeklyLimitPanel: View {
    @Environment(AppEnvironment.self) private var env

    var body: some View {
        let vm = env.settingsModel!
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 18) {
                BrandHeader()
                Spacer().frame(height: 18)
                Text(Messages.t("M-602")).font(.title.weight(.bold)).foregroundStyle(Theme.onBrand)
                    .fixedSize(horizontal: false, vertical: true)
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(Messages.t("M-603").components(separatedBy: " · "), id: \.self) { b in
                        Label { Text(b).foregroundStyle(Theme.onBrand) } icon: {
                            Image(systemName: "checkmark").foregroundStyle(Theme.onBrandGold)
                        }
                        .font(.callout)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(26)
            .frame(width: 330)
            .frame(maxHeight: .infinity, alignment: .topLeading)
            .background(Theme.brandGradient)

            VStack(spacing: 14) {
                Text(Messages.t("M-601")).font(.caption.weight(.heavy)).tracking(0.8).foregroundStyle(Theme.flag)
                    .padding(.horizontal, 12).padding(.vertical, 5).background(Capsule().fill(Theme.flagBackground))
                TimelineView(.periodic(from: .now, by: 30)) { ctx in
                    let c = vm.countdown(now: ctx.date)
                    let words = Messages.f("M-604", c.days, c.hours, c.minutes)
                    VStack(spacing: 8) {
                        HStack(spacing: 10) {
                            box("\(c.days)", Self.unit(words, 1))
                            box(String(format: "%02d", c.hours), Self.unit(words, 3))
                            box(String(format: "%02d", c.minutes), Self.unit(words, 5))
                        }
                        Text(Self.tail(words)).font(.callout).foregroundStyle(Theme.secondaryLabel)
                            .multilineTextAlignment(.center)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(words)
                }
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(vm.priceText).font(.system(size: 30, weight: .bold)).foregroundStyle(Theme.primary)
                    Text(Messages.t("X-111")).font(.callout).foregroundStyle(Theme.secondaryLabel)
                }
                Button { env.settingsModel.buy() } label: {
                    Group {
                        if vm.isPurchasing { ProgressView().controlSize(.small) } else { Text(Messages.t("M-606")) }
                    }.frame(maxWidth: .infinity)
                }
                .buttonStyle(GoldButtonStyle())
                .keyboardShortcut(.defaultAction)
                .disabled(vm.isPurchasing || vm.isRestoring)
                HStack {
                    Button(Messages.t("M-607")) { env.settingsModel.notNow() }
                        .buttonStyle(.plain).font(.callout.weight(.semibold)).foregroundStyle(Theme.secondaryLabel)
                        .keyboardShortcut(.cancelAction)
                    Spacer()
                    Button(Messages.t("M-608")) { env.settingsModel.restore() }
                        .buttonStyle(LinkButtonStyle())
                        .disabled(vm.isPurchasing || vm.isRestoring)
                }
            }
            .padding(28)
            .frame(width: 420)
            .background(Theme.surface)
        }
        .frame(height: 340)
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .shadow(color: .black.opacity(0.25), radius: 24, y: 8)
    }

    func box(_ value: String, _ unit: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.system(size: 28, weight: .bold).monospacedDigit()).foregroundStyle(Theme.label)
            Text(unit).font(.caption).foregroundStyle(Theme.secondaryLabel)
        }
        .frame(width: 74, height: 64)
        .background(RoundedRectangle(cornerRadius: 10).stroke(Theme.line))
    }

    /// M-604 reads "{d} hari {h} jam {m} menit sampai …": word `index` is a unit name.
    static func unit(_ s: String, _ index: Int) -> String {
        let w = s.components(separatedBy: " ")
        return w.indices.contains(index) ? w[index] : ""
    }

    /// The sentence after the three numbers and units.
    static func tail(_ s: String) -> String {
        s.components(separatedBy: " ").dropFirst(6).joined(separator: " ")
    }
}
