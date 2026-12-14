package co.ke.tinker.payments.flutter

import android.app.Activity
import android.content.Context
import co.ke.tinker.payments.android.ApiError
import co.ke.tinker.payments.android.BillingUnavailableError
import co.ke.tinker.payments.android.LogLevel
import co.ke.tinker.payments.android.LoginRequiredError
import co.ke.tinker.payments.android.NetworkError
import co.ke.tinker.payments.android.NothingToReplaceError
import co.ke.tinker.payments.android.NotConfiguredError
import co.ke.tinker.payments.android.Package
import co.ke.tinker.payments.android.PackageNotFoundError
import co.ke.tinker.payments.android.PaymentDetails
import co.ke.tinker.payments.android.ProductUnavailableError
import co.ke.tinker.payments.android.ReplacementMode
import co.ke.tinker.payments.android.Tinker
import co.ke.tinker.payments.android.UseStoreBillingError
import co.ke.tinker.payments.android.WalletNotSupportedError
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.lang.ref.WeakReference
import kotlinx.coroutines.CancellableContinuation
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import kotlin.coroutines.resume
import kotlin.coroutines.resumeWithException

private class NoActivityError : Exception("This call needs a foreground Activity, but the app has none right now.")

private class TokenProviderError(message: String) : Exception(message)

private const val TOKEN_TIMEOUT_MS = 30_000L

