typedef JsonMap = Map<String, dynamic>;

DateTime? _date(Object? value) =>
    value is String ? DateTime.tryParse(value) : null;

String? _string(Object? value) => value is String ? value : null;

List<String> _strings(Object? value) =>
    value is List ? value.whereType<String>().toList() : [];

List<JsonMap> _maps(Object? value) =>
    value is List ? value.whereType<JsonMap>().toList() : [];

JsonMap _map(Object? value) => value is JsonMap ? value : {};

class EntitlementStatus {
  EntitlementStatus.fromJson(JsonMap json)
      : identifier = _string(json['identifier']) ?? '',
        isActive = json['is_active'] == true,
        willRenew = json['will_renew'] == true,
        periodType = _string(json['period_type']) ?? 'NORMAL',
        store = _string(json['store']),
        productIdentifier = _string(json['product_identifier']),
        latestPurchaseDate = _date(json['latest_purchase_date']),
        originalPurchaseDate = _date(json['original_purchase_date']),
        expirationDate = _date(json['expiration_date']),
        gracePeriodExpirationDate = _date(json['grace_period_expiration_date']),
        unsubscribeDetectedAt = _date(json['unsubscribe_detected_at']),
        billingIssueDetectedAt = _date(json['billing_issue_detected_at']),
        isSandbox = json['is_sandbox'] == true;

  final String identifier;
  final bool isActive;
  final bool willRenew;
  final String periodType;
  final String? store;
  final String? productIdentifier;
  final DateTime? latestPurchaseDate;
  final DateTime? originalPurchaseDate;
  final DateTime? expirationDate;
  final DateTime? gracePeriodExpirationDate;
  final DateTime? unsubscribeDetectedAt;
  final DateTime? billingIssueDetectedAt;
  final bool isSandbox;
}

class NonSubscriptionTransaction {
  NonSubscriptionTransaction.fromJson(JsonMap json)
      : id = _string(json['id']) ?? '',
        productIdentifier = _string(json['product_identifier']) ?? '',
        purchaseDate = _date(json['purchase_date']),
        store = _string(json['store']),
        isSandbox = json['is_sandbox'] == true;

  final String id;
  final String productIdentifier;
  final DateTime? purchaseDate;
  final String? store;
  final bool isSandbox;
}

class CustomerInfo {
  CustomerInfo.fromJson(JsonMap json)
      : externalCustomerId = _string(json['external_customer_id']) ?? '',
        aliases = _strings(json['aliases']),
        firstSeen = _date(json['first_seen']),
        managementUrl = _string(json['management_url']),
        activeEntitlements =
            _entitlements(_map(json['entitlements'])['active']),
        allEntitlements = _entitlements(_map(json['entitlements'])['all']),
        activeSubscriptions = _strings(json['active_subscriptions']),
        allPurchasedProductIdentifiers =
            _strings(json['all_purchased_product_identifiers']),
        latestExpirationDate = _date(json['latest_expiration_date']),
        nonSubscriptionTransactions =
            _maps(json['non_subscription_transactions'])
                .map(NonSubscriptionTransaction.fromJson)
                .toList(),
        attributes = _map(json['attributes']),
        appAccountToken = _string(json['app_account_token']);

  final String externalCustomerId;
  final List<String> aliases;
  final DateTime? firstSeen;
  final String? managementUrl;
  final Map<String, EntitlementStatus> activeEntitlements;
  final Map<String, EntitlementStatus> allEntitlements;
  final List<String> activeSubscriptions;
  final List<String> allPurchasedProductIdentifiers;
  final DateTime? latestExpirationDate;
  final List<NonSubscriptionTransaction> nonSubscriptionTransactions;
  final JsonMap attributes;
  final String? appAccountToken;

  static Map<String, EntitlementStatus> _entitlements(Object? value) => {
        for (final entry in _map(value).entries)
          if (entry.value is JsonMap)
            entry.key: EntitlementStatus.fromJson(entry.value as JsonMap),
      };
}

class Product {
  Product.fromJson(JsonMap json)
      : id = _string(json['id']) ?? '',
        type = _string(json['type']) ?? '',
        name = _string(json['name']) ?? '',
        price = json['price'] is num ? json['price'] as num : 0,
        currency = _string(json['currency']) ?? '',
        accessPeriod = _string(json['access_period']),
        productType = _string(json['product_type']),
        storeProductIds = {
          for (final entry in _map(json['store_product_ids']).entries)
            if (entry.value is String) entry.key: entry.value as String,
        },
        digital = json['digital'] != false,
        isActive = json['is_active'] == true,
        createdAt = _date(json['created_at']);

