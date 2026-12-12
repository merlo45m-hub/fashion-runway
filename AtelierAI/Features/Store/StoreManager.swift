import Foundation
import StoreKit
import RevenueCat
import Combine
import SwiftUI
import os.log

enum ProductType: String {
    case autoRenewable = "autoRenewable"
    case nonConsumable = "nonConsumable"
    case free = "free"
}

// MARK: - Store Manager

@MainActor
final class StoreManager: ObservableObject {
    static let shared = StoreManager()

    @Published var availableProducts: [StoreProduct] = []
    @Published var purchasedProducts: Set<String> = []
    @Published var subscriptionStatus: SubscriptionStatus = .none
    @Published var creditBalance: Int = 0
    @Published var isLoading = false
    @Published var error: String?

    private let logger = Logger(subsystem: "com.atelierai", category: "StoreManager")
    private var transactionListener: Task<Void, Never>?
    private var updatesListener: Task<Void, Never>?

    // Product IDs
    private let subscriptionProducts = [
        "com.atelierai.subscription.monthly",
        "com.atelierai.subscription.yearly",
        "com.atelierai.subscription.pro_monthly",
        "com.atelierai.subscription.pro_yearly"
    ]

    private let creditProducts = [
        "com.atelierai.credits.100",
        "com.atelierai.credits.500",
        "com.atelierai.credits.1000",
        "com.atelierai.credits.5000"
    ]

    private init() {
        configureRevenueCat()
        startTransactionObservation()
    }

    // MARK: - Configuration

    private func configureRevenueCat() {
        // Configure RevenueCat with API key from environment
        #if DEBUG
        Purchases.logLevel = .debug
        #endif

        // API key should be set via environment variable or configuration
        if let apiKey = ProcessInfo.processInfo.environment["REVENUECAT_API_KEY"] {
            Purchases.configure(withAPIKey: apiKey)
        } else {
            logger.warning("RevenueCat API key not configured")
        }
    }

    // MARK: - Public API

    func loadProducts() async {
        isLoading = true
        defer { isLoading = false }

        do {
            let productIds = subscriptionProducts + creditProducts
            let products = try await Product.products(for: productIds)

            availableProducts = products.map { product in
                StoreProduct(
                    id: product.id,
                    displayName: product.displayName,
                    description: product.description,
                    price: product.displayPrice,
                    priceLocale: product.priceFormatStyle.locale,
                    type: product.type == Product.ProductType.subscription ? .autoRenewable : .nonConsumable,
                    subscriptionPeriod: product.subscription?.subscriptionPeriod,
                    introductoryOffer: product.subscription?.introductoryOffer
                )
            }

            logger.info("Loaded \(self.availableProducts.count) products")
        } catch {
            self.error = "Failed to load products: \(error.localizedDescription)"
            logger.error("Failed to load products: \(error)")
        }
    }

    func purchase(_ product: StoreProduct) async throws -> PurchaseResult {
        guard let skProduct = try await Product.products(for: [product.id]).first else {
            throw StoreError.productNotFound
        }

        let result = try await skProduct.purchase()

        switch result {
        case .success(let verification):
            let transaction = try checkVerified(verification)
            await handleSuccessfulPurchase(transaction)
            return .success(transaction)

        case .userCancelled:
            return .cancelled

        case .pending:
            return .pending

        @unknown default:
            throw StoreError.unknownPurchaseResult
        }
    }

    func restorePurchases() async {
        do {
            try await AppStore.sync()
            await refreshPurchasedProducts()
            logger.info("Purchases restored")
        } catch {
            self.error = "Failed to restore purchases: \(error.localizedDescription)"
            logger.error("Failed to restore purchases: \(error)")
        }
    }

    func refreshPurchasedProducts() async {
        var purchased: Set<String> = []
        var hasActiveSubscription = false
        var totalCredits = 0

        for await result in Transaction.currentEntitlements {
            do {
                let transaction = try checkVerified(result)
                purchased.insert(transaction.productID)

                if subscriptionProducts.contains(transaction.productID),
                   transaction.revocationDate == nil {
                    hasActiveSubscription = true
                }

                if creditProducts.contains(transaction.productID) {
                    totalCredits += creditsForProduct(transaction.productID)
                }

                await transaction.finish()
            } catch {
                logger.error("Failed to verify transaction: \(error)")
            }
        }

        purchasedProducts = purchased
        subscriptionStatus = hasActiveSubscription ? .active : .none
        creditBalance = totalCredits

        // Also check RevenueCat for subscription status
        await refreshRevenueCatStatus()
    }

