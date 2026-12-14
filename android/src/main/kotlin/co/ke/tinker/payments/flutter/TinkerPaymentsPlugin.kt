package co.ke.tinker.payments.flutter

import android.app.Activity
import android.content.Context
import co.ke.tinker.payments.android.ApiError
import co.ke.tinker.payments.android.BillingUnavailableError
import co.ke.tinker.payments.android.CustomerOfferings
import co.ke.tinker.payments.android.LogLevel
import co.ke.tinker.payments.android.LoginRequiredError
import co.ke.tinker.payments.android.NetworkError
import co.ke.tinker.payments.android.NotConfiguredError
import co.ke.tinker.payments.android.Package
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
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withContext
import kotlin.coroutines.resume
import kotlin.coroutines.resumeWithException

private class NoActivityError : Exception("This call needs a foreground Activity, but the app has none right now.")

class TinkerPaymentsPlugin : FlutterPlugin, ActivityAware, MethodChannel.MethodCallHandler, EventChannel.StreamHandler {
    private lateinit var channel: MethodChannel
    private lateinit var events: EventChannel
    private lateinit var context: Context
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private val packages = HashMap<String, Package>()
    private var activity: Activity? = null
    private var updates: Job? = null

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        context = binding.applicationContext
        channel = MethodChannel(binding.binaryMessenger, "tinker_payments").also { it.setMethodCallHandler(this) }
        events = EventChannel(binding.binaryMessenger, "tinker_payments/customer_info").also { it.setStreamHandler(this) }
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
        events.setStreamHandler(null)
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
            } catch (e: Exception) {
                fail(e, result::error)
            }
        }
    }

    override fun onListen(arguments: Any?, sink: EventChannel.EventSink) {
        updates = scope.launch {
            try {
                Tinker.customerInfoUpdates.collect { sink.success(customerInfoMap(it)) }
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                fail(e, sink::error)
            }
        }
    }

    override fun onCancel(arguments: Any?) {
        updates?.cancel()
    }

    private suspend fun dispatch(call: MethodCall): Any? = when (call.method) {
        "configure" -> {
            val level = call.argument<String>("logLevel")?.let { if (it == "debug") LogLevel.DEBUG else LogLevel.OFF }
            Tinker.configure(context, call.argument<String>("publicKey")!!, call.argument("baseUrl"), level)
            null
        }
        "logIn" -> customerInfoMap(Tinker.logIn(call.argument<String>("customerToken")!!))
        "logInWithTokenProvider" -> customerInfoMap(Tinker.logIn { fetchToken() })
        "logOut" -> {
            Tinker.logOut()
            null
        }
        "customerInfo" -> customerInfoMap(Tinker.customerInfo())
        "entitlement" -> entitlementMap(Tinker.entitlement(call.argument<String>("id")!!))
        "isEntitled" -> Tinker.isEntitled(call.argument<String>("id")!!)
        "offerings" -> Tinker.offerings().also { cache(it) }.let(::offeringsMap)
        "setAttributes" -> customerInfoMap(Tinker.setAttributes(call.argument<Map<String, String?>>("attributes")!!))
        "purchase" -> purchaseResultMap(
            Tinker.purchase(
                requireActivity(),
                findPackage(call.arguments as Map<*, *>),
                call.argument<Map<*, *>>("replacing")?.let { findPackage(it) },
                ReplacementMode.valueOf(call.argument<String>("replacementMode")!!),
            ),
        )
        "restorePurchases" -> customerInfoMap(Tinker.restorePurchases())
        "paymentMethods" -> Tinker.paymentMethods(call.argument<String>("currency") ?: throw IllegalArgumentException("currency is required on Android."), call.argument("country")).map(::paymentMethodMap)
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
                    Tinker.pay(activity, findPackage(call.arguments as Map<*, *>), method, details)
                },
            )
        }
        "cancelSubscription" -> customerInfoMap(Tinker.cancelSubscription(call.argument<String>("id")!!))
        "showManageSubscriptions" -> {
            Tinker.showManageSubscriptions(requireActivity())
            null
        }
        else -> throw NotImplementedError(call.method)
    }

    private fun requireActivity() = activity ?: throw NoActivityError()

    private fun cache(offerings: CustomerOfferings) {
        packages.clear()
        for (offering in offerings.offerings) {
            for (pkg in offering.packages) packages["${offering.identifier}/${pkg.identifier}"] = pkg
        }
    }

    private suspend fun findPackage(target: Map<*, *>): Package {
        val key = "${target["offering"]}/${target["package"]}"
        packages[key]?.let { return it }
        cache(Tinker.offerings())
        return packages[key] ?: throw IllegalArgumentException("Package $key is not in the current offerings.")
    }

    private suspend fun fetchToken(): String = withContext(Dispatchers.Main) {
        suspendCancellableCoroutine { continuation ->
            channel.invokeMethod("tokenProvider", null, object : MethodChannel.Result {
                override fun success(result: Any?) = continuation.resume(result as String)
                override fun error(errorCode: String, errorMessage: String?, errorDetails: Any?) =
                    continuation.resumeWithException(IllegalStateException(errorMessage ?: errorCode))
                override fun notImplemented() = continuation.resumeWithException(IllegalStateException("tokenProvider is not set"))
            })
        }
    }

    private fun fail(e: Exception, report: (String, String?, Any?) -> Unit) {
        val message = e.message
        when (e) {
            is NetworkError -> report("NETWORK_ERROR", message, null)
            is ApiError -> report("API_ERROR", message, mapOf("status" to e.httpStatus, "code" to e.code, "request_id" to e.requestId))
            is NotConfiguredError -> report("NOT_CONFIGURED", message, null)
            is ProductUnavailableError -> report("PRODUCT_UNAVAILABLE", message, null)
            is LoginRequiredError -> report("LOGIN_REQUIRED", message, null)
            is UseStoreBillingError -> report("USE_STORE_BILLING", message, null)
            is WalletNotSupportedError -> report("WALLET_NOT_SUPPORTED", message, null)
            is BillingUnavailableError -> report("BILLING_UNAVAILABLE", message, mapOf("response_code" to e.responseCode))
            is NoActivityError -> report("NO_ACTIVITY", message, null)
            else -> report("TINKER_ERROR", message ?: e.toString(), null)
        }
    }
}
