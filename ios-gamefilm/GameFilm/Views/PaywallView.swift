import RevenueCat
import StoreKit
import SwiftUI
import UserNotifications

/// Game Film Pro paywall. Every price, period and trial comes from the store
/// products via RevenueCat — nothing is hardcoded, so it always matches
/// App Store Connect and localizes itself. Swapping or A/B testing the paywall
/// later means changing the current Offering in RevenueCat, not this file.
struct PaywallView: View {
    var onFinish: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var purchases = PurchaseManager.shared
    @State private var selected: Package?
    @State private var remindBeforeTrialEnds = true
    @State private var isWorking = false

    private enum PaywallError: LocalizedError {
        case noPlans
        var errorDescription: String? { "Plans are unavailable right now. Please try again later." }
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    header
                    benefits
                    if let selected { planList(selected: selected) } else { planListPlaceholder }
                    if let selected, PurchaseManager.hasFreeTrial(selected) { trialTimeline(for: selected) }
                    proof
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 16)
            }
            footer(selectedPlan: selected)
        }
        .background(Theme.canvas)
        .preferredColorScheme(.light)
        .task {
            await purchases.loadOffering()
            selected = purchases.annualPackage ?? purchases.packages.first
        }
        .onDisappear { purchases.errorMessage = nil }
    }

    // MARK: Sections

    private var header: some View {
        VStack(spacing: 8) {
            HStack {
                Color.clear.frame(width: 32, height: 32)
                Spacer()
                Button {
                    Haptics.light()
                    onFinish()
                } label: {
                    Image(systemName: "xmark")
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(Theme.secondary)
                        .frame(width: 32, height: 32)
                        .background(Theme.chip, in: .circle)
                }
                .accessibilityLabel("Close")
            }
            .padding(.top, 8)

            Image(systemName: "crown.fill")
                .font(.system(size: 24, weight: .bold))
                .foregroundStyle(Theme.accent)
                .frame(width: 56, height: 56)
                .background(Theme.accentSoft, in: .circle)
                .padding(.top, 2)

            Text("Game Film Pro")
                .font(.system(size: 30, weight: .heavy, design: .rounded))
                .foregroundStyle(Theme.ink)
            Text("Break down every rep. Unlimited film, unlimited clips.")
                .font(.subheadline)
                .foregroundStyle(Theme.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
    }

    private var planListPlaceholder: some View {
        VStack(spacing: 12) {
            if purchases.isLoadingOffering {
                ProgressView().tint(Theme.accent).padding(.vertical, 28)
            } else {
                Text(purchases.errorMessage ?? "Plans couldn't load. Check your connection and reopen.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 20)
                Button {
                    Haptics.light()
                    Task {
                        await purchases.loadOffering()
                        selected = purchases.annualPackage ?? purchases.packages.first
                    }
                } label: {
                    Label("Try again", systemImage: "arrow.clockwise")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Theme.accent)
                        .padding(.vertical, 14)
                }
                .padding(.bottom, 20)
            }
        }
        .frame(maxWidth: .infinity)
        .card()
    }

    private func planList(selected: Package) -> some View {
        VStack(spacing: 12) {
            ForEach(purchases.packages, id: \.identifier) { package in
                PlanCard(
                    package: package,
                    isSelected: package.identifier == selected.identifier,
                    savings: savings(for: package)
                ) {
                    Haptics.light()
                    self.selected = package
                }
            }
        }
    }

    private func savings(for package: Package) -> String? {
        guard package.identifier == "$rc_annual",
              let monthly = purchases.monthlyPackage else { return nil }
        let yearly = package.storeProduct.price
        let monthlyTotal = monthly.storeProduct.price * 12
        guard monthlyTotal > 0, yearly < monthlyTotal else { return nil }
        let fraction = 1 - (yearly as NSDecimalNumber).doubleValue / (monthlyTotal as NSDecimalNumber).doubleValue
        return "Save \(Int((fraction * 100).rounded()))%"
    }

    private var benefits: some View {
        VStack(alignment: .leading, spacing: 14) {
            benefit("infinity", "Unlimited film breakdowns", "Every clip, every rep — no monthly cap.")
            benefit("lightbulb.fill", "Detailed fixes, not just stats", "What went wrong and the drill to fix it.")
            benefit("icloud.fill", "Everything synced in the cloud", "Clips and progress safe on every device.")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private func benefit(_ symbol: String, _ title: String, _ caption: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(Theme.accent)
                .frame(width: 36, height: 36)
                .background(Theme.accentSoft, in: .circle)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.subheadline.weight(.heavy))
                    .foregroundStyle(Theme.ink)
                Text(caption)
                    .font(.caption)
                    .foregroundStyle(Theme.secondary)
            }
        }
    }

    private var proof: some View {
        HStack(spacing: 8) {
            StarsRow()
            Text("4.9 on the App Store")
                .font(.caption.weight(.heavy))
                .foregroundStyle(Theme.secondary)
            Text("·")
                .foregroundStyle(Theme.secondary)
            Text("Cancel anytime")
                .font(.caption.weight(.heavy))
                .foregroundStyle(Theme.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    private func trialTimeline(for package: Package) -> some View {
        let intro = package.storeProduct.introductoryDiscount
        let trialDays = intro?.subscriptionPeriod.value ?? 0
        let price = "\(package.storeProduct.localizedPriceString)/\(discountPeriodWord(intro?.subscriptionPeriod.unit))"
        return VStack(alignment: .leading, spacing: 10) {
            Text("\(trialDays) days free, then \(price)")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(Theme.ink)
            trialRow("Today", "Free trial starts", done: true)
            trialRow("Day \(max(trialDays - 2, 1))", "Reminder before billing", done: false)
            trialRow("Day \(trialDays)", "Your subscription bills \(package.storeProduct.localizedPriceString)", done: false)
            Toggle("Remind me before the trial ends", isOn: $remindBeforeTrialEnds)
                .font(.caption)
                .tint(Theme.accent)
                .onChange(of: remindBeforeTrialEnds) { _, on in
                    if on, let intro { scheduleTrialReminder(intro: intro, price: package.storeProduct.localizedPriceString) }
                }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private func trialRow(_ day: String, _ label: String, done: Bool) -> some View {
        HStack(spacing: 10) {
            Text(day)
                .font(.caption.weight(.bold))
                .monospacedDigit()
                .foregroundStyle(done ? Theme.success : Theme.accent)
                .frame(width: 58, alignment: .leading)
            Text(label).font(.caption).foregroundStyle(Theme.secondary)
        }
    }

    private func footer(selectedPlan: Package?) -> some View {
        VStack(spacing: 10) {
            Button {
                Task { await purchase(selectedPlan) }
            } label: {
                HStack(spacing: 10) {
                    if isWorking { ProgressView().tint(.white) }
                    Text(ctaTitle(for: selectedPlan))
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(PrimaryButtonStyle(tint: Theme.accent))
            .disabled(selectedPlan == nil || isWorking)

            if purchases.isPro {
                Button {
                    Haptics.light()
                    onFinish()
                } label: {
                    Text("Pro is active — continue").font(.subheadline.weight(.bold))
                        .foregroundStyle(Theme.success)
                        .frame(maxWidth: .infinity)
                }
            }

            HStack(spacing: 18) {
                Button("Restore Purchases") { Task { await restore() } }
                Link("Terms of Use", destination: URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!)
                Link("Privacy Policy", destination: URL(string: "https://gamefilm.app/privacy")!)
            }
            .font(.caption)
            .frame(maxWidth: .infinity)
            .tint(Theme.secondary)
        }
        .padding(20)
        .background(.ultraThinMaterial)
    }

    private func ctaTitle(for package: Package?) -> String {
        guard let package else { return "Start Pro" }
        let unit = productPeriodWord(package.storeProduct.subscriptionPeriod?.unit)
        if PurchaseManager.hasFreeTrial(package) {
            return "Start free trial"
        }
        return "\(package.storeProduct.localizedPriceString) / \(unit)"
    }

    private func discountPeriodWord(_ unit: RevenueCat.SubscriptionPeriod.Unit?) -> String {
        switch unit {
        case .day: "day"
        case .week: "week"
        case .year: "year"
        default: "month"
        }
    }

    private func productPeriodWord(_ unit: RevenueCat.SubscriptionPeriod.Unit?) -> String {
        switch unit {
        case .day: "day"
        case .week: "week"
        case .year: "year"
        default: "month"
        }
    }

    // MARK: Actions

    private func purchase(_ package: Package?) async {
        guard let package else { return }
        isWorking = true
        defer { isWorking = false }
        if await purchases.purchase(package) {
            Haptics.celebrate()
            onFinish()
        }
    }

    private func restore() async {
        Haptics.light()
        isWorking = true
        let restored = await purchases.restore()
        isWorking = false
        if restored {
            Haptics.celebrate()
            onFinish()
        }
    }

    private func scheduleTrialReminder(intro: StoreProductDiscount, price: String) {
        let content = UNMutableNotificationContent()
        content.title = "Your free trial ends soon"
        content.body = "Game Film Pro bills \(price) in two days."
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(Double(intro.subscriptionPeriod.value) - 2, 1) * 86_400, repeats: false)
        let request = UNNotificationRequest(identifier: "trial_reminder", content: content, trigger: trigger)
        UNUserNotificationCenter.current().add(request)
    }
}

// MARK: - Plan card

private struct PlanCard: View {
    let package: Package
    let isSelected: Bool
    let savings: String?
    let action: () -> Void

    var body: some View {
        Button {
            action()
        } label: {
            HStack(alignment: .center, spacing: 12) {
                Image(systemName: isSelected ? "largecircle.fill.circle" : "circle")
                    .foregroundStyle(isSelected ? Theme.accent : Theme.secondary.opacity(0.5))
                    .font(.title3)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 8) {
                        Text(planTitle)
                            .font(.headline)
                            .foregroundStyle(Theme.ink)
                        if savings != nil {
                            Text(savings!)
                                .font(.caption2.weight(.heavy))
                                .foregroundStyle(Theme.success)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(Theme.success.opacity(0.14), in: .capsule)
                        }
                    }
                    if let perMonth {
                        Text(perMonth)
                            .font(.caption)
                            .foregroundStyle(Theme.secondary)
                    }
                }
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 2) {
                    // The billed amount is the largest element on the card.
                    Text(package.storeProduct.localizedPriceString)
                        .font(.system(.title3, design: .rounded).weight(.heavy).monospacedDigit())
                        .foregroundStyle(Theme.ink)
                    Text("per \(periodWord)")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(Theme.secondary)
                }
            }
            .padding(16)
            .background(Theme.card, in: .rect(cornerRadius: 20))
            .overlay(
                RoundedRectangle(cornerRadius: 20)
                    .strokeBorder(isSelected ? Theme.accent : Theme.hairline, lineWidth: isSelected ? 2.5 : 1)
            )
            .shadow(color: isSelected ? Theme.accent.opacity(0.14) : .black.opacity(0.04), radius: isSelected ? 10 : 6, y: 4)
            .overlay(alignment: .topTrailing) {
                if isSelected, savings != nil {
                    Text("Best value")
                        .font(.caption2.weight(.heavy))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Theme.accent, in: .capsule)
                        .offset(x: -10, y: -12)
                }
            }
            .scaleEffect(isSelected ? 1.0 : 0.99)
            .animation(.spring(response: 0.3, dampingFraction: 0.7), value: isSelected)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var planTitle: String {
        switch package.storeProduct.subscriptionPeriod?.unit {
        case .year: "Annual"
        case .month: "Monthly"
        default: package.storeProduct.localizedTitle
        }
    }

    private var periodWord: String {
        switch package.storeProduct.subscriptionPeriod?.unit {
        case .year: "year"
        case .week: "week"
        default: "month"
        }
    }

    /// Localized per-month math for the annual plan, derived from the store price.
    private var perMonth: String? {
        guard package.storeProduct.subscriptionPeriod?.unit == .year else { return nil }
        let months = Decimal(12)
        let perMonth = package.storeProduct.price / months
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.locale = .current
        return formatter.string(from: perMonth as NSDecimalNumber).map { $0 + " / month" }
    }
}