    func consumeCredits(_ amount: Int) -> Bool {
        guard creditBalance >= amount else { return false }
        creditBalance -= amount
        saveCreditBalance()
        return true
    }

    func addCredits(_ amount: Int) {
        creditBalance += amount
        saveCreditBalance()
    }

    func canUseFeature(_ feature: PremiumFeature) -> Bool {
        switch feature {
        case .aiGeneration:
            return subscriptionStatus == .active || creditBalance > 0
        case .hdExport:
            return subscriptionStatus == .active
        case .advancedModels:
            return subscriptionStatus == .pro || subscriptionStatus == .active
        case .arTryOn:
            return subscriptionStatus == .active
        case .cloudSync:
            return subscriptionStatus == .pro
        case .teamCollaboration:
            return subscriptionStatus == .pro
        }
    }

    // MARK: - Private Methods

    private func startTransactionObservation() {
        transactionListener = Task.detached { [weak self] in
            for await result in Transaction.updates {
                await self?.handleTransactionUpdate(result)
            }
        }

        updatesListener = Task.detached { [weak self] in
            for await _ in Transaction.updates {
                await self?.refreshPurchasedProducts()
            }
        }
    }

    private func handleTransactionUpdate(_ result: StoreKit.VerificationResult<StoreKit.Transaction>) async {
        do {
            let transaction = try checkVerified(result)
            await handleSuccessfulPurchase(transaction)
            await transaction.finish()
        } catch {
            logger.error("Transaction update failed: \(error)")
        }
    }

    private func handleSuccessfulPurchase(_ transaction: StoreKit.Transaction) async {
        purchasedProducts.insert(transaction.productID)

        if subscriptionProducts.contains(transaction.productID) {
            subscriptionStatus = .active
        }

        if creditProducts.contains(transaction.productID) {
            creditBalance += creditsForProduct(transaction.productID)
            saveCreditBalance()
        }

        // Sync with RevenueCat
        await syncWithRevenueCat()
    }

    private func creditsForProduct(_ productId: String) -> Int {
        switch productId {
        case "com.atelierai.credits.100": return 100
        case "com.atelierai.credits.500": return 500
        case "com.atelierai.credits.1000": return 1000
        case "com.atelierai.credits.5000": return 5000
        default: return 0
        }
    }

    private func checkVerified<T>(_ result: StoreKit.VerificationResult<T>) throws -> T {
        switch result {
        case .unverified(_, let error):
            throw StoreError.verificationFailed(error)
        case .verified(let value):
            return value
        }
    }

    private func saveCreditBalance() {
        UserDefaults.standard.set(creditBalance, forKey: "creditBalance")
    }

    private func loadCreditBalance() {
        creditBalance = UserDefaults.standard.integer(forKey: "creditBalance")
    }

    private func refreshRevenueCatStatus() async {
        // Check subscription status via RevenueCat
        do {
            let customerInfo = try await Purchases.shared.customerInfo()
            let entitlements = customerInfo.entitlements

            if entitlements["pro"]?.isActive == true {
                subscriptionStatus = .pro
            } else if entitlements["premium"]?.isActive == true {
                subscriptionStatus = .active
            } else {
                subscriptionStatus = .none
            }
        } catch {
            logger.error("Failed to refresh RevenueCat status: \(error)")
        }
    }

    private func syncWithRevenueCat() async {
        do {
            _ = try await Purchases.shared.syncPurchases()
        } catch {
            logger.error("RevenueCat sync failed: \(error)")
        }
    }
}

// MARK: - Store Product

struct StoreProduct: Identifiable {
    let id: String
    let displayName: String
    let description: String
    let price: String
    let priceLocale: Locale
    let type: ProductType
    let subscriptionPeriod: Product.SubscriptionPeriod?
    let introductoryOffer: Product.SubscriptionOffer?
}

