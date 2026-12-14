package co.ke.tinker.payments.flutter

import co.ke.tinker.payments.android.PaymentField
import co.ke.tinker.payments.android.PaymentMethod
import co.ke.tinker.payments.android.PaymentResult
import co.ke.tinker.payments.android.PaywallResult
import co.ke.tinker.payments.android.PurchaseResult

internal fun paymentMethodFrom(map: Map<*, *>) = PaymentMethod(
    map["method"] as String,
    map["name"] as String,
    (map["fields"] as List<*>).map { PaymentField((it as Map<*, *>)["name"] as String, it["required"] as Boolean) },
    map["completes"] as String,
)

internal fun purchaseResultMap(r: PurchaseResult) = when (r) {
    is PurchaseResult.Success -> mapOf("type" to "success", "customer_info" to r.customerInfo.toJson())
    PurchaseResult.UserCancelled -> mapOf("type" to "cancelled")
    PurchaseResult.Pending -> mapOf("type" to "pending")
}

internal fun paymentResultMap(r: PaymentResult) = when (r) {
    is PaymentResult.Success -> mapOf("type" to "success", "customer_info" to r.customerInfo.toJson())
    is PaymentResult.Pending -> mapOf("type" to "pending", "payment_id" to r.paymentId)
    PaymentResult.Cancelled -> mapOf("type" to "cancelled")
    is PaymentResult.Failed -> mapOf("type" to "failed", "status" to r.status)
}

internal fun paywallResultMap(r: PaywallResult) = when (r) {
    is PaywallResult.Purchased -> mapOf("type" to "purchased", "customer_info" to r.customerInfo.toJson())
    is PaywallResult.Restored -> mapOf("type" to "restored", "customer_info" to r.customerInfo.toJson())
    PaywallResult.Dismissed -> mapOf("type" to "dismissed")
}
