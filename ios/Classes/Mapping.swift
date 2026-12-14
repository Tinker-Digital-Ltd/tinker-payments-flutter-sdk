import Foundation
import TinkerPayments

func plain<T: Encodable>(_ value: T) throws -> Any {
    try JSONSerialization.jsonObject(with: TinkerJSON.encoder.encode(value), options: [.fragmentsAllowed])
}

func paymentMethodFrom(_ map: [String: Any]) throws -> PaymentMethod {
    try TinkerJSON.decoder.decode(PaymentMethod.self, from: JSONSerialization.data(withJSONObject: map))
}

func purchaseResultMap(_ result: PurchaseResult) throws -> [String: Any] {
    switch result {
    case .success(let info): return ["type": "success", "customer_info": try plain(info)]
    case .userCancelled: return ["type": "cancelled"]
    case .pending: return ["type": "pending"]
    }
}

func paymentResultMap(_ result: PaymentResult) throws -> [String: Any] {
    switch result {
    case .success(let info): return ["type": "success", "customer_info": try plain(info)]
    case .pending(let paymentID): return ["type": "pending", "payment_id": paymentID]
    case .cancelled: return ["type": "cancelled"]
    case .failed(let status): return ["type": "failed", "status": status]
    }
}

func paywallResultMap(_ result: PaywallResult) throws -> [String: Any] {
    switch result {
    case .purchased(let info): return ["type": "purchased", "customer_info": try plain(info)]
    case .restored(let info): return ["type": "restored", "customer_info": try plain(info)]
    case .dismissed: return ["type": "dismissed"]
    }
}
