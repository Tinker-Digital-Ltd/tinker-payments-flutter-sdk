import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tinker_payments/tinker_payments.dart';

const _info = {
  'external_customer_id': 'c1',
  'aliases': ['a'],
  'first_seen': '2026-01-01T00:00:00Z',
  'entitlements': {
    'active': {
      'pro': {'identifier': 'pro', 'is_active': true},
    },
    'all': <String, Object>{},
  },
  'active_subscriptions': ['pro_monthly'],
  'all_purchased_product_identifiers': ['pro_monthly'],
  'non_subscription_transactions': <Object>[],
  'attributes': {'plan': 'beta'},
  'app_account_token': 'token-1',
  'management_url': 'https://manage.example.com',
};

const _offerings = {
  'current_offering_identifier': 'default',
  'offerings': [
    {
      'identifier': 'default',
      'display_name': 'Default',
      'packages': [
        {
          'identifier': 'monthly',
          'billing_period': 'monthly',
          'offering_identifier': 'default',
          'store_price': r'$4.99',
          'is_available': true,
          'product': {
            'id': 'p1',
            'name': 'Pro',
            'price': 4.99,
            'access_period': 'P1M',
            'product_type': 'subscription',
            'store_product_ids': {'APP_STORE': 'com.acme.pro'},
            'digital': false,
          },
        },
        {
          'identifier': 'annual',
          'offering_identifier': 'default',
          'is_available': false,
          'product': {'id': 'p2'},
        },
      ],
    },
  ],
};

