# Changelog

## 0.3.0

- Swift Package Manager support on iOS: apps using it (Flutter's default) get the `TinkerPayments` iOS SDK automatically, with no `Podfile` line. CocoaPods still works.
- Requires Flutter 3.41 or later (Dart 3.11).

## 0.2.1

- First release on pub.dev.

## 0.2.0

- `Tinker.presentPaywall({offering})` shows a native paywall and buys through the store; it no longer opens a hosted page, needs no `logIn`, and returns `PaywallResult` (`PaywallPurchased`, `PaywallRestored` with `customerInfo`, or `PaywallDismissed`) instead of `CustomerInfo`.
- New `OfferingUnavailableException` (`OFFERING_UNAVAILABLE`) for a missing or empty offering.
- `paywallUrl` (web flow) carries the customer token in the URL fragment (`#token=`), not the query.
- The native `PRESENTATION_UNAVAILABLE` (no window, or a finishing Activity) arrives as `TinkerException` with code `NO_ACTIVITY`, like the plugin's own guard.
- Documented the final payment statuses: `authorised` and unknown statuses keep waiting (`PaymentPending` on timeout), `partially_refunded` is paid.
- `customerInfoUpdates` replays the latest value once to a late listener, on both platforms.
- `configure` with other options for the same key re-attaches the token provider; another key, `logIn(token)` and `logOut` drop it.
- iOS: `logOut` throws before `configure`; `presentPaywall` and `pay` (redirect, wallet) fail with `NO_ACTIVITY` when there is no key window; a pending token request fails at once when the engine detaches (Android too).
- `customerInfoUpdates` is one shared stream: a second listener no longer silently ends the first.
- Packages parsed from an `Offering` take its identifier when they carry none, so `purchase` finds them natively.
- Android: an unknown method is answered as not implemented instead of crashing the app; any thrown error is reported to Dart. A token provider that does not answer fails after 30 seconds on both platforms. iOS: the update subscription ends with the plugin.
- `Tinker.showManageSubscriptions({package})` opens the subscription of a package on Android.
- New exceptions `NothingToReplaceException` and `UnverifiedTransactionException`. `ProductUnavailableException.productId` and `BillingUnavailableException.responseCode` are filled. Android `IllegalArgumentException` and token provider failures arrive as `INVALID_ARGUMENT` and `TOKEN_PROVIDER_ERROR` instead of `TINKER_ERROR`.
- `retryAfter` on `ApiException` now arrives on Android too, as whole seconds.
- `customerInfoUpdates` emits `TinkerException` errors instead of `PlatformException`.
- `NonSubscriptionTransaction.isSandbox`.
- Apple Pay and Google Pay sheets through `paymentMethods` and `pay`. New optional `applePayMerchantId` on `Tinker.configure` (iOS only).
- Test store: with a `pk_test_` key, packages without a store product are available with their test price and `purchase` shows a native test dialog. No Dart changes.

- Flutter plugin for iOS and Android that bridges the native Tinker Payments SDKs: `Tinker.configure`, `logIn`, `logInWithTokenProvider`, `logOut`, `customerInfo`, `entitlement`, `isEntitled`, `offerings`, `setAttributes`, `purchase`, `restorePurchases`, `customerInfoUpdates`, `paymentMethods`, `pay`, `cancelSubscription` and `showManageSubscriptions`.
- New exceptions: `NotConfiguredException`, `ProductUnavailableException`, `LoginRequiredException`, `UseStoreBillingException`, `WalletNotSupportedException`, `BillingUnavailableException`.
- `CustomerInfo.appAccountToken`, and `OfferingPackage.offeringIdentifier`, `storePrice` and `isAvailable`.
- `TinkerClient` is unchanged.
- Requires the next backend release.
- An empty customer token throws `INVALID_TOKEN` instead of a network error.
