import Flutter
import Foundation
import TinkerPayments

private struct BridgeError: Error {
    let message: String
}

public class TinkerPaymentsPlugin: NSObject, FlutterPlugin, FlutterStreamHandler {
    private let channel: FlutterMethodChannel
    private var packages: [String: Package] = [:]
    private var updates: Task<Void, Never>?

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

    public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        Task { @MainActor in
            do {
                result(try await dispatch(call))
            } catch {
                result(Self.flutterError(error))
            }
        }
    }

    public func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
        updates = Task { @MainActor in
            for await info in Tinker.shared.customerInfoUpdates {
                if let map = try? customerInfoMap(info) { events(map) }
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
                logLevel: Self.logLevel(args["logLevel"] as? String))
            return nil
        case "logIn":
            return try customerInfoMap(await tinker.logIn(customerToken: args["customerToken"] as? String ?? ""))
        case "logInWithTokenProvider":
            return try customerInfoMap(await tinker.logIn(tokenProvider: { [channel] in try await Self.fetchToken(channel) }))
        case "logOut":
            await tinker.logOut()
            return nil
        case "customerInfo":
            return try customerInfoMap(await tinker.customerInfo())
        case "entitlement":
            return try plain(await tinker.entitlement(args["id"] as? String ?? ""))
        case "isEntitled":
            return try await tinker.isEntitled(args["id"] as? String ?? "")
        case "offerings":
            let offerings = try await tinker.offerings()
            cache(offerings)
            return try offeringsMap(offerings)
        case "setAttributes":
            let attributes = (args["attributes"] as? [String: Any] ?? [:]).mapValues { $0 as? String }
            return try customerInfoMap(await tinker.setAttributes(attributes))
        case "purchase":
            return try purchaseResultMap(await tinker.purchase(await findPackage(args)))
        case "restorePurchases":
            return try customerInfoMap(await tinker.restorePurchases())
        case "paymentMethods":
            return try await tinker.paymentMethods(currency: args["currency"] as? String, country: args["country"] as? String)
                .map(paymentMethodMap)
        case "pay":
            let method = try paymentMethodFrom(args["method"] as? [String: Any] ?? [:])
            let details = args["details"] as? [String: Any] ?? [:]
            let paymentDetails = PaymentDetails(
                phone: details["phone"] as? String, email: details["email"] as? String,
                name: details["name"] as? String, country: details["country"] as? String)
            if let productId = args["productId"] as? String {
                return try paymentResultMap(await tinker.pay(productID: productId, method: method, details: paymentDetails))
            }
            return try paymentResultMap(await tinker.pay(await findPackage(args), method: method, details: paymentDetails))
        case "cancelSubscription":
            return try customerInfoMap(await tinker.cancelSubscription(id: args["id"] as? String ?? ""))
        case "showManageSubscriptions":
            try await tinker.showManageSubscriptions()
            return nil
        default:
            return FlutterMethodNotImplemented
        }
    }

    private func cache(_ offerings: CustomerOfferings) {
        packages = [:]
        for offering in offerings.offerings {
            for package in offering.packages { packages["\(offering.identifier)/\(package.identifier)"] = package }
        }
    }

    private func findPackage(_ args: [String: Any]) async throws -> Package {
        let key = "\(args["offering"] as? String ?? "")/\(args["package"] as? String ?? "")"
        if let package = packages[key] { return package }
        cache(try await Tinker.shared.offerings())
        guard let package = packages[key] else {
            throw BridgeError(message: "Package \(key) is not in the current offerings.")
        }
        return package
    }

    private static func fetchToken(_ channel: FlutterMethodChannel) async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.main.async {
                channel.invokeMethod("tokenProvider", arguments: nil) { value in
                    if let token = value as? String {
                        continuation.resume(returning: token)
                    } else {
                        let reason = (value as? FlutterError)?.message ?? "The token provider did not return a token."
                        continuation.resume(throwing: BridgeError(message: reason))
                    }
                }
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
        guard let error = error as? TinkerError else {
            let message = (error as? BridgeError)?.message ?? error.localizedDescription
            return FlutterError(code: "TINKER_ERROR", message: message, details: nil)
        }
        let message = error.localizedDescription
        switch error {
        case .network: return FlutterError(code: "NETWORK_ERROR", message: message, details: nil)
        case .api(let code, _, let status, let requestID, let retryAfter):
            let details: [String: Any] = ["status": status, "code": code, "request_id": requestID, "retry_after": retryAfter]
                .compactMapValues { $0 }
            return FlutterError(code: "API_ERROR", message: message, details: details)
        case .notConfigured: return FlutterError(code: "NOT_CONFIGURED", message: message, details: nil)
        case .productUnavailable: return FlutterError(code: "PRODUCT_UNAVAILABLE", message: message, details: nil)
        case .loginRequired: return FlutterError(code: "LOGIN_REQUIRED", message: message, details: nil)
        case .useStoreBilling: return FlutterError(code: "USE_STORE_BILLING", message: message, details: nil)
        case .walletNotSupported: return FlutterError(code: "WALLET_NOT_SUPPORTED", message: message, details: nil)
        case .unverifiedTransaction, .store: return FlutterError(code: "BILLING_UNAVAILABLE", message: message, details: nil)
        }
    }
}
