import 'dart:async';

import 'package:flutter/material.dart';
import 'package:tinker_payments/tinker_payments.dart';

void main() => runApp(const MaterialApp(home: Home()));

class Home extends StatefulWidget {
  const Home({super.key});

  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  final _key = TextEditingController();
  final _baseUrl = TextEditingController();
  final _token = TextEditingController();
  final _entitlement = TextEditingController(text: 'pro');
  final _currency = TextEditingController(text: 'KES');
  final _phone = TextEditingController();
  StreamSubscription<CustomerInfo>? _updates;
  CustomerOfferings? _offerings;
  List<PaymentMethod> _methods = [];
  CustomerInfo? _info;
  String _status = 'Enter a public key and configure.';

  Future<void> _run(String label, Future<Object?> Function() action) async {
    setState(() => _status = '$label...');
    try {
      final result = await action();
      setState(() => _status = '$label: ${result ?? 'done'}');
    } on TinkerException catch (error) {
      setState(
        () => _status = '$label failed (${error.code}): ${error.message}',
      );
    }
  }

  Future<void> _configure() => _run('Configure', () async {
    await Tinker.configure(
      _key.text.trim(),
      baseUrl: _baseUrl.text.trim().isEmpty ? null : _baseUrl.text.trim(),
    );
    await _updates?.cancel();
    _updates = Tinker.customerInfoUpdates.listen(
      (info) => setState(() => _info = info),
    );
    return 'configured';
  });

  Future<void> _logIn() => _run('Log in', () async {
    _info = await Tinker.logIn(_token.text.trim());
    return _info!.externalCustomerId;
  });

  Future<void> _loadOfferings() => _run('Offerings', () async {
    _offerings = await Tinker.offerings();
    return '${_offerings!.offerings.length} offerings';
  });

  Future<void> _buy(OfferingPackage package) => _run('Purchase', () async {
    final result = await Tinker.purchase(package);
    if (result is PurchaseSuccess) _info = result.customerInfo;
    return result.runtimeType;
  });

  Future<void> _paywall() => _run('Paywall', () async {
    final result = await Tinker.presentPaywall();
    switch (result) {
      case PaywallPurchased(:final customerInfo) ||
          PaywallRestored(:final customerInfo):
        _info = customerInfo;
      case PaywallDismissed():
    }
    return result.runtimeType;
  });

  Future<void> _restore() => _run('Restore', () async {
    _info = await Tinker.restorePurchases();
    return 'restored';
  });

  Future<void> _check() => _run('Entitlement', () async {
    return Tinker.isEntitled(_entitlement.text.trim());
  });

  Future<void> _loadMethods() => _run('Payment methods', () async {
    _methods = await Tinker.paymentMethods(currency: _currency.text.trim());
    return _methods.map((m) => m.method).join(', ');
  });

  Future<void> _pay(PaymentMethod method, OfferingPackage package) =>
      _run('Pay', () async {
        final result = await Tinker.pay(
          method,
          package: package,
          details: PaymentDetails(
            phone: _phone.text.trim().isEmpty ? null : _phone.text.trim(),
          ),
        );
        if (result is PaymentSuccess) _info = result.customerInfo;
        return result.runtimeType;
      });

  @override
  void dispose() {
    _updates?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final packages = [
      for (final offering in _offerings?.offerings ?? <Offering>[])
        ...offering.packages,
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('Tinker Payments')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(_status),
          const Divider(),
          TextField(
            controller: _key,
            decoration: const InputDecoration(
              labelText: 'Public key (pk_test_...)',
            ),
          ),
          TextField(
            controller: _baseUrl,
            decoration: const InputDecoration(labelText: 'Base URL (optional)'),
          ),
          FilledButton(onPressed: _configure, child: const Text('Configure')),
          TextField(
            controller: _token,
            decoration: const InputDecoration(
              labelText: 'Customer token (optional)',
            ),
          ),
          FilledButton(onPressed: _logIn, child: const Text('Log in')),
          const Divider(),
          Row(
            children: [
              FilledButton(
                onPressed: _loadOfferings,
                child: const Text('Offerings'),
              ),
              const SizedBox(width: 8),
              FilledButton(onPressed: _restore, child: const Text('Restore')),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: _paywall,
                child: const Text('Show paywall'),
              ),
            ],
          ),
          for (final package in packages)
            ListTile(
              title: Text(package.product.name),
              subtitle: Text(
                package.isAvailable
                    ? package.storePrice ?? ''
                    : 'Unavailable in the store',
              ),
              trailing: FilledButton(
                onPressed: package.isAvailable ? () => _buy(package) : null,
                child: const Text('Buy'),
              ),
            ),
          const Divider(),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _entitlement,
                  decoration: const InputDecoration(labelText: 'Entitlement'),
                ),
              ),
              FilledButton(onPressed: _check, child: const Text('Check')),
            ],
          ),
          Text('Active: ${_info?.activeEntitlements.keys.join(', ') ?? '-'}'),
          const Divider(),
          const Text('Tinker Pay'),
          TextField(
            controller: _currency,
            decoration: const InputDecoration(labelText: 'Currency'),
          ),
          TextField(
            controller: _phone,
            decoration: const InputDecoration(
              labelText: 'Phone (mobile money)',
            ),
          ),
          FilledButton(
            onPressed: _loadMethods,
            child: const Text('Load methods'),
          ),
          for (final method in _methods)
            for (final package in packages)
              ListTile(
                title: Text('${package.product.name} with ${method.name}'),
                trailing: FilledButton(
                  onPressed: () => _pay(method, package),
                  child: const Text('Pay'),
                ),
              ),
        ],
      ),
    );
  }
}
