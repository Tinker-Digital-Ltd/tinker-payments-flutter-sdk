import Foundation
import TinkerPayments

func plain<T: Encodable>(_ value: T) throws -> Any {
    let encoder = JSONEncoder()
    encoder.dateEncodingStrategy = .iso8601
    return try JSONSerialization.jsonObject(with: encoder.encode(value), options: [.fragmentsAllowed])
}

func customerInfoMap(_ info: CustomerInfo) throws -> Any { try plain(info) }

func offeringsMap(_ offerings: CustomerOfferings) throws -> [String: Any] {
    let list: [[String: Any]] = try offerings.offerings.map { offering in
        let packages: [[String: Any]] = try offering.packages.map { package in
            let fields: [String: Any?] = [
                "identifier": package.identifier,
                "billing_period": package.billingPeriod,
                "product": try plain(package.product),
                "offering_identifier": package.offeringIdentifier,
                "store_price": package.storeProduct?.displayPrice,
                "is_available": package.isAvailable,
            ]
            return fields.compactMapValues { $0 }
        }
        let fields: [String: Any?] = [
            "identifier": offering.identifier,
            "display_name": offering.displayName,
            "metadata": try offering.metadata.map(plain),
            "packages": packages,
        ]
        return fields.compactMapValues { $0 }
    }
    let fields: [String: Any?] = [
        "current_offering_identifier": offerings.currentOfferingIdentifier,
        "offerings": list,
        "experiment": offerings.experiment.map { ["id": $0.id, "variant": $0.variant] },
    ]
    return fields.compactMapValues { $0 }
}

func paymentMethodMap(_ method: PaymentMethod) -> [String: Any] {
    [
        "method": method.method,
        "name": method.name,
        "fields": method.fields.map { ["name": $0.name, "required": $0.required] },
        "completes": method.completes,
    ]
}

func paymentMethodFrom(_ map: [String: Any]) throws -> PaymentMethod {
    try JSONDecoder().decode(PaymentMethod.self, from: JSONSerialization.data(withJSONObject: map))
}

func purchaseResultMap(_ result: PurchaseResult) throws -> [String: Any] {
    switch result {
    case .success(let info): return ["type": "success", "customer_info": try customerInfoMap(info)]
    case .userCancelled: return ["type": "cancelled"]
    case .pending: return ["type": "pending"]
    }
}

func paymentResultMap(_ result: PaymentResult) throws -> [String: Any] {
    switch result {
    case .success(let info): return ["type": "success", "customer_info": try customerInfoMap(info)]
    case .pending(let paymentID): return ["type": "pending", "payment_id": paymentID]
    case .cancelled: return ["type": "cancelled"]
    case .failed(let status): return ["type": "failed", "status": status]
    }
}
