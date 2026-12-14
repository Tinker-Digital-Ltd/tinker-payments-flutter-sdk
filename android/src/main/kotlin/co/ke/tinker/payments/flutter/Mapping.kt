package co.ke.tinker.payments.flutter

import co.ke.tinker.payments.android.CustomerInfo
import co.ke.tinker.payments.android.CustomerOfferings
import co.ke.tinker.payments.android.EntitlementStatus
import co.ke.tinker.payments.android.Package
import co.ke.tinker.payments.android.PaymentField
import co.ke.tinker.payments.android.PaymentMethod
import co.ke.tinker.payments.android.PaymentResult
import co.ke.tinker.payments.android.Product
import co.ke.tinker.payments.android.PurchaseResult
import org.json.JSONArray
import org.json.JSONObject

internal fun plain(value: Any?): Any? = when (value) {
    null, JSONObject.NULL -> null
    is JSONObject -> value.keys().asSequence().associateWith { plain(value.get(it)) }
    is JSONArray -> List(value.length()) { plain(value.get(it)) }
    is Map<*, *> -> value.entries.associate { it.key.toString() to plain(it.value) }
    is List<*> -> value.map(::plain)
    else -> value
}

internal fun entitlementMap(e: EntitlementStatus) = mapOf(
    "identifier" to e.identifier,
    "is_active" to e.isActive,
    "will_renew" to e.willRenew,
    "period_type" to e.periodType,
    "store" to e.store,
    "product_identifier" to e.productIdentifier,
    "latest_purchase_date" to e.latestPurchaseDate,
    "original_purchase_date" to e.originalPurchaseDate,
    "expiration_date" to e.expirationDate,
    "grace_period_expiration_date" to e.gracePeriodExpirationDate,
    "unsubscribe_detected_at" to e.unsubscribeDetectedAt,
    "billing_issue_detected_at" to e.billingIssueDetectedAt,
    "is_sandbox" to e.isSandbox,
)

internal fun customerInfoMap(c: CustomerInfo) = mapOf(
    "external_customer_id" to c.externalCustomerId,
    "aliases" to c.aliases,
    "first_seen" to c.firstSeen,
    "management_url" to c.managementUrl,
    "entitlements" to mapOf(
        "active" to c.entitlements.active.mapValues { entitlementMap(it.value) },
        "all" to c.entitlements.all.mapValues { entitlementMap(it.value) },
    ),
    "active_subscriptions" to c.activeSubscriptions,
    "all_purchased_product_identifiers" to c.allPurchasedProductIdentifiers,
    "latest_expiration_date" to c.latestExpirationDate,
    "non_subscription_transactions" to c.nonSubscriptionTransactions.map {
        mapOf(
            "id" to it.id,
            "product_identifier" to it.productIdentifier,
            "purchase_date" to it.purchaseDate,
            "store" to it.store,
            "is_sandbox" to it.isSandbox,
        )
    },
    "attributes" to plain(c.attributes),
    "app_account_token" to c.appAccountToken,
)

private fun productMap(p: Product) = mapOf(
    "id" to p.id,
    "type" to p.type,
    "name" to p.name,
    "price" to p.price,
    "currency" to p.currency,
    "access_period" to p.accessPeriod,
    "store_product_ids" to p.storeProductIds,
    "is_active" to p.isActive,
    "created_at" to p.createdAt,
)

private fun packageMap(p: Package) = mapOf(
    "identifier" to p.identifier,
    "billing_period" to p.billingPeriod,
    "product" to productMap(p.product),
    "offering_identifier" to p.offeringIdentifier,
    "store_price" to p.formattedPrice,
    "is_available" to p.isAvailable,
)

internal fun offeringsMap(o: CustomerOfferings) = mapOf(
    "current_offering_identifier" to o.currentOfferingIdentifier,
    "offerings" to o.offerings.map { offering ->
        mapOf(
            "identifier" to offering.identifier,
            "display_name" to offering.displayName,
            "metadata" to plain(offering.metadata),
            "packages" to offering.packages.map(::packageMap),
        )
    },
    "experiment" to o.experiment?.let { mapOf("id" to it.id, "variant" to it.variant) },
)

internal fun paymentMethodMap(m: PaymentMethod) = mapOf(
    "method" to m.method,
    "name" to m.name,
    "fields" to m.fields.map { mapOf("name" to it.name, "required" to it.required) },
    "completes" to m.completes,
)

internal fun paymentMethodFrom(map: Map<*, *>) = PaymentMethod(
    map["method"] as String,
    map["name"] as String,
    (map["fields"] as List<*>).map { PaymentField((it as Map<*, *>)["name"] as String, it["required"] as Boolean) },
    map["completes"] as String,
)

internal fun purchaseResultMap(r: PurchaseResult) = when (r) {
    is PurchaseResult.Success -> mapOf("type" to "success", "customer_info" to customerInfoMap(r.customerInfo))
    PurchaseResult.UserCancelled -> mapOf("type" to "cancelled")
    PurchaseResult.Pending -> mapOf("type" to "pending")
}

internal fun paymentResultMap(r: PaymentResult) = when (r) {
    is PaymentResult.Success -> mapOf("type" to "success", "customer_info" to customerInfoMap(r.customerInfo))
    is PaymentResult.Pending -> mapOf("type" to "pending", "payment_id" to r.paymentId)
    PaymentResult.Cancelled -> mapOf("type" to "cancelled")
    is PaymentResult.Failed -> mapOf("type" to "failed", "status" to r.status)
}