class TinkerPaymentsPlugin : FlutterPlugin, ActivityAware, MethodChannel.MethodCallHandler, EventChannel.StreamHandler {
    private lateinit var channel: MethodChannel
    private lateinit var events: EventChannel
    private lateinit var context: Context
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private var activity: Activity? = null
    private var updates: Job? = null
    private val pendingTokens = mutableSetOf<CancellableContinuation<String>>()

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        context = binding.applicationContext
        channel = MethodChannel(binding.binaryMessenger, "tinker_payments").also { it.setMethodCallHandler(this) }
        events = EventChannel(binding.binaryMessenger, "tinker_payments/customer_info").also { it.setStreamHandler(this) }
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
        events.setStreamHandler(null)
        pendingTokens.toList().forEach { if (it.isActive) it.resumeWithException(TokenProviderError("The Flutter engine was detached.")) }
        pendingTokens.clear()
        scope.cancel()
    }

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        activity = binding.activity
    }

    override fun onDetachedFromActivityForConfigChanges() {
        activity = null
    }

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) {
        activity = binding.activity
    }

    override fun onDetachedFromActivity() {
        activity = null
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        scope.launch {
            try {
                result.success(dispatch(call))
            } catch (e: CancellationException) {
                throw e
            } catch (e: NotImplementedError) {
                result.notImplemented()
            } catch (e: Throwable) {
                fail(e, result::error)
            }
        }
    }

    override fun onListen(arguments: Any?, sink: EventChannel.EventSink) {
        updates = scope.launch {
            try {
                Tinker.customerInfoUpdates.collect { sink.success(it.toJson()) }
            } catch (e: CancellationException) {
                throw e
            } catch (e: Throwable) {
                fail(e, sink::error)
            }
        }
    }

    override fun onCancel(arguments: Any?) {
        updates?.cancel()
    }

    private suspend fun dispatch(call: MethodCall): Any? = when (call.method) {
        "configure" -> {
            val level = call.argument<String>("logLevel")?.let { LogLevel.valueOf(it.uppercase()) }
            Tinker.configure(context, call.argument<String>("publicKey")!!, call.argument("baseUrl"), level)
            null
        }
        "logIn" -> Tinker.logIn(call.argument<String>("customerToken")!!).toJson()
        "logInWithTokenProvider" -> {
            val plugin = WeakReference(this)
            Tinker.logIn { plugin.get()?.fetchToken() ?: throw TokenProviderError("The Flutter engine was detached.") }.toJson()
        }
        "logOut" -> {
            Tinker.logOut()
            null
        }
        "customerInfo" -> Tinker.customerInfo().toJson()
        "entitlement" -> Tinker.entitlement(call.argument<String>("id")!!).toJson()
        "isEntitled" -> Tinker.isEntitled(call.argument<String>("id")!!)
        "offerings" -> Tinker.offerings().toJson()
        "setAttributes" -> Tinker.setAttributes(call.argument<Map<String, String?>>("attributes")!!).toJson()
        "purchase" -> purchaseResultMap(
            Tinker.purchase(
                requireActivity(),
                packageFor(call.arguments as Map<*, *>),
                call.argument<Map<*, *>>("replacing")?.let { packageFor(it) },
                ReplacementMode.valueOf(call.argument<String>("replacementMode")!!),
            ),
        )
        "restorePurchases" -> Tinker.restorePurchases().toJson()
        "paymentMethods" -> Tinker.paymentMethods(call.argument("currency"), call.argument("country")).map { it.toJson() }
        "pay" -> {
            val method = paymentMethodFrom(call.argument<Map<*, *>>("method")!!)
            val details = call.argument<Map<String, String?>>("details")!!.let {
                PaymentDetails(it["phone"], it["email"], it["name"], it["country"])
            }
            val productId = call.argument<String>("productId")
            val activity = requireActivity()
            paymentResultMap(
                if (productId != null) {
                    Tinker.pay(activity, productId, method, details)
                } else {
                    Tinker.pay(activity, packageFor(call.arguments as Map<*, *>), method, details)
                },
            )
        }
        "cancelSubscription" -> Tinker.cancelSubscription(call.argument<String>("id")!!).toJson()
        "showManageSubscriptions" -> {
            Tinker.showManageSubscriptions(requireActivity(), (call.arguments as? Map<*, *>)?.let { packageFor(it) })
            null
        }
        "presentPaywall" -> paywallResultMap(Tinker.presentPaywall(requireActivity(), call.argument("offering")))
        else -> throw NotImplementedError(call.method)
    }

    private fun requireActivity() = activity ?: throw NoActivityError()

    private suspend fun packageFor(target: Map<*, *>): Package =
        Tinker.packageFor(target["offering"] as? String ?: "", target["package"] as? String ?: "")

    private suspend fun fetchToken(): String = withTimeoutOrNull(TOKEN_TIMEOUT_MS) {
        withContext(Dispatchers.Main) {
            suspendCancellableCoroutine { continuation ->
                pendingTokens += continuation
                continuation.invokeOnCancellation { pendingTokens -= continuation }
                channel.invokeMethod("tokenProvider", null, object : MethodChannel.Result {
                    override fun success(result: Any?) {
                        pendingTokens -= continuation
                        if (continuation.isActive) continuation.resume(result as String)
                    }
                    override fun error(errorCode: String, errorMessage: String?, errorDetails: Any?) {
                        pendingTokens -= continuation
                        if (continuation.isActive) continuation.resumeWithException(TokenProviderError(errorMessage ?: errorCode))
                    }
                    override fun notImplemented() {
                        pendingTokens -= continuation
                        if (continuation.isActive) continuation.resumeWithException(TokenProviderError("tokenProvider is not set"))
                    }
                })
            }
        }
    } ?: throw TokenProviderError("The token provider did not answer in ${TOKEN_TIMEOUT_MS / 1000} seconds.")

    private fun fail(e: Throwable, report: (String, String?, Any?) -> Unit) {
        val message = e.message
        when (e) {
            is NetworkError -> report("NETWORK_ERROR", message, null)
            is ApiError -> if (e.code == "PRESENTATION_UNAVAILABLE") report("NO_ACTIVITY", message, null) else if (e.code == "OFFERING_UNAVAILABLE") report("OFFERING_UNAVAILABLE", message, null) else report("API_ERROR", message, mapOf("status" to e.httpStatus, "code" to e.code, "request_id" to e.requestId, "retry_after" to e.retryAfter))
            is NotConfiguredError -> report("NOT_CONFIGURED", message, null)
            is PackageNotFoundError -> report("PACKAGE_NOT_FOUND", message, null)
            is ProductUnavailableError -> report("PRODUCT_UNAVAILABLE", message, mapOf("product_id" to e.productId))
            is NothingToReplaceError -> report("NOTHING_TO_REPLACE", message, mapOf("product_id" to e.productId))
            is LoginRequiredError -> report("LOGIN_REQUIRED", message, null)
            is UseStoreBillingError -> report("USE_STORE_BILLING", message, null)
            is WalletNotSupportedError -> report("WALLET_NOT_SUPPORTED", message, null)
            is BillingUnavailableError -> report("BILLING_UNAVAILABLE", message, mapOf("response_code" to e.responseCode))
            is NoActivityError -> report("NO_ACTIVITY", message, null)
            is TokenProviderError -> report("TOKEN_PROVIDER_ERROR", message, null)
            is IllegalArgumentException -> report("INVALID_ARGUMENT", message, null)
            else -> report("TINKER_ERROR", message ?: e.toString(), null)
        }
    }
}
