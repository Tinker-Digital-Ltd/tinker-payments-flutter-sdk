import 'dart:async';

import 'package:flutter/services.dart';

import 'errors.dart';
import 'models.dart';

sealed class PurchaseResult {
  const PurchaseResult();
}

final class PurchaseSuccess extends PurchaseResult {
  const PurchaseSuccess(this.customerInfo);

  final CustomerInfo customerInfo;
}

final class PurchaseCancelled extends PurchaseResult {
  const PurchaseCancelled();
}

/// Waiting for approval (Ask to Buy, slow payment). Approved purchases arrive through [Tinker.customerInfoUpdates].
final class PurchasePending extends PurchaseResult {
  const PurchasePending();
}

sealed class PaywallResult {
  const PaywallResult();
}

final class PaywallPurchased extends PaywallResult {
  const PaywallPurchased(this.customerInfo);

  final CustomerInfo customerInfo;
}

/// A restore found access that the offering grants.
final class PaywallRestored extends PaywallResult {
  const PaywallRestored(this.customerInfo);

  final CustomerInfo customerInfo;
}

final class PaywallDismissed extends PaywallResult {
  const PaywallDismissed();
}

sealed class PaymentResult {
  const PaymentResult();
}

final class PaymentSuccess extends PaymentResult {
  const PaymentSuccess(this.customerInfo);

  final CustomerInfo customerInfo;
}

/// Still waiting when the SDK stopped watching. Check [Tinker.customerInfo] later.
final class PaymentPending extends PaymentResult {
  const PaymentPending(this.paymentId);

  final String paymentId;
}

final class PaymentCancelled extends PaymentResult {
  const PaymentCancelled();
}

/// The payment ended unpaid; [status] is for example `failed` or `expired`.
final class PaymentFailed extends PaymentResult {
  const PaymentFailed(this.status);

  final String status;
}

/// Bridge to the native Tinker Payments SDKs (StoreKit 2 on iOS, Play Billing on Android).
/// Call [configure] once at app start.
class Tinker {
  Tinker._();

  static const _channel = MethodChannel('tinker_payments');
  static const _updates = EventChannel('tinker_payments/customer_info');

  static Future<String> Function()? _tokenProvider;
  static List<String?>? _options;
  static int _listeners = 0;
  static CustomerInfo? _latest;

  static final Stream<CustomerInfo> _events = _updates
      .receiveBroadcastStream()
      .map((event) => CustomerInfo.fromJson(_plain(event)))
      .transform(
        StreamTransformer.fromHandlers(
          handleError: (error, stackTrace, sink) => sink.addError(
            error is PlatformException ? _exceptionFor(error) : error,
            stackTrace,
          ),
        ),
      );

  /// Emits whenever the customer's info changes: purchases, restores, renewals and refreshes.
  /// A listener added later also gets the latest value once. One native subscription serves all listeners.
  static final Stream<CustomerInfo> customerInfoUpdates =
      Stream<CustomerInfo>.multi((controller) {
    final replay = _listeners++ > 0 ? _latest : null;
    if (replay != null) controller.add(replay);
    final subscription = _events.listen(
      (info) {
        _latest = info;
        controller.add(info);
      },
      onError: controller.addError,
      onDone: controller.close,
    );
    controller.onCancel = () {
      if (--_listeners == 0) _latest = null;
      return subscription.cancel();
    };
  }, isBroadcast: true);

  /// Starts the SDK with an anonymous customer. [logLevel] defaults to debug in debug builds.
  /// [applePayMerchantId] turns on Apple Pay on iOS and is ignored on Android.
  /// Calling it again with the same options does nothing. With other options for the same key the
  /// native SDK is rebuilt and the token provider last given to [logInWithTokenProvider] is attached
  /// again; with another key the customer is a new one and the provider is dropped.
  static Future<void> configure(
    String publicKey, {
    String? baseUrl,
    LogLevel? logLevel,
    String? applePayMerchantId,
  }) async {
    final options = [publicKey, baseUrl, logLevel?.name, applePayMerchantId];
    await _call<void>('configure', {
      'publicKey': publicKey,
      'baseUrl': baseUrl,
      'logLevel': logLevel?.name,
      'applePayMerchantId': applePayMerchantId,
    });
    final previous = _options;
    _options = options;
    if (previous == null || _sameOptions(previous, options)) return;
    if (previous.first != publicKey) {
      _latest = null;
      _tokenProvider = null;
    } else if (_tokenProvider != null) {
      try {
        await _info('logInWithTokenProvider');
      } on TinkerException {
        // The provider stays set; the next call that needs a token reports the failure.
      }
    }
  }