// MARK: - Subscription Status

enum SubscriptionStatus: Equatable {
    case none
    case active
    case pro
    case expired
    case gracePeriod
    case billingRetry

    var displayName: String {
        switch self {
        case .none: return "Free"
        case .active: return "Premium"
        case .pro: return "Pro"
        case .expired: return "Expired"
        case .gracePeriod: return "Grace Period"
        case .billingRetry: return "Billing Issue"
        }
    }

    var hasPremiumAccess: Bool {
        self == .active || self == .pro
    }
}

// MARK: - Premium Features

enum PremiumFeature: String, CaseIterable, Identifiable {
    var id: String { rawValue }
    case aiGeneration = "ai_generation"
    case hdExport = "hd_export"
    case advancedModels = "advanced_models"
    case arTryOn = "ar_try_on"
    case cloudSync = "cloud_sync"
    case teamCollaboration = "team_collaboration"

    var displayName: String {
        switch self {
        case .aiGeneration: return "AI Generation"
        case .hdExport: return "HD Export"
        case .advancedModels: return "Advanced Models"
        case .arTryOn: return "AR Try-On"
        case .cloudSync: return "Cloud Sync"
        case .teamCollaboration: return "Team Collaboration"
        }
    }

    var description: String {
        switch self {
        case .aiGeneration: return "Generate designs with AI"
        case .hdExport: return "Export high-resolution tech packs"
        case .advancedModels: return "Access premium AI models"
        case .arTryOn: return "Try designs in AR"
        case .cloudSync: return "Sync projects across devices"
        case .teamCollaboration: return "Collaborate with team members"
        }
    }
}

// MARK: - Purchase Result

enum PurchaseResult: Equatable {
    case success(StoreKit.Transaction)
    case cancelled
    case pending
    case failed(Error)

    static func == (lhs: PurchaseResult, rhs: PurchaseResult) -> Bool {
        switch (lhs, rhs) {
        case (.success, .success): return true
        case (.cancelled, .cancelled): return true
        case (.pending, .pending): return true
        case (.failed, .failed): return true
        default: return false
        }
    }
}

// MARK: - Store Errors

enum StoreError: LocalizedError {
    case productNotFound
    case verificationFailed(Error)
    case unknownPurchaseResult
    case purchaseFailed(Error)
    case receiptValidationFailed
    case revenueCatError(Error)

    var errorDescription: String? {
        switch self {
        case .productNotFound:
            return "Product not found"
        case .verificationFailed(let error):
            return "Purchase verification failed: \(error.localizedDescription)"
        case .unknownPurchaseResult:
            return "Unknown purchase result"
        case .purchaseFailed(let error):
            return "Purchase failed: \(error.localizedDescription)"
        case .receiptValidationFailed:
            return "Receipt validation failed"
        case .revenueCatError(let error):
            return "RevenueCat error: \(error.localizedDescription)"
        }
    }
}

// MARK: - Store View

struct StoreView: View {
    @StateObject private var store = StoreManager.shared
    @State private var showingSubscriptionDetail = false
    @State private var selectedProduct: StoreProduct?

    var body: some View {
        NavigationStack {
            List {
                Section("Subscription") {
                    SubscriptionStatusView()

                    ForEach(store.availableProducts.filter { $0.type == .autoRenewable }) { product in
                        SubscriptionProductRow(product: product) {
                            selectedProduct = product
                            showingSubscriptionDetail = true
                        }
                    }
                }

                Section("Credits") {
                    CreditBalanceView()

                    ForEach(store.availableProducts.filter { $0.type == .nonConsumable }) { product in
                        CreditProductRow(product: product) {
                            Task {
                                do {
                                    _ = try await store.purchase(product)
                                } catch {
                                    store.error = error.localizedDescription
                                }
                            }
                        }
                    }
                }

                Section("Features") {
                    ForEach(PremiumFeature.allCases, id: \.self) { feature in
                        StoreFeatureRow(
                            feature: feature,
                            isEnabled: store.canUseFeature(feature)
                        )
                    }
                }

                Section {
                    Button("Restore Purchases") {
                        Task { await store.restorePurchases() }
                    }
                    .disabled(store.isLoading)
                }
            }
            .navigationTitle("Store")
            .refreshable {
                await store.loadProducts()
            }
            .sheet(item: $selectedProduct) { product in
                SubscriptionDetailView(product: product)
            }
            .alert("Error", isPresented: .constant(store.error != nil)) {
                Button("OK") { store.error = nil }
            } message: {
                Text(store.error ?? "")
            }
        }
    }
}

