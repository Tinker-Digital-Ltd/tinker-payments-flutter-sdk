import Flutter
import Foundation
import UIKit
import TinkerPayments

private struct BridgeError: Error {
    let message: String
}

private final class Once: @unchecked Sendable {
    private let lock = NSLock()
    private var done = false

    func claim() -> Bool { lock.withLock { defer { done = true }; return !done } }
}

private struct NoWindow: Error {}

private struct PackageNotFound: Error {
    let offering: String
    let identifier: String
}

public class TinkerPaymentsPlugin: NSObject, FlutterPlugin, FlutterStreamHandler {
    private let channel: FlutterMethodChannel
    private var updates: Task<Void, Never>?
    private let lock = NSLock()
    private var pendingTokens: [UUID: (Result<String, Error>) -> Void] = [:]

    init(channel: FlutterMethodChannel) {
        self.channel = channel
    }

    public static func register(with registrar: FlutterPluginRegistrar) {
        let channel = FlutterMethodChannel(name: "tinker_payments", binaryMessenger: registrar.messenger())
        let instance = TinkerPaymentsPlugin(channel: channel)
        registrar.addMethodCallDelegate(instance, channel: channel)
        FlutterEventChannel(name: "tinker_payments/customer_info", binaryMessenger: registrar.messenger())
            .setStreamHandler(instance)
    }

    public func detachFromEngine(for registrar: FlutterPluginRegistrar) {
        let pending = lock.withLock { () -> [(Result<String, Error>) -> Void] in
            defer { pendingTokens = [:] }
            return Array(pendingTokens.values)
        }
        pending.forEach { $0(.failure(BridgeError(message: "The Flutter engine was detached."))) }
    }

