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
        store = _string(json['store']);

  final String id;
  final String productIdentifier;
  final DateTime? purchaseDate;
  final String? store;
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
        attributes = _map(json['attributes']);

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
        isActive = json['is_active'] == true,
        createdAt = _date(json['created_at']);

  final String id;
  final String type;
  final String name;
  final num price;
  final String currency;
  final String? accessPeriod;
  final bool isActive;
  final DateTime? createdAt;
}

class OfferingPackage {
  OfferingPackage.fromJson(JsonMap json)
      : identifier = _string(json['identifier']) ?? '',
        billingPeriod = _string(json['billing_period']),
        product = Product.fromJson(_map(json['product']));

  final String identifier;
  final String? billingPeriod;
  final Product product;
}

class Offering {
  Offering.fromJson(JsonMap json)
      : identifier = _string(json['identifier']) ?? '',
        displayName = _string(json['display_name']) ?? '',
        metadata =
            json['metadata'] is JsonMap ? json['metadata'] as JsonMap : null,
        packages =
            _maps(json['packages']).map(OfferingPackage.fromJson).toList();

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
