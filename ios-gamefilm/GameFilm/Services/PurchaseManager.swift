import Foundation
import Observation
import RevenueCat

/// Single surface for everything monetization: offerings, entitlement checks, purchases.
/// The paywall reads only from here, so providers (RevenueCat offerings / paywalls) can be
/// swapped later without touching UI.
@Observable
final class PurchaseManager {
    /// Existing entitlement from the published app — do not change.
    static let entitlementID = "GameFilm Pro"
    static let shared = PurchaseManager()

    var packages: [Package] = []
    var isPro = false
    var isLoadingOffering = false
    var errorMessage: String?

    /// True when a package carries a configured free trial; the paywall shows trial UI only then.
    static func hasFreeTrial(_ package: Package) -> Bool {
        package.storeProduct.introductoryDiscount?.paymentMode == .freeTrial
    }

    /// Configured once at launch from `GameFilmApp.init`.
    nonisolated static func configure() {
        Purchases.logLevel = .warn
        Purchases.configure(withAPIKey: Config.RORK_PUBLIC_REVENUECAT_IOS_API_KEY)
    }

    func loadOffering() async {
        isLoadingOffering = true
        defer { isLoadingOffering = false }
        do {
            let offerings = try await Purchases.shared.offerings()
            if let current = offerings.current {
                packages = current.availablePackages
                    .sorted { $0.storeProduct.price > $1.storeProduct.price }
            }
            await refreshEntitlement()
        } catch {
            errorMessage = "Couldn't load plans. Check your connection and try again."
        }
    }

    func refreshEntitlement() async {
        do {
            let info = try await Purchases.shared.customerInfo()
            isPro = info.entitlements[Self.entitlementID]?.isActive == true
        } catch {
            isPro = false
        }
    }

    @discardableResult
    func purchase(_ package: Package) async -> Bool {
        errorMessage = nil
        do {
            let result = try await Purchases.shared.purchase(package: package)
            isPro = result.customerInfo.entitlements[Self.entitlementID]?.isActive == true
            if result.userCancelled { return false }
            return isPro
        } catch let error as ErrorCode where error == .purchaseCancelledError {
            return false
        } catch {
            errorMessage = (error as? LocalizedError)?.errorDescription ?? "Purchase failed. Please try again."
            return false
        }
    }

    @discardableResult
    func restore() async -> Bool {
        do {
            let info = try await Purchases.shared.restorePurchases()
            isPro = info.entitlements[Self.entitlementID]?.isActive == true
            return isPro
        } catch {
            errorMessage = "Restore failed. Please try again."
            return false
        }
    }

    /// Ties the store customer to the signed-in account so purchases follow the user.
    func handleSignIn(userID: String) async {
        do {
            _ = try await Purchases.shared.logIn(userID)
            await refreshEntitlement()
        } catch {
            // RevenueCat falls back to the anonymous id when logIn fails; keep going.
            await refreshEntitlement()
        }
    }

    func handleSignOut() async {
        try? await Purchases.shared.logOut()
        isPro = false
        await refreshEntitlement()
    }

    // MARK: Package lookup helpers

    func package(named identifier: String) -> Package? {
        packages.first { $0.identifier == identifier }
    }

    var monthlyPackage: Package? { package(named: "$rc_monthly") }
    var annualPackage: Package? { package(named: "$rc_annual") }
}
