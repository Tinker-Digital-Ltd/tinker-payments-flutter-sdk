# Changelog

## Unreleased

- `Tinker.presentPaywall({offering})` opens Tinker's hosted paywall and returns the refreshed `CustomerInfo`.
- `Tinker.showManageSubscriptions({package})` opens the subscription of a package on Android.
- New exceptions `NothingToReplaceException` and `UnverifiedTransactionException`. `ProductUnavailableException.productId` and `BillingUnavailableException.responseCode` are filled. Android `IllegalArgumentException` and token provider failures arrive as `INVALID_ARGUMENT` and `TOKEN_PROVIDER_ERROR` instead of `TINKER_ERROR`.
- `retryAfter` on `ApiException` now arrives on Android too, as whole seconds.
- `customerInfoUpdates` emits `TinkerException` errors instead of `PlatformException`.
- `NonSubscriptionTransaction.isSandbox`.
- Apple Pay and Google Pay sheets through `paymentMethods` and `pay`. New optional `applePayMerchantId` on `Tinker.configure` (iOS only).
- Test store: with a `pk_test_` key, packages without a store product are available with their test price and `purchase` shows a native test dialog. No Dart changes.

## 0.2.0

- Flutter plugin for iOS and Android that bridges the native Tinker Payments SDKs: `Tinker.configure`, `logIn`, `logInWithTokenProvider`, `logOut`, `customerInfo`, `entitlement`, `isEntitled`, `offerings`, `setAttributes`, `purchase`, `restorePurchases`, `customerInfoUpdates`, `paymentMethods`, `pay`, `cancelSubscription` and `showManageSubscriptions`.
- New exceptions: `NotConfiguredException`, `ProductUnavailableException`, `LoginRequiredException`, `UseStoreBillingException`, `WalletNotSupportedException`, `BillingUnavailableException`.
- `CustomerInfo.appAccountToken`, and `OfferingPackage.offeringIdentifier`, `storePrice` and `isAvailable`.
- `TinkerClient` is unchanged.
- Requires the next backend release.
- An empty customer token throws `INVALID_TOKEN` instead of a network error.