struct SubscriptionStatusView: View {
    @StateObject private var store = StoreManager.shared

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text("Current Plan")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(store.subscriptionStatus.displayName)
                    .font(.headline)
                    .foregroundStyle(store.subscriptionStatus.hasPremiumAccess ? Color.accentColor : Color.primary)
            }

            Spacer()

            if store.subscriptionStatus.hasPremiumAccess {
                Image(systemName: "checkmark.seal.fill")
                    .font(.title2)
                    .foregroundStyle(.green)
            }
        }
        .padding(.vertical, 8)
    }
}

struct CreditBalanceView: View {
    @StateObject private var store = StoreManager.shared

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text("Credit Balance")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text("\(store.creditBalance) credits")
                    .font(.title2.bold())
            }

            Spacer()

            Image(systemName: "sparkles")
                .font(.title2)
                .foregroundStyle(.yellow)
        }
        .padding(.vertical, 8)
    }
}

struct SubscriptionProductRow: View {
    let product: StoreProduct
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(product.displayName)
                        .font(.headline)
                    Text(product.description)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 4) {
                    Text(product.price)
                        .font(.headline)
                    if let period = product.subscriptionPeriod {
                        Text("/ \(period.unit.localizedDescription)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .padding(.vertical, 4)
        }
        .buttonStyle(.plain)
    }
}

struct CreditProductRow: View {
    let product: StoreProduct
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(product.displayName)
                        .font(.headline)
                    Text(product.description)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer()

                Text(product.price)
                    .font(.headline)
            }
            .padding(.vertical, 4)
        }
        .buttonStyle(.plain)
    }
}

struct StoreFeatureRow: View {
    let feature: PremiumFeature
    let isEnabled: Bool

    var body: some View {
        HStack {
            Image(systemName: isEnabled ? "checkmark.circle.fill" : "lock.circle")
                .font(.title2)
                .foregroundStyle(isEnabled ? .green : .secondary)

            VStack(alignment: .leading, spacing: 2) {
                Text(feature.displayName)
                    .font(.subheadline)
                Text(feature.description)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()
        }
        .padding(.vertical, 4)
    }
}

struct SubscriptionDetailView: View {
    let product: StoreProduct
    @StateObject private var store = StoreManager.shared
    @Environment(\.dismiss) var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    VStack(spacing: 16) {
                        Text(product.displayName)
                            .font(.largeTitle.bold())

                        Text(product.price)
                            .font(.title)
                            .foregroundStyle(Color.accentColor)

                        if let period = product.subscriptionPeriod {
                            Text("Billed \(period.unit.localizedDescription.lowercased())")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.top, 40)

                    Text(product.description)
                        .font(.body)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)

                    Divider()

                    VStack(alignment: .leading, spacing: 16) {
                        Text("Includes")
                            .font(.headline)

                        ForEach(PremiumFeature.allCases.filter { store.canUseFeature($0) }) { feature in
                            HStack {
                                Image(systemName: "checkmark")
                                    .foregroundStyle(.green)
                                Text(feature.displayName)
                                Spacer()
                            }
                        }
                    }
                    .padding(.horizontal)

                    Spacer()

                    Button(action: {
                        Task {
                            do {
                                _ = try await store.purchase(product)
                                dismiss()
                            } catch {
                                store.error = error.localizedDescription
                            }
                        }
                    }) {
                        Text(store.isLoading ? "Processing..." : "Subscribe")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .disabled(store.isLoading)
                    .padding(.horizontal)
                    .padding(.bottom, 40)
                }
            }
            .navigationTitle("Subscription")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
        }
    }
}