    public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        Task { @MainActor in
            do {
                result(try await dispatch(call))
            } catch {
                result(Self.flutterError(error))
            }
        }
    }

    deinit {
        updates?.cancel()
    }

    public func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
        updates = Task { @MainActor in
            for await info in Tinker.shared.customerInfoUpdates {
                if let map = try? plain(info) { events(map) }
            }
        }
        return nil
    }

    public func onCancel(withArguments arguments: Any?) -> FlutterError? {
        updates?.cancel()
        updates = nil
        return nil
    }

    @MainActor
    private func dispatch(_ call: FlutterMethodCall) async throws -> Any? {
        let args = call.arguments as? [String: Any] ?? [:]
        let tinker = Tinker.shared
        switch call.method {
        case "configure":
            Tinker.configure(
                publicKey: args["publicKey"] as? String ?? "",
                baseURL: (args["baseUrl"] as? String).flatMap(URL.init(string:)),
                logLevel: Self.logLevel(args["logLevel"] as? String),
                applePayMerchantID: args["applePayMerchantId"] as? String)
            return nil
        case "logIn":
            return try plain(await tinker.logIn(customerToken: args["customerToken"] as? String ?? ""))
        case "logInWithTokenProvider":
            return try plain(await tinker.logIn(tokenProvider: { [weak self] in
                guard let self else { throw BridgeError(message: "The Flutter engine was detached.") }
                return try await self.fetchToken()
            }))
        case "logOut":
            try await tinker.logOut()
            return nil
        case "customerInfo":
            return try plain(await tinker.customerInfo())
        case "entitlement":
            return try plain(await tinker.entitlement(args["id"] as? String ?? ""))
        case "isEntitled":
            return try await tinker.isEntitled(args["id"] as? String ?? "")
        case "offerings":
            return try plain(await tinker.offerings())
        case "setAttributes":
            let attributes = (args["attributes"] as? [String: Any] ?? [:]).mapValues { $0 as? String }
            return try plain(await tinker.setAttributes(attributes))
        case "purchase":
            return try purchaseResultMap(await tinker.purchase(await findPackage(args)))
        case "restorePurchases":
            return try plain(await tinker.restorePurchases())
        case "paymentMethods":
            return try await tinker.paymentMethods(currency: args["currency"] as? String, country: args["country"] as? String)
                .map(plain)
        case "pay":
            let method = try paymentMethodFrom(args["method"] as? [String: Any] ?? [:])
            let details = args["details"] as? [String: Any] ?? [:]
            let paymentDetails = PaymentDetails(
                phone: details["phone"] as? String, email: details["email"] as? String,
                name: details["name"] as? String, country: details["country"] as? String)
            if method.completes != "await_customer" { try requireWindow() }
            if let productId = args["productId"] as? String {
                return try paymentResultMap(await tinker.pay(productID: productId, method: method, details: paymentDetails))
            }
            return try paymentResultMap(await tinker.pay(await findPackage(args), method: method, details: paymentDetails))
        case "cancelSubscription":
            return try plain(await tinker.cancelSubscription(id: args["id"] as? String ?? ""))
        case "presentPaywall":
            try requireWindow()
            return try paywallResultMap(await tinker.presentPaywall(offering: args["offering"] as? String))
        case "showManageSubscriptions":
            try await tinker.showManageSubscriptions()
            return nil
        default:
            return FlutterMethodNotImplemented
        }
    }

    private func findPackage(_ args: [String: Any]) async throws -> Package {
        let offering = args["offering"] as? String ?? ""
        let identifier = args["package"] as? String ?? ""
        guard let package = try await Tinker.shared.package(offering: offering, identifier: identifier) else {
            throw PackageNotFound(offering: offering, identifier: identifier)
        }
        return package
    }

    private func requireWindow() throws {
        let hasKeyWindow = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows).contains { $0.isKeyWindow }
        if !hasKeyWindow { throw NoWindow() }
    }

    private func fetchToken() async throws -> String {
        let id = UUID()
        return try await withCheckedThrowingContinuation { continuation in
            let once = Once()
            let finish: @Sendable (Result<String, Error>) -> Void = { [weak self] result in
                self?.lock.withLock { _ = self?.pendingTokens.removeValue(forKey: id) }
                if once.claim() { continuation.resume(with: result) }
            }
            lock.withLock { pendingTokens[id] = finish }
            DispatchQueue.main.async { [channel] in
                channel.invokeMethod("tokenProvider", arguments: nil) { value in
                    if let token = value as? String {
                        finish(.success(token))
                    } else {
                        let reason = (value as? FlutterError)?.message ?? "The token provider did not return a token."
                        finish(.failure(BridgeError(message: reason)))
                    }
                }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 30) {
                finish(.failure(BridgeError(message: "The token provider did not answer in 30 seconds.")))
            }
        }
    }

    private static func logLevel(_ name: String?) -> LogLevel {
        switch name {
        case "off": return .off
        case "error": return .error
        case "debug": return .debug
        default: return .automatic
        }
    }

    private static func flutterError(_ error: Error) -> FlutterError {
        if error is NoWindow {
            return FlutterError(code: "NO_ACTIVITY", message: "There is no foreground window to show this on. Call this while the app is in the foreground.", details: nil)
        }
        if let missing = error as? PackageNotFound {
            return FlutterError(
                code: "PACKAGE_NOT_FOUND",
                message: "No package '\(missing.identifier)' in offering '\(missing.offering)'. Check the identifiers of the offering in the Tinker dashboard.",
                details: nil)
        }
        guard let error = error as? TinkerError else {
            let message = (error as? BridgeError)?.message ?? error.localizedDescription
            return FlutterError(code: error is BridgeError ? "TOKEN_PROVIDER_ERROR" : "TINKER_ERROR", message: message, details: nil)
        }
        let message = error.localizedDescription
        switch error {
        case .network: return FlutterError(code: "NETWORK_ERROR", message: message, details: nil)
        case .api("PRESENTATION_UNAVAILABLE", _, _, _, _):
            return FlutterError(code: "NO_ACTIVITY", message: message, details: nil)
        case .api("OFFERING_UNAVAILABLE", _, _, _, _):
            return FlutterError(code: "OFFERING_UNAVAILABLE", message: message, details: nil)
        case .api(let code, _, let status, let requestID, let retryAfter):
            let details: [String: Any] = ["status": status, "code": code, "request_id": requestID, "retry_after": retryAfter.map { Int($0.rounded(.up)) }]
                .compactMapValues { $0 }
            return FlutterError(code: "API_ERROR", message: message, details: details)
        case .notConfigured: return FlutterError(code: "NOT_CONFIGURED", message: message, details: nil)
        case .productUnavailable(let productID, _):
            return FlutterError(code: "PRODUCT_UNAVAILABLE", message: message, details: productID.map { ["product_id": $0] })
        case .loginRequired: return FlutterError(code: "LOGIN_REQUIRED", message: message, details: nil)
        case .useStoreBilling: return FlutterError(code: "USE_STORE_BILLING", message: message, details: nil)
        case .walletNotSupported: return FlutterError(code: "WALLET_NOT_SUPPORTED", message: message, details: nil)
        case .unverifiedTransaction: return FlutterError(code: "UNVERIFIED_TRANSACTION", message: message, details: nil)
        case .store: return FlutterError(code: "BILLING_UNAVAILABLE", message: message, details: nil)
        }
    }
}
