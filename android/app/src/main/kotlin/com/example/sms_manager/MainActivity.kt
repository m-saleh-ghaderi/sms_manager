package com.example.sms_manager

import android.app.Activity
import android.app.KeyguardManager
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.database.Cursor
import android.hardware.biometrics.BiometricManager
import android.hardware.biometrics.BiometricPrompt
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.CancellationSignal
import android.provider.Telephony
import android.telephony.SubscriptionInfo
import android.telephony.SubscriptionManager
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val CHANNEL = "com.example.sms_manager/sms"
    private val EVENT_CHANNEL = "com.example.sms_manager/sms_events"
    private val BIOMETRICS_CHANNEL = "com.example.sms_manager/biometrics"
    private val REQUEST_DEVICE_CREDENTIAL = 4109

    private var pendingCredentialResult: MethodChannel.Result? = null
    private var activeCancellationSignal: CancellationSignal? = null
    private val smsQueryExecutor = Executors.newSingleThreadExecutor()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Prevent SMS, OTP, and bank balance exposure in screenshots and Recents.
        window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
    }

    override fun onDestroy() {
        activeCancellationSignal?.cancel()
        activeCancellationSignal = null
        smsQueryExecutor.shutdownNow()
        super.onDestroy()
    }

    private fun runSmsQuery(
        result: MethodChannel.Result,
        errorCode: String,
        query: () -> Any?,
    ) {
        smsQueryExecutor.execute {
            try {
                val value = query()
                runOnUiThread {
                    if (!isFinishing && !isDestroyed) {
                        result.success(value)
                    }
                }
            } catch (e: Exception) {
                runOnUiThread {
                    if (!isFinishing && !isDestroyed) {
                        result.error(errorCode, e.localizedMessage, null)
                    }
                }
            }
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, EVENT_CHANNEL)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    SmsEventBridge.attach(events)
                }

                override fun onCancel(arguments: Any?) {
                    SmsEventBridge.detach()
                }
            })

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "getInboxSms" -> {
                    val afterId = (call.argument<Number>("afterId"))?.toLong()
                    val beforeId = (call.argument<Number>("beforeId"))?.toLong()
                    val minDate = (call.argument<Number>("minDate"))?.toLong()
                    val limit = call.argument<Int>("limit") ?: 100
                    runSmsQuery(result, "SMS_READ_ERROR") {
                        readSmsMessages(
                            Telephony.Sms.Inbox.CONTENT_URI,
                            afterId = afterId,
                            beforeId = beforeId,
                            minDate = minDate,
                            limit = limit,
                        )
                    }
                }
                "getSentSms" -> {
                    val afterId = (call.argument<Number>("afterId"))?.toLong()
                    val beforeId = (call.argument<Number>("beforeId"))?.toLong()
                    val minDate = (call.argument<Number>("minDate"))?.toLong()
                    val limit = call.argument<Int>("limit") ?: 100
                    runSmsQuery(result, "SMS_SENT_READ_ERROR") {
                        readSmsMessages(
                            Telephony.Sms.Sent.CONTENT_URI,
                            afterId = afterId,
                            beforeId = beforeId,
                            minDate = minDate,
                            limit = limit,
                        )
                    }
                }
                "getInboxCount" -> {
                    runSmsQuery(result, "SMS_COUNT_ERROR") {
                        getInboxCount()
                    }
                }
                "findRecentSmsId" -> {
                    val address = call.argument<String>("address") ?: ""
                    val body = call.argument<String>("body") ?: ""
                    val minDate = (call.argument<Number>("minDate"))?.toLong()
                    runSmsQuery(result, "SMS_FIND_ERROR") {
                        findRecentSmsId(address, body, minDate)
                    }
                }
                "dialNumber" -> {
                    val rawPhone = call.argument<String>("phone")?.trim().orEmpty()
                    val sanitizedPhone = rawPhone.filter { it in '0'..'9' || it == '+' || it == '*' || it == '#' }
                    if (sanitizedPhone.isEmpty()) {
                        result.success(false)
                    } else {
                        try {
                            // Use Uri.fromParts so USSD `#` characters (e.g. `*141#`) are encoded, not truncated.
                            val dialIntent = Intent(Intent.ACTION_DIAL, Uri.fromParts("tel", sanitizedPhone, null))
                            startActivity(dialIntent)
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("DIAL_ERROR", e.localizedMessage, null)
                        }
                    }
                }
                "openUrl" -> {
                    val rawUrl = call.argument<String>("url")?.trim().orEmpty()
                    val lower = rawUrl.lowercase()
                    val hasHttpScheme = lower.startsWith("http://") || lower.startsWith("https://")
                    val hasOtherScheme = !hasHttpScheme && Regex("^[a-z][a-z0-9+.\\-]*:").containsMatchIn(lower)
                    val normalizedUrl = when {
                        rawUrl.isEmpty() || hasOtherScheme -> ""
                        hasHttpScheme -> rawUrl
                        else -> "https://$rawUrl"
                    }
                    val parsed = if (normalizedUrl.isNotEmpty()) Uri.parse(normalizedUrl) else null
                    val validHost = parsed?.host?.isNotBlank() == true
                    val validScheme = parsed?.scheme.equals("http", ignoreCase = true) ||
                        parsed?.scheme.equals("https", ignoreCase = true)
                    val hasUserInfo = parsed?.userInfo?.isNotEmpty() == true
                    if (parsed == null || !validScheme || !validHost || hasUserInfo) {
                        result.success(false)
                    } else {
                        try {
                            val viewIntent = Intent(Intent.ACTION_VIEW, parsed).apply {
                                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            }
                            startActivity(viewIntent)
                            result.success(true)
                        } catch (_: Exception) {
                            result.success(false)
                        }
                    }
                }
                "setAppLanguage" -> {
                    val language = call.argument<String>("language") ?: "fa"
                    getSharedPreferences(SmsCategoryHelper.NATIVE_PREFS_NAME, Context.MODE_PRIVATE)
                        .edit()
                        .putString(SmsCategoryHelper.KEY_APP_LANGUAGE, language)
                        .apply()
                    result.success(null)
                }
                "setCustomRules" -> {
                    val rulesJson = call.argument<String>("rulesJson") ?: "[]"
                    getSharedPreferences(SmsCategoryHelper.NATIVE_PREFS_NAME, Context.MODE_PRIVATE)
                        .edit()
                        .putString(SmsCategoryHelper.KEY_CUSTOM_RULES_JSON, rulesJson)
                        .apply()
                    result.success(null)
                }
                "setNotificationsEnabled" -> {
                    val enabled = call.argument<Boolean>("enabled") ?: false
                    getSharedPreferences(SmsCategoryHelper.NATIVE_PREFS_NAME, Context.MODE_PRIVATE)
                        .edit()
                        .putBoolean(SmsCategoryHelper.KEY_NOTIFICATIONS_ENABLED, enabled)
                        .apply()
                    if (!enabled) {
                        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
                        manager?.cancelAll()
                    }
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, BIOMETRICS_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getCapability" -> {
                        result.success(getBiometricCapability())
                    }
                    "authenticate" -> {
                        val title = call.argument<String>("title") ?: "Authentication"
                        val subtitle = call.argument<String>("subtitle") ?: ""
                        val description = call.argument<String>("description") ?: ""
                        authenticateDevice(title, subtitle, description, result)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == REQUEST_DEVICE_CREDENTIAL) {
            val pending = pendingCredentialResult ?: return
            pendingCredentialResult = null
            if (resultCode == Activity.RESULT_OK) {
                pending.success(mapOf("status" to "success"))
            } else {
                pending.success(mapOf("status" to "cancelled"))
            }
        }
    }

    private fun getBiometricCapability(): Map<String, Any> {
        val keyguardManager = getSystemService(Context.KEYGUARD_SERVICE) as? KeyguardManager
        val biometricManager = getSystemService(Context.BIOMETRIC_SERVICE) as? BiometricManager

        val hasBiometrics: Boolean
        val hasDeviceCredential: Boolean

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            hasBiometrics = biometricManager?.canAuthenticate(
                BiometricManager.Authenticators.BIOMETRIC_STRONG or
                    BiometricManager.Authenticators.BIOMETRIC_WEAK
            ) == BiometricManager.BIOMETRIC_SUCCESS

            hasDeviceCredential = biometricManager?.canAuthenticate(
                BiometricManager.Authenticators.DEVICE_CREDENTIAL
            ) == BiometricManager.BIOMETRIC_SUCCESS || (keyguardManager?.isDeviceSecure == true)
        } else {
            @Suppress("DEPRECATION")
            val legacyBio = biometricManager?.canAuthenticate() == BiometricManager.BIOMETRIC_SUCCESS
            hasBiometrics = legacyBio
            hasDeviceCredential = keyguardManager?.isDeviceSecure == true
        }

        return mapOf(
            "hasBiometrics" to hasBiometrics,
            "hasDeviceCredential" to hasDeviceCredential,
            "canAuthenticate" to (hasBiometrics || hasDeviceCredential)
        )
    }

    private fun authenticateDevice(
        title: String,
        subtitle: String,
        description: String,
        result: MethodChannel.Result
    ) {
        val capability = getBiometricCapability()
        val hasBiometrics = capability["hasBiometrics"] == true
        val hasDeviceCredential = capability["hasDeviceCredential"] == true

        if (!hasBiometrics && !hasDeviceCredential) {
            result.success(mapOf("status" to "unavailable"))
            return
        }

        // Cancel any lingering previous prompt cleanly.
        activeCancellationSignal?.cancel()
        activeCancellationSignal = null
        pendingCredentialResult?.let {
            pendingCredentialResult = null
            it.success(mapOf("status" to "cancelled"))
        }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            val builder = BiometricPrompt.Builder(this)
                .setTitle(title)
            if (subtitle.isNotEmpty()) builder.setSubtitle(subtitle)
            if (description.isNotEmpty()) builder.setDescription(description)
            builder.setAllowedAuthenticators(
                BiometricManager.Authenticators.BIOMETRIC_STRONG or
                    BiometricManager.Authenticators.BIOMETRIC_WEAK or
                    BiometricManager.Authenticators.DEVICE_CREDENTIAL
            )
            launchBiometricPrompt(builder.build(), result)
        } else {
            // API 29: if hardware biometrics are enrolled, use BiometricPrompt with device credential fallback;
            // otherwise launch the ConfirmDeviceCredential activity for screen-lock PIN/pattern.
            if (hasBiometrics) {
                val builder = BiometricPrompt.Builder(this)
                    .setTitle(title)
                if (subtitle.isNotEmpty()) builder.setSubtitle(subtitle)
                if (description.isNotEmpty()) builder.setDescription(description)
                @Suppress("DEPRECATION")
                builder.setDeviceCredentialAllowed(true)
                launchBiometricPrompt(builder.build(), result)
            } else {
                val keyguardManager = getSystemService(Context.KEYGUARD_SERVICE) as? KeyguardManager
                @Suppress("DEPRECATION")
                val intent = keyguardManager?.createConfirmDeviceCredentialIntent(
                    title,
                    subtitle.ifEmpty { description }
                )
                if (intent == null) {
                    result.success(mapOf("status" to "unavailable"))
                } else {
                    pendingCredentialResult = result
                    @Suppress("DEPRECATION")
                    startActivityForResult(intent, REQUEST_DEVICE_CREDENTIAL)
                }
            }
        }
    }

    private fun launchBiometricPrompt(prompt: BiometricPrompt, result: MethodChannel.Result) {
        val signal = CancellationSignal()
        activeCancellationSignal = signal
        var replied = false

        fun finish(payload: Map<String, Any>) {
            if (replied) return
            replied = true
            if (activeCancellationSignal === signal) {
                activeCancellationSignal = null
            }
            result.success(payload)
        }

        prompt.authenticate(
            signal,
            mainExecutor,
            object : BiometricPrompt.AuthenticationCallback() {
                override fun onAuthenticationSucceeded(authResult: BiometricPrompt.AuthenticationResult) {
                    finish(mapOf("status" to "success"))
                }

                override fun onAuthenticationError(errorCode: Int, errString: CharSequence) {
                    val status = when (errorCode) {
                        BiometricPrompt.BIOMETRIC_ERROR_USER_CANCELED,
                        BiometricPrompt.BIOMETRIC_ERROR_CANCELED -> "cancelled"
                        BiometricPrompt.BIOMETRIC_ERROR_NO_BIOMETRICS,
                        BiometricPrompt.BIOMETRIC_ERROR_HW_NOT_PRESENT,
                        BiometricPrompt.BIOMETRIC_ERROR_NO_DEVICE_CREDENTIAL -> "unavailable"
                        else -> "error"
                    }
                    finish(
                        mapOf(
                            "status" to status,
                            "code" to errorCode,
                            "message" to errString.toString()
                        )
                    )
                }

                override fun onAuthenticationFailed() {
                    // System dialog remains visible so the user can retry.
                }
            }
        )
    }

    private fun getSimSlotMap(): Map<Int, Int> {
        val simMap = mutableMapOf<Int, Int>()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP_MR1) {
            try {
                val sm = getSystemService(Context.TELEPHONY_SUBSCRIPTION_SERVICE) as? SubscriptionManager
                val list = sm?.activeSubscriptionInfoList
                if (list != null) {
                    for (info in list) {
                        // simSlotIndex is 0-indexed; convert to 1-indexed (1 or 2)
                        simMap[info.subscriptionId] = info.simSlotIndex + 1
                    }
                }
            } catch (_: SecurityException) {
                // If READ_PHONE_STATE is not granted, fallback gracefully
            }
        }
        return simMap
    }

    private fun readSmsMessages(
        uri: Uri,
        afterId: Long?,
        beforeId: Long?,
        minDate: Long?,
        limit: Int,
    ): List<Map<String, Any?>> {
        val messages = mutableListOf<Map<String, Any?>>()
        val simMap = getSimSlotMap()

        val projection = arrayOf(
            Telephony.Sms._ID,
            Telephony.Sms.ADDRESS,
            Telephony.Sms.BODY,
            Telephony.Sms.DATE,
            Telephony.Sms.READ,
            Telephony.Sms.SUBSCRIPTION_ID
        )

        val conditions = mutableListOf<String>()
        val args = mutableListOf<String>()
        if (afterId != null) {
            conditions.add("${Telephony.Sms._ID} > ?")
            args.add(afterId.toString())
        }
        if (beforeId != null) {
            conditions.add("${Telephony.Sms._ID} < ?")
            args.add(beforeId.toString())
        }
        if (minDate != null) {
            conditions.add("${Telephony.Sms.DATE} >= ?")
            args.add(minDate.toString())
        }

        val selection = conditions.takeIf { it.isNotEmpty() }?.joinToString(" AND ")
        val selectionArgs = args.takeIf { it.isNotEmpty() }?.toTypedArray()

        val safeLimit = limit.coerceIn(1, 500)
        val baseOrder = if (afterId != null && beforeId == null) {
            "${Telephony.Sms._ID} ASC"
        } else {
            "${Telephony.Sms._ID} DESC"
        }

        val cursor: Cursor? = try {
            contentResolver.query(
                uri,
                projection,
                selection,
                selectionArgs,
                "$baseOrder LIMIT $safeLimit"
            )
        } catch (_: Exception) {
            contentResolver.query(
                uri,
                projection,
                selection,
                selectionArgs,
                baseOrder
            )
        }

        cursor?.use {
            val idIndex = it.getColumnIndex(Telephony.Sms._ID)
            val addressIndex = it.getColumnIndex(Telephony.Sms.ADDRESS)
            val bodyIndex = it.getColumnIndex(Telephony.Sms.BODY)
            val dateIndex = it.getColumnIndex(Telephony.Sms.DATE)
            val readIndex = it.getColumnIndex(Telephony.Sms.READ)
            val subIdIndex = it.getColumnIndex(Telephony.Sms.SUBSCRIPTION_ID)

            while (it.moveToNext() && messages.size < safeLimit) {
                val id = if (idIndex != -1) it.getLong(idIndex) else 0L
                val address = if (addressIndex != -1) it.getString(addressIndex) ?: "" else ""
                val body = if (bodyIndex != -1) it.getString(bodyIndex) ?: "" else ""
                val date = if (dateIndex != -1) it.getLong(dateIndex) else 0L
                val read = if (readIndex != -1) it.getInt(readIndex) == 1 else false
                val subId = if (subIdIndex != -1) it.getInt(subIdIndex) else -1
                val simSlot = simMap[subId]

                messages.add(
                    mapOf(
                        "id" to id,
                        "address" to address,
                        "body" to body,
                        "date" to date,
                        "isRead" to read,
                        "simSlot" to simSlot
                    )
                )
            }
        }

        return messages
    }

    private fun getInboxCount(): Int {
        val uri: Uri = Telephony.Sms.Inbox.CONTENT_URI
        val countFromProjection = try {
            contentResolver.query(uri, arrayOf("count(*)"), null, null, null)?.use {
                if (it.moveToFirst()) it.getInt(0) else 0
            }
        } catch (_: Exception) {
            null
        }
        if (countFromProjection != null) return countFromProjection

        return contentResolver.query(
            uri,
            arrayOf(Telephony.Sms._ID),
            null,
            null,
            null,
        )?.use { it.count } ?: 0
    }

    private fun normalizeAddressForMatch(raw: String): String {
        var s = raw.trim().replace(Regex("[\\s\\-().]"), "")
        if (s.startsWith("+98")) {
            s = "0" + s.substring(3)
        } else if (s.startsWith("0098")) {
            s = "0" + s.substring(4)
        } else if (s.startsWith("98") && s.length == 12) {
            s = "0" + s.substring(2)
        }
        return s.lowercase()
    }

    private fun findRecentSmsId(address: String, body: String, minDate: Long?): Long? {
        val uri: Uri = Telephony.Sms.Inbox.CONTENT_URI
        val projection = arrayOf(
            Telephony.Sms._ID,
            Telephony.Sms.ADDRESS,
            Telephony.Sms.BODY,
            Telephony.Sms.DATE
        )
        val selection = if (minDate != null) "${Telephony.Sms.DATE} >= ?" else null
        val selectionArgs = if (minDate != null) arrayOf(minDate.toString()) else null
        val baseOrder = "${Telephony.Sms._ID} DESC"

        val cursor: Cursor? = try {
            contentResolver.query(
                uri,
                projection,
                selection,
                selectionArgs,
                "$baseOrder LIMIT 25",
            )
        } catch (_: Exception) {
            contentResolver.query(
                uri,
                projection,
                selection,
                selectionArgs,
                baseOrder,
            )
        }

        val targetBody = body.replace("\r\n", "\n").trim()
        val targetAddr = normalizeAddressForMatch(address)
        var scanned = 0

        cursor?.use {
            val idIndex = it.getColumnIndex(Telephony.Sms._ID)
            val addressIndex = it.getColumnIndex(Telephony.Sms.ADDRESS)
            val bodyIndex = it.getColumnIndex(Telephony.Sms.BODY)

            while (it.moveToNext() && scanned < 50) {
                scanned++
                val rowBody = (if (bodyIndex != -1) it.getString(bodyIndex) ?: "" else "")
                    .replace("\r\n", "\n")
                    .trim()
                if (rowBody != targetBody) continue

                val rowAddress = if (addressIndex != -1) it.getString(addressIndex) ?: "" else ""
                val addressMatches = rowAddress.equals(address, ignoreCase = true) ||
                    (targetAddr.isNotEmpty() && normalizeAddressForMatch(rowAddress) == targetAddr)

                if (addressMatches && idIndex != -1) {
                    return it.getLong(idIndex)
                }
            }
        }
        return null
    }
}