  static bool _sameOptions(List<String?> a, List<String?> b) {
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  /// Signs in with a customer token minted by your backend.
  static Future<CustomerInfo> logIn(String customerToken) async {
    final info = await _info('logIn', {'customerToken': customerToken});
    _tokenProvider = null;
    return info;
  }

  /// Signs in with a provider the native SDK calls whenever it needs a token.
  /// Call it again after every app launch.
  static Future<CustomerInfo> logInWithTokenProvider(
    Future<String> Function() provider,
  ) {
    _tokenProvider = provider;
    _channel.setMethodCallHandler(_onNativeCall);
    return _info('logInWithTokenProvider');
  }

  /// Forgets the signed-in customer and continues as a new anonymous customer.
  static Future<void> logOut() async {
    await _call<void>('logOut');
    _tokenProvider = null;
    _latest = null;
  }

  static Future<CustomerInfo> customerInfo() => _info('customerInfo');

  static Future<EntitlementStatus> entitlement(String id) async =>
      EntitlementStatus.fromJson(
        _plain(await _call<Object?>('entitlement', {'id': id})),
      );

  static Future<bool> isEntitled(String id) async =>
      await _call<bool>('isEntitled', {'id': id}) ?? false;

  /// The offerings with the store's localised price on each package.
  static Future<CustomerOfferings> offerings() async =>
      CustomerOfferings.fromJson(_plain(await _call<Object?>('offerings')));

  /// Sets customer attributes; a null value removes one.
  static Future<CustomerInfo> setAttributes(Map<String, String?> attributes) =>
      _info('setAttributes', {'attributes': attributes});

  /// Buys [package] with the App Store or Google Play. [replacing] and [replacementMode] switch plans on Android and are ignored on iOS.
  static Future<PurchaseResult> purchase(
    OfferingPackage package, {
    OfferingPackage? replacing,
    ReplacementMode replacementMode = ReplacementMode.withTimeProration,
  }) async {
    final result = _plain(
      await _call<Object?>('purchase', {
        ..._target(package),
        'replacing': replacing == null ? null : _target(replacing),
        'replacementMode': replacementMode.wire,
      }),
    );
    return switch (result['type']) {
      'success' => PurchaseSuccess(
          CustomerInfo.fromJson(_plain(result['customer_info'])),
        ),
      'pending' => const PurchasePending(),
      _ => const PurchaseCancelled(),
    };
  }

  /// Sends the purchases the store lists for the user to Tinker.
  static Future<CustomerInfo> restorePurchases() => _info('restorePurchases');

  /// The Tinker Pay methods for a currency and country. Needs a signed-in customer.
  static Future<List<PaymentMethod>> paymentMethods({
    String? currency,
    String? country,
  }) async {
    final methods = await _call<List<Object?>>('paymentMethods', {
      'currency': currency,
      'country': country,
    });
    return [
      for (final method in methods ?? const [])
        PaymentMethod.fromJson(_plain(method)),
    ];
  }

  /// Pays with Tinker Pay for a [package] or a Tinker [productId]. Digital goods in the app use [purchase].
  static Future<PaymentResult> pay(
    PaymentMethod method, {
    OfferingPackage? package,
    String? productId,
    PaymentDetails details = const PaymentDetails(),
  }) async {
    assert(
      (package == null) != (productId == null),
      'Pass either package or productId',
    );
    final result = _plain(
      await _call<Object?>('pay', {
        if (package != null) ..._target(package),
        'productId': productId,
        'method': method.toJson(),
        'details': details.toJson(),
      }),
    );
    return switch (result['type']) {
      'success' => PaymentSuccess(
          CustomerInfo.fromJson(_plain(result['customer_info'])),
        ),
      'pending' => PaymentPending(result['payment_id'] as String),
      'failed' => PaymentFailed(result['status'] as String),
      _ => const PaymentCancelled(),
    };
  }

  /// Cancels a Tinker-billed subscription at the end of the period. [id] is the payment ID of the subscription.
  static Future<CustomerInfo> cancelSubscription(String id) =>
      _info('cancelSubscription', {'id': id});

  /// Opens the store's subscription management, for [package]'s subscription on Android. iOS ignores [package].
  static Future<void> showManageSubscriptions({OfferingPackage? package}) =>
      _call<void>(
        'showManageSubscriptions',
        package == null ? null : _target(package),
      );

  /// Shows the native paywall for [offering] (the current one when null) and buys through the store. Works without a signed-in customer.
  static Future<PaywallResult> presentPaywall({String? offering}) async {
    final result = _plain(
      await _call<Object?>('presentPaywall', {'offering': offering}),
    );
    return switch (result['type']) {
      'purchased' => PaywallPurchased(
          CustomerInfo.fromJson(_plain(result['customer_info'])),
        ),
      'restored' => PaywallRestored(
          CustomerInfo.fromJson(_plain(result['customer_info'])),
        ),
      _ => const PaywallDismissed(),
    };
  }

  static Map<String, Object?> _target(OfferingPackage package) => {
        'offering': package.offeringIdentifier,
        'package': package.identifier,
      };

  static Future<Object?> _onNativeCall(MethodCall call) async {
    final provider = _tokenProvider;
    if (call.method != 'tokenProvider' || provider == null) {
      throw MissingPluginException();
    }
    return provider();
  }

  static Future<CustomerInfo> _info(
    String method, [
    Map<String, Object?>? arguments,
  ]) async =>
      CustomerInfo.fromJson(_plain(await _call<Object?>(method, arguments)));

  static Future<T?> _call<T>(
    String method, [
    Map<String, Object?>? arguments,
  ]) async {
    try {
      return await _channel.invokeMethod<T>(method, arguments);
    } on PlatformException catch (error) {
      throw _exceptionFor(error);
    }
  }

  static JsonMap _plain(Object? value) =>
      value is Map ? _deep(value) as JsonMap : {};

  static Object? _deep(Object? value) => switch (value) {
        Map() => {
            for (final entry in value.entries)
              '${entry.key}': _deep(entry.value),
          },
        List() => [for (final item in value) _deep(item)],
        _ => value,
      };

  static TinkerException _exceptionFor(PlatformException error) {
    final message = error.message ?? error.code;
    final details = _plain(error.details);
    return switch (error.code) {
      'NETWORK_ERROR' => NetworkException(message, error),
      'API_ERROR' => ApiException.from(
          message,
          status: details['status'] as int?,
          details: {
            'error': {
              'code': details['code'],
              'request_id': details['request_id'],
            },
          },
          headers: {
            if (details['retry_after'] != null)
              'retry-after': '${details['retry_after']}',
          },
        ),
      'NOT_CONFIGURED' => NotConfiguredException(message),
      'PRODUCT_UNAVAILABLE' => ProductUnavailableException(
          message,
          productId: details['product_id'] as String?,
        ),
      'NOTHING_TO_REPLACE' => NothingToReplaceException(
          message,
          productId: details['product_id'] as String?,
        ),
      'UNVERIFIED_TRANSACTION' => UnverifiedTransactionException(message),
      'OFFERING_UNAVAILABLE' => OfferingUnavailableException(message),
      'PACKAGE_NOT_FOUND' => PackageNotFoundException(message),
      'LOGIN_REQUIRED' => LoginRequiredException(message),
      'USE_STORE_BILLING' => UseStoreBillingException(message),
      'WALLET_NOT_SUPPORTED' => WalletNotSupportedException(message),
      'BILLING_UNAVAILABLE' => BillingUnavailableException(
          message,
          responseCode: details['response_code'] as int?,
        ),
      _ => TinkerException(message, error.code),
    };
  }
}
