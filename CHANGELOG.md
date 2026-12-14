# Changelog

## Unreleased

- Apple Pay and Google Pay sheets through `paymentMethods` and `pay`. New optional `applePayMerchantId` on `Tinker.configure` (iOS only).

## 0.2.0

- Flutter plugin for iOS and Android that bridges the native Tinker Payments SDKs: `Tinker.configure`, `logIn`, `logInWithTokenProvider`, `logOut`, `customerInfo`, `entitlement`, `isEntitled`, `offerings`, `setAttributes`, `purchase`, `restorePurchases`, `customerInfoUpdates`, `paymentMethods`, `pay`, `cancelSubscription` and `showManageSubscriptions`.
- New exceptions: `NotConfiguredException`, `ProductUnavailableException`, `LoginRequiredException`, `UseStoreBillingException`, `WalletNotSupportedException`, `BillingUnavailableException`.
- `CustomerInfo.appAccountToken`, and `OfferingPackage.offeringIdentifier`, `storePrice` and `isAvailable`.
- `TinkerClient` is unchanged.
- Requires the next backend release.
- An empty customer token throws `INVALID_TOKEN` instead of a network error.