const _method = {
  'method': 'mobile_money',
  'name': 'Mobile money',
  'fields': [
    {'name': 'phone', 'required': true},
  ],
  'completes': 'await_customer',
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const channel = MethodChannel('tinker_payments');
  const codec = StandardMethodCodec();
  late List<MethodCall> calls;
  late Object? Function(MethodCall) reply;

  setUp(() {
    calls = [];
    reply = (_) => null;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return reply(call);
    });
  });

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  Future<OfferingPackage> loadPackage([int index = 0]) async {
    reply = (_) => _offerings;
    final offerings = await Tinker.offerings();
    calls.clear();
    return offerings.offerings.first.packages[index];
  }

  test('configure sends key, base url and log level', () async {
    await Tinker.configure(
      'pk_test_1',
      baseUrl: 'http://localhost:8080',
      logLevel: LogLevel.debug,
      applePayMerchantId: 'merchant.com.acme',
    );
    expect(calls.single.method, 'configure');
    expect(calls.single.arguments, {
      'publicKey': 'pk_test_1',
      'baseUrl': 'http://localhost:8080',
      'logLevel': 'debug',
      'applePayMerchantId': 'merchant.com.acme',
    });
  });

  test('configure sends null defaults', () async {
    await Tinker.configure('pk_test_1');
    expect(calls.single.arguments, {
      'publicKey': 'pk_test_1',
      'baseUrl': null,
      'logLevel': null,
      'applePayMerchantId': null,
    });
  });

  test('logIn, customerInfo, restorePurchases and logOut', () async {
    reply = (_) => _info;
    final info = await Tinker.logIn('tok');
    expect(calls.single.arguments, {'customerToken': 'tok'});
    expect(info.externalCustomerId, 'c1');
    expect(info.appAccountToken, 'token-1');
    expect(info.managementUrl, 'https://manage.example.com');
    expect(info.activeEntitlements['pro']!.isActive, isTrue);
    expect(info.attributes, {'plan': 'beta'});
    await Tinker.customerInfo();
    await Tinker.restorePurchases();
    await Tinker.logOut();
    expect(calls.map((c) => c.method), [
      'logIn',
      'customerInfo',
      'restorePurchases',
      'logOut',
    ]);
  });

  test('entitlement and isEntitled', () async {
    reply = (_) => {'identifier': 'pro', 'is_active': true};
    expect((await Tinker.entitlement('pro')).isActive, isTrue);
    reply = (_) => true;
    expect(await Tinker.isEntitled('pro'), isTrue);
    expect(calls.map((c) => c.arguments), [
      {'id': 'pro'},
      {'id': 'pro'},
    ]);
  });

  test('offerings carry store price and availability', () async {
    reply = (_) => _offerings;
    final offerings = await Tinker.offerings();
    final packages = offerings.offerings.single.packages;
    expect(offerings.currentOfferingIdentifier, 'default');
    expect(packages[0].storePrice, r'$4.99');
    expect(packages[0].isAvailable, isTrue);
    expect(packages[0].offeringIdentifier, 'default');
    final product = packages[0].product;
    expect(product.accessPeriod, 'P1M');
    expect(product.productType, 'subscription');
    expect(product.storeProductIds, {'APP_STORE': 'com.acme.pro'});
    expect(product.digital, isFalse);
    expect(packages[1].product.digital, isTrue);
    expect(packages[1].storePrice, isNull);
    expect(packages[1].isAvailable, isFalse);
  });

  test('test store package is available with its test price', () async {
    reply = (_) => {
          'current_offering_identifier': 'default',
          'offerings': [
            {
              'identifier': 'default',
              'display_name': 'Default',
              'packages': [
                {
                  'identifier': 'monthly',
                  'offering_identifier': 'default',
                  'store_price': r'$4.99',
                  'is_available': true,
                  'product': {'id': 'p1', 'price': 4.99},
                },
              ],
            },
          ],
        };
    final package = (await Tinker.offerings()).offerings.single.packages.single;
    expect(package.isAvailable, isTrue);
    expect(package.storePrice, r'$4.99');
  });

  test('packages without an offering identifier take the offering\'s',
      () async {
    final offerings = CustomerOfferings.fromJson({
      'current_offering_identifier': 'default',
      'offerings': [
        {
          'identifier': 'default',
          'display_name': 'Default',
          'packages': [
            {
              'identifier': 'monthly',
              'product': {'id': 'p1'}
            },
          ],
        },
      ],
    });
    final package = offerings.offerings.single.packages.single;
    expect(package.offeringIdentifier, 'default');
    reply = (_) => {'type': 'cancelled'};
    await Tinker.purchase(package);
    expect(calls.single.arguments['offering'], 'default');
  });

  test('setAttributes sends nulls to delete', () async {
    reply = (_) => _info;
    await Tinker.setAttributes({'plan': 'beta', 'old': null});
    expect(calls.single.arguments, {
      'attributes': {'plan': 'beta', 'old': null},
    });
  });

  test('purchase maps success, cancelled and pending', () async {
    final package = await loadPackage();
    reply = (_) => {'type': 'success', 'customer_info': _info};
    final success = await Tinker.purchase(package);
    expect((success as PurchaseSuccess).customerInfo.externalCustomerId, 'c1');
    expect(calls.single.arguments, {
      'offering': 'default',
      'package': 'monthly',
      'replacing': null,
      'replacementMode': 'WITH_TIME_PRORATION',
    });
    reply = (_) => {'type': 'cancelled'};
    expect(await Tinker.purchase(package), isA<PurchaseCancelled>());
    reply = (_) => {'type': 'pending'};
    expect(await Tinker.purchase(package), isA<PurchasePending>());
  });

  test('purchase sends the replaced package and mode', () async {
    final package = await loadPackage();
    final old = await loadPackage(1);
    reply = (_) => {'type': 'pending'};
    await Tinker.purchase(
      package,
      replacing: old,
      replacementMode: ReplacementMode.deferred,
    );
    expect(calls.single.arguments, {
      'offering': 'default',
      'package': 'monthly',
      'replacing': {'offering': 'default', 'package': 'annual'},
      'replacementMode': 'DEFERRED',
    });
  });

  test('paymentMethods sends currency and country', () async {
    reply = (_) => [_method];
    final methods = await Tinker.paymentMethods(currency: 'KES', country: 'KE');
    expect(calls.single.arguments, {'currency': 'KES', 'country': 'KE'});
    expect(methods.single.method, 'mobile_money');
    expect(methods.single.fields.single.required, isTrue);
    expect(methods.single.completes, 'await_customer');
  });

  test('wallet methods pass through paymentMethods and pay', () async {
    const wallet = {
      'method': 'apple_pay',
      'name': 'Apple Pay',
      'fields': [],
      'completes': 'wallet',
    };
    reply = (_) => [wallet];
    final method = (await Tinker.paymentMethods()).single;
    expect(method.completes, 'wallet');
    reply = (_) => {'type': 'cancelled'};
    expect(await Tinker.pay(method, productId: 'p1'), isA<PaymentCancelled>());
    expect((calls.last.arguments as Map)['method'], wallet);
  });

  test('pay with a package sends method and details', () async {
    final package = await loadPackage();
    final method = PaymentMethod.fromJson(_method);
    reply = (_) => {'type': 'pending', 'payment_id': 'pay_1'};
    final result = await Tinker.pay(
      method,
      package: package,
      details: const PaymentDetails(phone: '254712345678'),
    );
    expect((result as PaymentPending).paymentId, 'pay_1');
    expect(calls.single.arguments, {
      'offering': 'default',
      'package': 'monthly',
      'productId': null,
      'method': _method,
      'details': {
        'phone': '254712345678',
        'email': null,
        'name': null,
        'country': null,
      },
    });
  });

  test('pay with a product id maps every result', () async {
    final method = PaymentMethod.fromJson(_method);
    reply = (_) => {'type': 'success', 'customer_info': _info};
    expect(await Tinker.pay(method, productId: 'p1'), isA<PaymentSuccess>());
    expect(calls.single.arguments['productId'], 'p1');
    expect(calls.single.arguments.containsKey('package'), isFalse);
    reply = (_) => {'type': 'cancelled'};
    expect(await Tinker.pay(method, productId: 'p1'), isA<PaymentCancelled>());
    reply = (_) => {'type': 'failed', 'status': 'expired'};
    final failed = await Tinker.pay(method, productId: 'p1');
    expect((failed as PaymentFailed).status, 'expired');
  });

  test('cancelSubscription and showManageSubscriptions', () async {
    reply = (_) => _info;
    await Tinker.cancelSubscription('sub_1');
    expect(calls.single.arguments, {'id': 'sub_1'});
    reply = (_) => null;
    await Tinker.showManageSubscriptions();
    expect(calls.last.method, 'showManageSubscriptions');
    expect(calls.last.arguments, isNull);
    final package =
        CustomerOfferings.fromJson(_offerings).offerings.single.packages.first;
    await Tinker.showManageSubscriptions(package: package);
    expect(calls.last.arguments, {'offering': 'default', 'package': 'monthly'});
  });

  test('presentPaywall sends the offering and maps the three results',
      () async {
    reply = (_) => {'type': 'purchased', 'customer_info': _info};
    final purchased = await Tinker.presentPaywall(offering: 'default');
    expect(calls.single.method, 'presentPaywall');
    expect(calls.single.arguments, {'offering': 'default'});
    expect((purchased as PaywallPurchased).customerInfo.externalCustomerId,
        'c1');
    reply = (_) => {'type': 'restored', 'customer_info': _info};
    expect(await Tinker.presentPaywall(), isA<PaywallRestored>());
    reply = (_) => {'type': 'dismissed'};
    expect(await Tinker.presentPaywall(), isA<PaywallDismissed>());
  });

  test('non subscription transactions carry isSandbox', () {
    final info = CustomerInfo.fromJson({
      ..._info,
      'non_subscription_transactions': [
        {'id': 't1', 'is_sandbox': true},
      ],
    });
    expect(info.nonSubscriptionTransactions.single.isSandbox, isTrue);
  });

  test('token provider round trip', () async {
    reply = (_) => _info;
    var providerCalls = 0;
    await Tinker.logInWithTokenProvider(() async {
      providerCalls++;
      return 'fresh-token';
    });
    expect(calls.single.method, 'logInWithTokenProvider');
    ByteData? response;
    await messenger.handlePlatformMessage(
      'tinker_payments',
      codec.encodeMethodCall(const MethodCall('tokenProvider')),
      (data) => response = data,
    );
    expect(providerCalls, 1);
    expect(codec.decodeEnvelope(response!), 'fresh-token');
  });

  group('errors', () {
    Future<Object> thrown(String code, {Object? details}) async {
      reply = (_) => throw PlatformException(
            code: code,
            message: 'native message',
            details: details,
          );
      try {
        await Tinker.customerInfo();
      } catch (error) {
        return error;
      }
      fail('did not throw');
    }

    test('api error keeps status, code, request id and retry-after', () async {
      final error = await thrown(
        'API_ERROR',
        details: {
          'status': 429,
          'code': 'RATE_LIMIT_EXCEEDED',
          'request_id': 'req_1',
          'retry_after': 30,
        },
      ) as ApiException;
      expect(error.message, 'native message');
      expect(error.httpStatus, 429);
      expect(error.errorCode, 'RATE_LIMIT_EXCEEDED');
      expect(error.requestId, 'req_1');
      expect(error.retryAfter, '30');
    });

    test('typed errors', () async {
      expect(await thrown('NETWORK_ERROR'), isA<NetworkException>());
      expect(await thrown('NOT_CONFIGURED'), isA<NotConfiguredException>());
      expect(
        await thrown('PRODUCT_UNAVAILABLE'),
        isA<ProductUnavailableException>(),
      );
      expect(
        await thrown('PACKAGE_NOT_FOUND'),
        isA<PackageNotFoundException>(),
      );
      expect(
        await thrown('OFFERING_UNAVAILABLE'),
        isA<OfferingUnavailableException>(),
      );
      expect(await thrown('LOGIN_REQUIRED'), isA<LoginRequiredException>());
      expect(
        await thrown('USE_STORE_BILLING'),
        isA<UseStoreBillingException>(),
      );
      expect(
        await thrown('WALLET_NOT_SUPPORTED'),
        isA<WalletNotSupportedException>(),
      );
      expect(
        await thrown('BILLING_UNAVAILABLE'),
        isA<BillingUnavailableException>(),
      );
    });

    test('new codes and details are kept', () async {
      final unavailable = await thrown(
        'PRODUCT_UNAVAILABLE',
        details: {'product_id': 'com.acme.pro'},
      ) as ProductUnavailableException;
      expect(unavailable.productId, 'com.acme.pro');
      final replace = await thrown(
        'NOTHING_TO_REPLACE',
        details: {'product_id': 'old'},
      ) as NothingToReplaceException;
      expect(replace.productId, 'old');
      expect(
        await thrown('UNVERIFIED_TRANSACTION'),
        isA<UnverifiedTransactionException>(),
      );
      final billing = await thrown(
        'BILLING_UNAVAILABLE',
        details: {'response_code': 3},
      ) as BillingUnavailableException;
      expect(billing.responseCode, 3);
    });

    test('unknown codes become TinkerException with the native code', () async {
      final error = await thrown('NO_ACTIVITY') as TinkerException;
      expect(error.code, 'NO_ACTIVITY');
      expect(error.message, 'native message');
    });
  });

  test('customerInfoUpdates is a broadcast stream of CustomerInfo', () async {
    const events = EventChannel('tinker_payments/customer_info');
    messenger.setMockStreamHandler(
      events,
      MockStreamHandler.inline(
        onListen: (arguments, sink) {
          sink.success(_info);
        },
      ),
    );
    expect(Tinker.customerInfoUpdates.isBroadcast, isTrue);
    final info = await Tinker.customerInfoUpdates.first;
    expect(info.externalCustomerId, 'c1');
    messenger.setMockStreamHandler(events, null);
  });

  test('customerInfoUpdates maps stream errors', () async {
    const events = EventChannel('tinker_payments/customer_info');
    messenger.setMockStreamHandler(
      events,
      MockStreamHandler.inline(
        onListen: (arguments, sink) {
          sink.error(code: 'NETWORK_ERROR', message: 'offline');
        },
      ),
    );
    await expectLater(
      Tinker.customerInfoUpdates,
      emitsError(isA<NetworkException>()),
    );
    messenger.setMockStreamHandler(events, null);
  });

  test('two listeners share one native subscription and both get events',
      () async {
    const events = EventChannel('tinker_payments/customer_info');
    var listens = 0;
    var cancels = 0;
    MockStreamHandlerEventSink? native;
    messenger.setMockStreamHandler(
      events,
      MockStreamHandler.inline(
        onListen: (arguments, sink) {
          listens++;
          native = sink;
        },
        onCancel: (arguments) => cancels++,
      ),
    );
    final first = <CustomerInfo>[];
    final second = <CustomerInfo>[];
    final a = Tinker.customerInfoUpdates.listen(first.add);
    final b = Tinker.customerInfoUpdates.listen(second.add);
    await Future<void>.delayed(Duration.zero);
    native!.success(_info);
    await Future<void>.delayed(Duration.zero);
    expect(listens, 1);
    expect([first.length, second.length], [1, 1]);
    await a.cancel();
    expect(cancels, 0);
    await b.cancel();
    await Future<void>.delayed(Duration.zero);
    expect(cancels, 1);
    messenger.setMockStreamHandler(events, null);
  });

  test(
      'a late listener gets the latest customer info once, then every update once',
      () async {
    const events = EventChannel('tinker_payments/customer_info');
    MockStreamHandlerEventSink? native;
    messenger.setMockStreamHandler(
      events,
      MockStreamHandler.inline(onListen: (arguments, sink) => native = sink),
    );
    final first = <String>[];
    final late = <String>[];
    final a = Tinker.customerInfoUpdates
        .listen((i) => first.add(i.externalCustomerId));
    await Future<void>.delayed(Duration.zero);
    native!.success(_info);
    await Future<void>.delayed(Duration.zero);
    final b = Tinker.customerInfoUpdates
        .listen((i) => late.add(i.externalCustomerId));
    native!.success({..._info, 'external_customer_id': 'c2'});
    await Future<void>.delayed(Duration.zero);
    expect(first, ['c1', 'c2']);
    expect(late, ['c1', 'c2']);
    await a.cancel();
    await b.cancel();
    await Future<void>.delayed(Duration.zero);
    messenger.setMockStreamHandler(events, null);
  });

  test('changed options re-attach the token provider, a changed key drops it',
      () async {
    reply = (_) => _info;
    await Tinker.configure('pk_test_1');
    await Tinker.logInWithTokenProvider(() async => 't');
    calls.clear();
    await Tinker.configure('pk_test_1');
    expect(calls.map((c) => c.method), ['configure']);
    calls.clear();
    await Tinker.configure('pk_test_1', baseUrl: 'http://localhost:8080');
    expect(calls.map((c) => c.method), ['configure', 'logInWithTokenProvider']);
    calls.clear();
    await Tinker.configure('pk_test_2', baseUrl: 'http://localhost:8080');
    await Tinker.configure('pk_test_2');
    expect(calls.map((c) => c.method), ['configure', 'configure']);
    await Tinker.logOut();
  });

  test('a plain logIn drops the provider so a rebuild does not bring it back',
      () async {
    reply = (_) => _info;
    await Tinker.configure('pk_test_3');
    await Tinker.logInWithTokenProvider(() async => 't');
    await Tinker.logIn('tok');
    calls.clear();
    await Tinker.configure('pk_test_3', logLevel: LogLevel.debug);
    expect(calls.map((c) => c.method), ['configure']);
  });

  test('a second sheet is an api error with its code and a zero status',
      () async {
    reply = (_) => throw PlatformException(
          code: 'API_ERROR',
          message: 'Another Tinker sheet is already showing.',
          details: {'status': 0, 'code': 'PRESENTATION_IN_PROGRESS'},
        );
    final error = await Tinker.presentPaywall()
        .then<Object>((_) => 0, onError: (Object e) => e) as ApiException;
    expect(
        [error.errorCode, error.httpStatus], ['PRESENTATION_IN_PROGRESS', 0]);
  });
}
