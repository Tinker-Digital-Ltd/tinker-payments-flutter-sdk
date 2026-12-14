# Tinker Payments Flutter SDK

Flutter plugin for Tinker Payments. It bridges the native SDKs (StoreKit 2 on iOS, Google Play Billing on Android) so an app can sell in-app purchases and take Tinker Pay payments from Dart. All store, identity, caching, purchase and payment logic lives in the native SDKs; the plugin only passes calls across.

It also keeps the pure-Dart `TinkerClient` for token-based reads (see [Token client](#token-client-pure-dart)).

Requires iOS 15+ and Android minSdk 23.

## Install

```yaml
dependencies:
  tinker_payments:
    git:
      url: https://github.com/Tinker-Digital-Ltd/tinker-payments-flutter-sdk.git
```

The plugin depends on `TinkerPayments ~> 0.2` (CocoaPods) and `ke.co.tinker:payments-android:0.2.2`. Those native SDKs must be published, or your app must resolve them another way:

- iOS: add `pod 'TinkerPayments', :path => '<path to tinker-payments-ios-sdk>'` to the `Runner` target in your `Podfile`.
- Android: run `./gradlew :payments-android:publishToMavenLocal` in the native SDK and add `mavenLocal()` to `allprojects { repositories { ... } }` in `android/build.gradle`.

Add the In-App Purchase capability to the iOS target.

## Quick start

```dart
import 'package:tinker_payments/tinker_payments.dart';

await Tinker.configure('pk_test_...');                        // app start
final offerings = await Tinker.offerings();                   // packages carry storePrice
final result = await Tinker.purchase(offerings.offerings.first.packages.first);
if (await Tinker.isEntitled('pro')) unlock();
```

`pk_test_` keys use the sandbox API, `pk_live_` keys the live API. Pass `baseUrl` to use another backend. `Tinker.purchase` returns `PurchaseSuccess`, `PurchaseCancelled` or `PurchasePending` (Ask to Buy, slow payments; approved purchases arrive on `Tinker.customerInfoUpdates`).

```dart
Text(package.isAvailable ? package.storePrice! : 'Unavailable');
Tinker.customerInfoUpdates.listen((info) => update(info));   // a late listener also gets the latest value once
```

A package the store did not return is listed with `isAvailable == false`.

### Test store

With a `pk_test_` key, a package the store has no product for is available (`isAvailable == true`, `storePrice` is the Tinker price) and `Tinker.purchase` shows a native "Test purchase" dialog (purchase, fail, cancel). Fail throws `BillingUnavailableException`, cancel returns `PurchaseCancelled`. It works in a simulator or emulator with no store setup. Sandbox only: `pk_live_` keys never use it.

## Identifying customers

Without a call the customer is anonymous. To tie purchases to your users, mint a customer token on your backend and call:

```dart
await Tinker.logIn(token);                                            // merges the anonymous customer
await Tinker.logInWithTokenProvider(() => myBackend.fetchToken());    // native calls it when a token is needed
await Tinker.logOut();
await Tinker.setAttributes({'email': 'a@b.c', 'old': null});          // needs logIn; null deletes
final info = await Tinker.restorePurchases();
```

`logInWithTokenProvider` is not persisted: call it again after every launch. `configure` with the same options does nothing. With other options for the same key (base URL, log level, merchant ID) the native SDK is rebuilt and the plugin attaches the last provider again; with another key the customer is a new one and the provider is dropped. `logIn(token)` and `logOut` also drop it.

On Android, `purchase(package, replacing: oldPackage, replacementMode: ReplacementMode.withTimeProration)` switches plans; iOS ignores both. `Tinker.showManageSubscriptions()` opens the store's subscription management; pass `package:` to open that subscription on Android (iOS ignores it).

```dart
final result = await Tinker.presentPaywall(offering: 'default');   // omit offering for the current one
switch (result) {
  case PaywallPurchased(:final customerInfo): break   // bought in the store
  case PaywallRestored(:final customerInfo): break    // a restore found access the offering grants
  case PaywallDismissed(): break                      // closed without buying
}
```

`Tinker.presentPaywall` shows a native paywall in the app and buys through the App Store or Google Play, like `purchase`. It needs no `logIn`. A missing or empty offering, or one with nothing that can be bought, throws `OfferingUnavailableException`. For a web checkout on a merchant's site, use `TinkerClient.paywallUrl` instead (see below).

## Purchases vs Tinker Pay

App Store and Google Play rules require `Tinker.purchase` for digital goods and services used in the app. Use Tinker Pay (cards, mobile money, bank) for physical goods and services, or for digital products only where the merchant allowed it in Purchase rules; otherwise `pay` throws `UseStoreBillingException`. The plugin never picks for you. Tinker Pay needs a signed-in customer.

```dart
final methods = await Tinker.paymentMethods(currency: 'KES', country: 'KE');   // currency is optional
final result = await Tinker.pay(methods.first,
    package: package, details: const PaymentDetails(phone: '254712345678'));    // or productId: '...'
switch (result) {
  case PaymentSuccess(:final customerInfo): unlock(customerInfo);
  case PaymentPending(:final paymentId): break;   // still waiting; check customerInfo() later
  case PaymentCancelled(): break;
  case PaymentFailed(:final status): show(status);
}
await Tinker.cancelSubscription(subscriptionPaymentId);   // Tinker-billed subscriptions only
```

`method.fields` lists what to collect for `PaymentDetails`. Only `success`, `captured` and `partially_refunded` return `PaymentSuccess`. `authorised` (funds held, no access yet) and any status the native SDK does not know keep waiting, so a wait that ends on them returns `PaymentPending`. `failed`, `expired`, `cancelled`, `blocked`, `refunded` and `reversed` return `PaymentFailed`. Starting a payment retries a 5xx, 408, 429, 202 or network error up to 5 times with the same idempotency key, waiting for `Retry-After` (1 to 30 s). Mobile money waits up to two minutes for the customer to confirm.

### Apple Pay and Google Pay

`paymentMethods` lists `apple_pay` or `google_pay` when the device can pay, and `pay` shows the sheet. Enable the wallet on your Stripe account for both.

- iOS: pass `applePayMerchantId` to `Tinker.configure` and add the Apple Pay capability for that merchant ID in Xcode. Without it `apple_pay` is not listed and `pay` throws `NotConfiguredException`.
- Android: nothing to add; `applePayMerchantId` is ignored.

## Errors

All extend `TinkerException` (`message`, `code`). The messages come from the native SDKs and say what to check.

- `ApiException` (`httpStatus`, `errorCode`, `requestId`, `retryAfter`), `FeatureNotSupportedException`
- `NetworkException`
- `NotConfiguredException`, `LoginRequiredException`, `UseStoreBillingException`, `WalletNotSupportedException`, `PackageNotFoundException`
- `ProductUnavailableException` (`productId`)
- `OfferingUnavailableException` (`presentPaywall` with a missing or empty offering, or one with nothing to buy)
- `BillingUnavailableException` (`responseCode`, Android: Play's `BillingResponseCode`)
- `NothingToReplaceException` (`productId`, Android: `replacing` is not owned), `UnverifiedTransactionException` (iOS: StoreKit could not verify the transaction)
- `ApiException` with `errorCode` `PRESENTATION_IN_PROGRESS` (both platforms, `httpStatus` 0): another sheet (payment page, native paywall, Apple Pay, test-store dialog) is showing; wait for it to close.
- Other native failures arrive as a plain `TinkerException` with the native code: `NO_ACTIVITY` (nothing to present from: no foreground or a finishing Activity on Android, no key window on iOS, test-store dialog included; the native `PRESENTATION_UNAVAILABLE` arrives as this one), `TOKEN_PROVIDER_ERROR` (the token provider failed or did not answer in 30 seconds), `INVALID_ARGUMENT` (Android).

`customerInfoUpdates` emits the same exceptions as stream errors. `retryAfter` is the `Retry-After` in whole seconds, rounded up, on both platforms (a string).

## Example

`example/` has a minimal app: public key and optional base URL, offerings with prices, buy, restore, entitlements and a Tinker Pay section. Its iOS `Podfile` points at the native SDK by path; Android resolves it from Maven local.

## Token client (pure Dart)

### Initialise

Your backend mints the customer token with the server SDK (`POST /v1/merchant/customers/{id}/token`). The client calls your callback for the token, caches it, and on a 401 `TOKEN_INVALID` fetches a new one and retries once.

```dart
import 'package:tinker_payments/tinker_payments.dart';

final client = TinkerClient(
  publicKey: 'pk_live_...',
  getCustomerToken: () async => fetchTokenFromYourBackend(),
);
```

`pk_test_` keys use `https://sandbox-api.tinkerpayments.com`; others use `https://api.tinkerpayments.com`. Pass `baseUrl` to override (`/v1` is appended if missing). Pass `httpClient` to inject a `package:http` client.

### Usage

```dart
final info = await client.getCustomerInfo();
final pro = await client.getEntitlement('pro');
final entitled = await client.isEntitled('pro');
final offerings = await client.getOfferings();
await client.setAttributes({'plan': 'beta', 'old_key': null});
```

`setAttributes` rejects keys starting with `$` with 403 `RESERVED_ATTRIBUTE`; those are set from the server only.

`getCustomerInfo` returns 404 `CUSTOMER_NOT_FOUND` for a customer with no purchases, promotions or attributes yet.

Responses are typed: `CustomerInfo`, `EntitlementStatus` and `CustomerOfferings` (with `Offering`, `OfferingPackage`, `Product`, `OfferingExperiment`). Fields are camelCase and dates are `DateTime`; `attributes` and offering `metadata` stay `Map<String, dynamic>`. `getCustomerInfo` exposes entitlements as `activeEntitlements` and `allEntitlements`.

### Web paywall URL

For web checkouts, where the merchant's site handles the return. In an app, use `Tinker.presentPaywall`, which buys through the store.

```dart
final url = await client.paywallUrl(returnUrl: 'https://app.example.com/after-purchase', offering: 'default');
```

Open `url` in a browser or web view. It carries `pk`, `return_url` and the optional `offering` (omit it for the current offering) in the query, and the current customer token in the fragment (`#token=…`), which browsers never send to servers or in the `Referer` header; all URL-encoded. Do not log or store the URL. The hosted page only accepts an `https` return URL (or `http://localhost`). The customer comes back with `package`, `offering`, `product_id` and `billing_period` appended. Pass `paywallBaseUrl` to override the site origin (default `https://tinkerpayments.com`, path `/paywall`).

### Client errors

All extend `TinkerException` (`message`, `code`, `status`, `details`). An empty customer token throws it with `code` `INVALID_TOKEN`.

- `ApiException` (`code` `API_ERROR`): `httpStatus`, `errorCode`, `providerCode`, `requestId`, `retryAfter`, `outcome`.
- `FeatureNotSupportedException`: `gateway`, `feature`, `alternatives`.
- `NetworkException` (`NETWORK_ERROR`): `cause`.
- `InvalidPayloadException` (`INVALID_PAYLOAD`).

### Server-started purchases

Purchases are started from your backend with the server SDK's payment initiate, using `productId`, `externalCustomerId` and `presentedOfferingId`.

## Development

```sh
flutter pub get
flutter analyze
flutter test
```