  final String id;
  final String type;
  final String name;
  final num price;
  final String currency;
  final String? accessPeriod;
  final String? productType;
  final Map<String, String> storeProductIds;

  /// Digital goods are bought with store billing in the app unless the merchant allows Tinker Pay for them.
  final bool digital;
  final bool isActive;
  final DateTime? createdAt;
}

class OfferingPackage {
  OfferingPackage.fromJson(JsonMap json)
      : identifier = _string(json['identifier']) ?? '',
        billingPeriod = _string(json['billing_period']),
        product = Product.fromJson(_map(json['product'])),
        offeringIdentifier = _string(json['offering_identifier']),
        storePrice = _string(json['store_price']),
        isAvailable = json['is_available'] != false;

  final String identifier;
  final String? billingPeriod;
  final Product product;
  final String? offeringIdentifier;

  /// The store's localised price, such as `$4.99`. Null without a native store or when the store has no product.
  final String? storePrice;

  /// False when the store did not return the product; the package cannot be bought.
  final bool isAvailable;
}

class Offering {
  Offering.fromJson(JsonMap json)
      : identifier = _string(json['identifier']) ?? '',
        displayName = _string(json['display_name']) ?? '',
        metadata =
            json['metadata'] is JsonMap ? json['metadata'] as JsonMap : null,
        packages = _maps(json['packages'])
            .map((package) => OfferingPackage.fromJson({
                  'offering_identifier': json['identifier'],
                  ...package,
                }))
            .toList();

  final String identifier;
  final String displayName;
  final JsonMap? metadata;
  final List<OfferingPackage> packages;
}

class OfferingExperiment {
  OfferingExperiment.fromJson(JsonMap json)
      : id = _string(json['id']) ?? '',
        variant = _string(json['variant']) ?? '';

  final String id;
  final String variant;
}

class CustomerOfferings {
  CustomerOfferings.fromJson(JsonMap json)
      : currentOfferingIdentifier =
            _string(json['current_offering_identifier']),
        offerings = _maps(json['offerings']).map(Offering.fromJson).toList(),
        experiment = json['experiment'] is JsonMap
            ? OfferingExperiment.fromJson(json['experiment'] as JsonMap)
            : null;

  final String? currentOfferingIdentifier;
  final List<Offering> offerings;
  final OfferingExperiment? experiment;
}

class PaymentField {
  PaymentField.fromJson(JsonMap json)
      : name = _string(json['name']) ?? '',
        required = json['required'] == true;

  /// `email`, `phone`, `name` or `country`: collect it and pass it in [PaymentDetails].
  final String name;
  final bool required;

  JsonMap toJson() => {'name': name, 'required': required};
}

class PaymentMethod {
  PaymentMethod.fromJson(JsonMap json)
      : method = _string(json['method']) ?? '',
        name = _string(json['name']) ?? '',
        fields = _maps(json['fields']).map(PaymentField.fromJson).toList(),
        completes = _string(json['completes']) ?? '';

  /// The code sent to Tinker, such as `checkout`, `card`, `mobile_money` or `bank`.
  final String method;
  final String name;
  final List<PaymentField> fields;

  /// `redirect`, `await_customer` or `wallet`.
  final String completes;

  JsonMap toJson() => {
        'method': method,
        'name': name,
        'fields': [for (final field in fields) field.toJson()],
        'completes': completes,
      };
}

/// What the customer enters for a method's fields. Missing values fall back to the customer's saved email and phone.
class PaymentDetails {
  const PaymentDetails({this.phone, this.email, this.name, this.country});

  final String? phone;
  final String? email;
  final String? name;
  final String? country;

  JsonMap toJson() => {
        'phone': phone,
        'email': email,
        'name': name,
        'country': country,
      };
}

/// How Google Play charges and times a switch between plans. Android only.
enum ReplacementMode {
  withTimeProration('WITH_TIME_PRORATION'),
  chargeProratedPrice('CHARGE_PRORATED_PRICE'),
  withoutProration('WITHOUT_PRORATION'),
  chargeFullPrice('CHARGE_FULL_PRICE'),
  deferred('DEFERRED');

  const ReplacementMode(this.wire);

  final String wire;
}

enum LogLevel { off, error, debug }
