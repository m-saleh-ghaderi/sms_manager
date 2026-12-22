package com.example.sms_manager

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.net.Uri
import android.provider.ContactsContract
import androidx.core.content.ContextCompat
import org.json.JSONArray

/**
 * Lightweight native classifier used by [SmsProcessingService] to display a
 * localized category label in notifications even when Flutter is closed.
 */
object SmsCategoryHelper {
    const val NATIVE_PREFS_NAME = "sms_manager_native_prefs"
    const val KEY_APP_LANGUAGE = "language"
    const val KEY_CUSTOM_RULES_JSON = "custom_rules_json"
    const val KEY_NOTIFICATIONS_ENABLED = "notifications_enabled"

    data class CategoryBadge(
        val id: String,
        val notificationTitle: String,
        val contactName: String? = null,
    )

    fun areNotificationsEnabled(context: Context): Boolean {
        val prefs = context.getSharedPreferences(NATIVE_PREFS_NAME, Context.MODE_PRIVATE)
        return prefs.getBoolean(KEY_NOTIFICATIONS_ENABLED, false)
    }

    fun isEnglish(context: Context): Boolean {
        val prefs = context.getSharedPreferences(NATIVE_PREFS_NAME, Context.MODE_PRIVATE)
        return prefs.getString(KEY_APP_LANGUAGE, "fa") == "en"
    }

    fun toPersianDigits(input: String): String {
        val sb = StringBuilder(input.length)
        for (ch in input) {
            if (ch in '0'..'9') {
                sb.append(('۰'.code + (ch.code - '0'.code)).toChar())
            } else {
                sb.append(ch)
            }
        }
        return sb.toString()
    }

    private fun localizedTitle(isEn: Boolean, fa: String, en: String): String =
        if (isEn) en else fa

    fun classify(context: Context, address: String, body: String): CategoryBadge {
        val isEn = isEnglish(context)
        val contactName = lookupContactName(context, address)
        val isContact = contactName != null

        val customCategory = matchCustomRule(context, address, body, isContact)
        if (customCategory != null) {
            return CategoryBadge(
                id = customCategory,
                notificationTitle = badgeTitleForCategory(isEn, customCategory),
                contactName = contactName,
            )
        }

        if (contactName != null) {
            return CategoryBadge(
                id = "contacts",
                notificationTitle = localizedTitle(isEn, "👤 پیام از مخاطب", "👤 Contact Message"),
                contactName = contactName,
            )
        }

        val compactText = normalizeForRule(body)
        val spacedText = normalizeText(body)
        val addr = normalizeText(address)

        if (matchesAny(compactText, spacedText, otpPhrases) || otpRegex.containsMatchIn(compactText)) {
            return CategoryBadge("otp", localizedTitle(isEn, "🔑 کد تأیید", "🔑 Verification Code"))
        }

        if (hasStrongPhishingSignal(compactText)) {
            return CategoryBadge("suspicious", localizedTitle(isEn, "⚠️ پیام مشکوک", "⚠️ Suspicious SMS"))
        }

        if (matchesBank(compactText, spacedText, addr)) {
            return CategoryBadge("bank", localizedTitle(isEn, "🏦 پیام بانکی", "🏦 Bank Message"))
        }

        if (matchesBill(compactText, spacedText)) {
            return CategoryBadge("bill", localizedTitle(isEn, "🧾 قبوض و پرداخت", "🧾 Bill & Payment"))
        }

        if (!hasCarrierWalletSignal(compactText, spacedText, addr) &&
            matchesGovernment(compactText, addr)
        ) {
            return CategoryBadge("government", localizedTitle(isEn, "🏛️ خدمات دولتی", "🏛️ Gov Services"))
        }

        if (matchesOperator(compactText, spacedText, addr)) {
            return CategoryBadge("operator", localizedTitle(isEn, "📶 اپراتور", "📶 Telecom Operator"))
        }

        if (matchesAny(compactText, spacedText, orderPhrases) || matchesAny(addr, addr, orderSenders)) {
            return CategoryBadge("order", localizedTitle(isEn, "📦 سفارش و مرسوله", "📦 Order & Delivery"))
        }

        if (matchesAny(compactText, spacedText, travelPhrases) || matchesAny(addr, addr, travelSenders)) {
            return CategoryBadge("travel", localizedTitle(isEn, "✈️ سفر و رزرو", "✈️ Travel & Booking"))
        }

        if (matchesDiscount(compactText, spacedText)) {
            return CategoryBadge("discount", localizedTitle(isEn, "🏷️ تخفیف‌ها", "🏷️ Discount Offer"))
        }

        if (matchesAny(compactText, spacedText, suspiciousPhrases) || suspiciousLinkRegex.containsMatchIn(compactText)) {
            return CategoryBadge("suspicious", localizedTitle(isEn, "⚠️ پیام مشکوک", "⚠️ Suspicious SMS"))
        }

        if (matchesPromo(compactText, spacedText, addr)) {
            return CategoryBadge("promo", localizedTitle(isEn, "📢 تبلیغاتی", "📢 Promotional"))
        }

        return CategoryBadge("unknown", localizedTitle(isEn, "💬 پیامک جدید", "💬 New SMS"))
    }

    private fun matchCustomRule(
        context: Context,
        address: String,
        body: String,
        isContact: Boolean,
    ): String? {
        val prefs = context.getSharedPreferences(NATIVE_PREFS_NAME, Context.MODE_PRIVATE)
        val rawJson = prefs.getString(KEY_CUSTOM_RULES_JSON, null) ?: return null
        if (rawJson.isBlank()) return null

        val rules = try {
            JSONArray(rawJson)
        } catch (_: Exception) {
            return null
        }

        val normalizedBody = normalizeForRule(body)
        for (i in 0 until rules.length()) {
            val obj = rules.optJSONObject(i) ?: continue
            if (!obj.optBoolean("isEnabled", true)) continue
            val applyToContacts = obj.optBoolean("applyToContacts", false)
            if (isContact && !applyToContacts) continue

            val target = obj.optString("targetCategoryId", "")
            if (!allowedTargetCategories.contains(target)) continue

            val mode = obj.optString("matchMode", "senderOnly")
            val senderPattern = obj.optString("senderPattern", "")
            val keywordsArr = obj.optJSONArray("keywords")

            val senderOk = matchesRuleSender(address, senderPattern)
            val keywordOk = matchesAnyRuleKeyword(normalizedBody, keywordsArr)

            val matched = when (mode) {
                "senderOnly" -> senderOk
                "keywordOnly" -> keywordOk
                "senderAndKeyword" -> senderOk && keywordOk
                else -> false
            }
            if (matched) return target
        }
        return null
    }

    private fun normalizePhoneForRule(raw: String): String {
        var s = normalizeDigitsOnly(raw).replace(Regex("[\\s\\-().\\u200B-\\u200F\\u202A-\\u202E\\u2066-\\u2069\\uFEFF]"), "")
        if (s.isEmpty() || s == "+98" || s == "0098") return ""
        when {
            s.startsWith("+98") -> {
                val rest = s.substring(3)
                s = when {
                    rest.startsWith("09") && rest.length == 11 -> rest
                    rest.startsWith("9") && rest.length == 10 -> "0$rest"
                    rest.isNotEmpty() -> rest
                    else -> return ""
                }
            }
            s.startsWith("0098") -> {
                val rest = s.substring(4)
                s = when {
                    rest.startsWith("09") && rest.length == 11 -> rest
                    rest.startsWith("9") && rest.length == 10 -> "0$rest"
                    rest.isNotEmpty() -> rest
                    else -> return ""
                }
            }
            s.startsWith("98") && s.length == 12 && s[2] == '9' -> s = "0" + s.substring(2)
            s.length == 10 && Regex("^9\\d{9}$").matches(s) -> s = "0$s"
        }
        return s
    }

    private fun normalizeDigitsOnly(input: String): String {
        val sb = StringBuilder(input.length)
        for (ch in input) {
            when (ch) {
                in '۰'..'۹' -> sb.append(('0'.code + (ch.code - '۰'.code)).toChar())
                in '٠'..'٩' -> sb.append(('0'.code + (ch.code - '٠'.code)).toChar())
                else -> sb.append(ch)
            }
        }
        return sb.toString()
    }

    private fun normalizeForRule(input: String): String {
        val sb = StringBuilder(input.length)
        for (ch in input) {
            when (ch) {
                'ي', 'ى', 'ئ' -> sb.append('ی')
                'ك' -> sb.append('ک')
                'ؤ' -> sb.append('و')
                'ة', 'ۀ' -> sb.append('ه')
                'آ', 'أ', 'إ', 'ٱ' -> sb.append('ا')
                in '۰'..'۹' -> sb.append(('0'.code + (ch.code - '۰'.code)).toChar())
                in '٠'..'٩' -> sb.append(('0'.code + (ch.code - '٠'.code)).toChar())
                '\u066C' -> sb.append(',')
                '\u066B' -> sb.append('.')
                in '\u064B'..'\u065F', '\u0640', '\u0670',
                '\u200B', '\u200C', '\u200E', '\u200F', '\uFEFF',
                in '\u202A'..'\u202E', in '\u2066'..'\u2069' -> Unit
                else -> sb.append(ch.lowercaseChar())
            }
        }
        return sb.toString().replace(Regex("\\s+"), " ").trim()
    }

    private fun matchesRuleSender(rawAddress: String, rawPattern: String): Boolean {
        val trimmedPattern = rawPattern.trim()
        if (trimmedPattern.isEmpty()) return false

        val normalizedPattern = normalizeForRule(trimmedPattern)
        val phonePattern = normalizePhoneForRule(trimmedPattern)
        val cleanAddr = normalizeForRule(rawAddress)
        val cleanPhoneAddr = normalizePhoneForRule(rawAddress)

        if (normalizedPattern.isEmpty() || phonePattern.isEmpty() || phonePattern == "0" ||
            (cleanAddr.isEmpty() && cleanPhoneAddr.isEmpty())
        ) {
            return false
        }

        val mobileRegex = Regex("^09\\d{9}$")
        if (mobileRegex.matches(phonePattern) || mobileRegex.matches(cleanPhoneAddr)) {
            return cleanPhoneAddr == phonePattern || cleanAddr == phonePattern
        }

        if (cleanAddr == normalizedPattern || (phonePattern.isNotEmpty() && cleanPhoneAddr == phonePattern)) {
            return true
        }
        return cleanAddr.contains(normalizedPattern) ||
            (phonePattern.isNotEmpty() && cleanPhoneAddr.contains(phonePattern))
    }

    private fun matchesAnyRuleKeyword(normalizedBody: String, keywordsArr: JSONArray?): Boolean {
        if (keywordsArr == null || keywordsArr.length() == 0 || normalizedBody.isEmpty()) return false
        for (i in 0 until keywordsArr.length()) {
            val kw = normalizeForRule(keywordsArr.optString(i, ""))
            if (kw.isNotEmpty() && normalizedBody.contains(kw)) return true
        }
        return false
    }

    private fun badgeTitleForCategory(isEn: Boolean, categoryId: String): String {
        return when (categoryId) {
            "contacts" -> localizedTitle(isEn, "👤 پیام از مخاطب", "👤 Contact Message")
            "otp" -> localizedTitle(isEn, "🔑 کد تأیید", "🔑 Verification Code")
            "bank" -> localizedTitle(isEn, "🏦 پیام بانکی", "🏦 Bank Message")
            "bill" -> localizedTitle(isEn, "🧾 قبوض و پرداخت", "🧾 Bill & Payment")
            "government" -> localizedTitle(isEn, "🏛️ خدمات دولتی", "🏛️ Gov Services")
            "operator" -> localizedTitle(isEn, "📶 اپراتور", "📶 Telecom Operator")
            "order" -> localizedTitle(isEn, "📦 سفارش و مرسوله", "📦 Order & Delivery")
            "travel" -> localizedTitle(isEn, "✈️ سفر و رزرو", "✈️ Travel & Booking")
            "discount" -> localizedTitle(isEn, "🏷️ تخفیف‌ها", "🏷️ Discount Offer")
            "suspicious" -> localizedTitle(isEn, "⚠️ پیام مشکوک", "⚠️ Suspicious SMS")
            "promo" -> localizedTitle(isEn, "📢 تبلیغاتی", "📢 Promotional")
            else -> localizedTitle(isEn, "💬 پیامک جدید", "💬 New SMS")
        }
    }

    private fun lookupContactName(context: Context, address: String): String? {
        if (address.isBlank()) return null
        val hasPermission = ContextCompat.checkSelfPermission(
            context,
            Manifest.permission.READ_CONTACTS,
        ) == PackageManager.PERMISSION_GRANTED
        if (!hasPermission) return null

        return try {
            val uri = Uri.withAppendedPath(
                ContactsContract.PhoneLookup.CONTENT_FILTER_URI,
                Uri.encode(address),
            )
            context.contentResolver.query(
                uri,
                arrayOf(ContactsContract.PhoneLookup.DISPLAY_NAME),
                null,
                null,
                null,
            )?.use { cursor ->
                if (cursor.moveToFirst()) {
                    cursor.getString(0)?.takeIf { it.isNotBlank() }
                } else {
                    null
                }
            }
        } catch (_: Exception) {
            null
        }
    }

    private fun normalizeText(input: String): String {
        val sb = StringBuilder(input.length)
        for (ch in input) {
            when (ch) {
                'ي', 'ى', 'ئ' -> sb.append('ی')
                'ك' -> sb.append('ک')
                'ؤ' -> sb.append('و')
                'ة', 'ۀ' -> sb.append('ه')
                'آ', 'أ', 'إ', 'ٱ' -> sb.append('ا')
                in '۰'..'۹' -> sb.append(('0'.code + (ch.code - '۰'.code)).toChar())
                in '٠'..'٩' -> sb.append(('0'.code + (ch.code - '٠'.code)).toChar())
                '\u066C' -> sb.append(',')
                '\u066B' -> sb.append('.')
                in '\u064B'..'\u065F', '\u0640', '\u0670',
                '\u200B', '\u200E', '\u200F', '\uFEFF',
                in '\u202A'..'\u202E', in '\u2066'..'\u2069' -> Unit
                '\u200C' -> sb.append(' ')
                else -> sb.append(ch.lowercaseChar())
            }
        }
        return sb.toString().replace(Regex("\\s+"), " ").trim()
    }

    private fun containsWord(text: String, word: String): Boolean {
        val boundary = "[\\u0621-\\u064A\\u067E\\u0686\\u0698\\u06AF\\u06A9\\u06CCa-z0-9]"
        val pattern = Regex("(?<!$boundary)${Regex.escape(word)}(?!$boundary)")
        return pattern.containsMatchIn(text)
    }

    private fun matchesAny(compactText: String, spacedText: String, phrases: List<String>): Boolean {
        return phrases.any { compactText.contains(it) || spacedText.contains(it) }
    }

    private fun matchesAnyWord(compactText: String, spacedText: String, words: List<String>): Boolean {
        return words.any { containsWord(compactText, it) || containsWord(spacedText, it) }
    }

    private fun hasStrongPhishingSignal(text: String): Boolean {
        if (strongPhishingPhrases.any { text.contains(it) }) return true
        if (suspiciousLinkRegex.containsMatchIn(text)) {
            return urgencyWords.any { text.contains(it) }
        }
        return false
    }

    private fun hasPromoOptOut(compactText: String, spacedText: String): Boolean {
        return matchesAny(compactText, spacedText, promoOptOuts) ||
            promoOptOutRegex.containsMatchIn(compactText) ||
            promoOptOutRegex.containsMatchIn(spacedText)
    }

    private fun hasInstallmentAd(compactText: String, spacedText: String): Boolean {
        return matchesAny(compactText, spacedText, bnplInstallmentPhrases) ||
            installmentCountRegex.containsMatchIn(compactText) ||
            installmentCountRegex.containsMatchIn(spacedText)
    }

    private fun hasCarrierWalletSignal(compactText: String, spacedText: String, addr: String): Boolean {
        if (matchesAny(compactText, spacedText, listOf("جیب جت", "جیبجت", "id=bnpl", "بسته اینترنتی"))) {
            return true
        }
        val hasOperatorBrand = matchesAny(compactText, spacedText, carrierBrands) ||
            operatorSenders.any { addr == it || addr.startsWith("$it ") }
        if (!hasOperatorBrand) return false
        return matchesAny(compactText, spacedText, carrierWalletTerms) ||
            carrierPackageRegex.containsMatchIn(compactText) ||
            carrierPackageRegex.containsMatchIn(spacedText)
    }

    private fun hasNonBankWalletOrBnplSignal(compactText: String, spacedText: String): Boolean {
        return matchesAny(compactText, spacedText, nonBankWalletOrBnplPhrases) ||
            matchesAnyWord(compactText, spacedText, nonBankWalletWordPhrases)
    }

    private fun hasThirdPartyReceiptSignal(compactText: String, spacedText: String): Boolean {
        return matchesAny(compactText, spacedText, thirdPartyReceiptPhrases)
    }

    private fun matchCardBin(text: String): Boolean {
        for (match in panCandidateRegex.findAll(text)) {
            val leadingDigits = match.groupValues[1]
                .replace(Regex("[-\\s]"), "")
                .split(Regex("[*xX]"))
                .firstOrNull()
                .orEmpty()
            if (leadingDigits.length < 6) continue
            if (bankBinPrefixes.any { leadingDigits.startsWith(it) }) return true
        }
        return false
    }

    private fun hasCardSignal(compactText: String, spacedText: String): Boolean {
        val safeCompact = ussdCodeRegex.replace(compactText, " ")
        val safeSpaced = ussdCodeRegex.replace(spacedText, " ")
        return cardTailRegex.containsMatchIn(safeCompact) ||
            cardKeywordRegex.containsMatchIn(safeCompact) ||
            cardKeywordRegex.containsMatchIn(safeSpaced)
    }

    private fun hasPositiveAmountSignal(compactText: String, spacedText: String): Boolean {
        return amountRegex.findAll(compactText).any { parsePositiveAmountDigits(it) != null } ||
            amountRegex.findAll(spacedText).any { parsePositiveAmountDigits(it) != null }
    }

    private fun parsePositiveAmountDigits(match: MatchResult): Long? {
        val raw = match.groupValues.getOrElse(2) { "" }.replace(Regex("[,./]+$"), "")
        val cleaned = raw.replace(Regex("[,./]"), "")
        val amount = cleaned.toLongOrNull() ?: return null
        return if (amount > 0L) amount else null
    }

    private fun hasKnownBank(compactText: String, spacedText: String, addr: String): Boolean {
        if (matchesAny(compactText, spacedText, bankNamePhrases)) return true
        if (matchCardBin(spacedText) || matchCardBin(compactText)) return true
        if (bankSenderTokens.any { addr.contains(it) }) return true
        return bankSenderWordTokens.any {
            containsWord(addr, it) || addr.contains("bank$it") || addr.contains("${it}bank")
        }
    }

    private fun matchesDiscount(compactText: String, spacedText: String): Boolean {
        if (matchesAny(compactText, spacedText, discountPhrases)) return true
        if (discountPercentRegex.containsMatchIn(compactText) ||
            discountPercentRegex.containsMatchIn(spacedText)) {
            return true
        }
        if (discountAmountPhraseRegex.containsMatchIn(compactText) ||
            discountAmountPhraseRegex.containsMatchIn(spacedText)) {
            return true
        }
        return (compactText.contains("تخفیف") || spacedText.contains("تخفیف")) &&
            (explicitPromoCodeRegex.containsMatchIn(compactText) ||
                explicitPromoCodeRegex.containsMatchIn(spacedText))
    }

    private fun matchesBank(compactText: String, spacedText: String, addr: String): Boolean {
        val isKnownBank = hasKnownBank(compactText, spacedText, addr)
        val hasCard = hasCardSignal(compactText, spacedText)
        val hasBalance = balanceRegex.containsMatchIn(compactText) ||
            balanceRegex.containsMatchIn(spacedText)
        val hasStrongBalance = strongBalanceCueRegex.containsMatchIn(compactText) ||
            strongBalanceCueRegex.containsMatchIn(spacedText)
        val hasStrongAccountBalance = strongAccountBalanceCueRegex.containsMatchIn(compactText) ||
            strongAccountBalanceCueRegex.containsMatchIn(spacedText)
        val hasAmount = hasPositiveAmountSignal(compactText, spacedText)
        val hasCorePhrase = matchesAny(compactText, spacedText, coreBankPhrases) ||
            matchesAnyWord(compactText, spacedText, bankWordPhrases)
        val hasLoanPhrase = matchesAnyWord(compactText, spacedText, bankLoanPhrases)
        val hasActionVerb = matchesAny(compactText, spacedText, bankActionVerbs) ||
            matchesAnyWord(compactText, spacedText, bankWordPhrases)
        val hasBankSpecificAction = matchesAny(compactText, spacedText, bankSpecificActionVerbs) ||
            matchesAnyWord(compactText, spacedText, bankWordPhrases)

        if (!hasCard && !hasStrongAccountBalance &&
            (missedCallRegex.containsMatchIn(compactText) ||
                missedCallRegex.containsMatchIn(spacedText))
        ) {
            return false
        }

        if (!hasCard && !hasStrongAccountBalance &&
            (hasCarrierWalletSignal(compactText, spacedText, addr) ||
                hasThirdPartyReceiptSignal(compactText, spacedText) ||
                hasNonBankWalletOrBnplSignal(compactText, spacedText))
        ) {
            return false
        }

        val hasPromoOptOut = hasPromoOptOut(compactText, spacedText)
        val hasRealTxEvidence = hasAmount || hasStrongBalance || hasCard
        if (hasPromoOptOut) {
            if (!hasRealTxEvidence) return false
            val strongBankOptOutOverride = hasCard ||
                (isKnownBank && ((hasAmount && hasActionVerb) || hasStrongAccountBalance))
            if (!strongBankOptOutOverride) return false
        }

        if (!hasCard && !hasStrongAccountBalance &&
            matchesAny(compactText, spacedText, bankMarketingPhrases)
        ) {
            return false
        }

        if (isKnownBank) {
            return hasCorePhrase || hasLoanPhrase || hasBalance || hasCard || hasAmount
        }

        val hasCommercialConflict = hasInstallmentAd(compactText, spacedText) ||
            matchesDiscount(compactText, spacedText) ||
            matchesAny(compactText, spacedText, nonBankShopPhrases)
        if (hasCommercialConflict && !hasCard && !hasStrongAccountBalance) {
            return false
        }

        val actionPlusAmount = (hasBankSpecificAction && hasAmount) ||
            unitlessBankActionRegex.containsMatchIn(compactText) ||
            unitlessBankActionRegex.containsMatchIn(spacedText)
        val cardPlusEvidence = hasCard && (hasAmount || hasBalance || hasActionVerb || hasCorePhrase)
        val coreOrLoanPlusMoney = (hasCorePhrase || hasLoanPhrase) && (hasAmount || hasBalance)
        return actionPlusAmount || hasStrongAccountBalance || cardPlusEvidence || coreOrLoanPlusMoney
    }

    private fun matchesBill(compactText: String, spacedText: String): Boolean {
        val hasBillId = matchesAny(compactText, spacedText, listOf("شناسه قبض", "شناسه پرداخت"))
        if (!hasBillId &&
            (hasPromoOptOut(compactText, spacedText) ||
                matchesDiscount(compactText, spacedText) ||
                hasInstallmentAd(compactText, spacedText))
        ) {
            return false
        }
        return matchesAny(compactText, spacedText, billPhrases)
    }

    private fun matchesGovernment(text: String, addr: String): Boolean {
        if (govPhrases.any { text.contains(it) }) return true
        if (containsWord(text, "ثنا")) return true
        if (govSenders.any { containsWord(addr, it) }) return true
        return govShortCodes.any { addr == it }
    }

    private fun matchesOperator(compactText: String, spacedText: String, addr: String): Boolean {
        if (matchesAny(compactText, spacedText, operatorPhrases) ||
            missedCallRegex.containsMatchIn(compactText) ||
            missedCallRegex.containsMatchIn(spacedText)
        ) {
            return true
        }
        return operatorSenders.any { addr == it || addr.startsWith("$it ") }
    }

    private fun matchesPromo(compactText: String, spacedText: String, addr: String): Boolean {
        if (hasPromoOptOut(compactText, spacedText) ||
            matchesAny(compactText, spacedText, promoPhrases)) {
            return true
        }
        if (addr.length <= 8 && addr.all { it.isDigit() } && !govShortCodes.contains(addr)) {
            return compactText.contains("خرید") || compactText.contains("فروش") || compactText.contains("محصول")
        }
        return false
    }

    private val otpRegex = Regex("(?:code|کد|رمز)\\s*[:=]?\\s*\\d{4,8}", RegexOption.IGNORE_CASE)
    private val ussdCodeRegex = Regex("\\*\\d[\\d*]*#")
    private val cardTailRegex = Regex("\\*{1,4}\\d{4}(?![\\d#])")
    private val promoOptOutRegex = Regex("لغو\\s*[:=]?\\s*11")
    private val carrierPackageRegex = Regex("بسته\\s+(?:\\S+\\s+){0,3}(?:اینترنت|مکالمه)")
    private val allowedTargetCategories = setOf(
        "contacts", "unknown", "bank", "otp", "promo", "discount",
        "order", "bill", "travel", "government", "operator", "suspicious",
    )

    private val unitlessBankActionRegex = Regex(
        "(?:واریز|واريز|(?<!قابل\\s)برداشت|انتقال(?:\\s*وجه|\\s*به)?|سود(?:\\s+سهام(?:\\s+عدالت)?|\\s+سپرده)|variz|bardasht|deposit|withdraw)\\s*[:=\\-]?\\s*[+-]?\\s*(\\d{1,3}(?:,\\d{3})+|\\d{4,12})\\s*[+-]?(?![0-9,:/]|\\-\\d{1,2}:\\d{2})",
        RegexOption.IGNORE_CASE,
    )
    private val cardKeywordRegex = Regex(
        "(?:\\b\\d{4,6}[-\\s*]*(?:\\*{2,6}|x{2,6})(?:[-\\s*]*(?:\\*{2,6}|x{2,6}))?[-\\s*]*(\\d{4})\\b|(?:کارت|حساب)\\s*[:=]?\\s*\\*?(\\d{4})\\*?(?!\\d|[-\\s*]*[*x]{2,}|\\s*(?:ریال|ريال|تومان|تومن)))",
        RegexOption.IGNORE_CASE,
    )
    private val amountRegex = Regex(
        "(?:مبلغ|مقدار|مبلغ:?)?\\s*([+-]?)\\s*([0-9][0-9,.]*(?:/\\d{3})*)\\s*([+-]?)\\s*(?:ریال|ريال|تومان|تومن|rials?|tomans?)",
        RegexOption.IGNORE_CASE,
    )
    private val balanceRegex = Regex(
        "(?:مانده(?:\\s+(?:حساب|قابل\\s+برداشت|فعلی|قبلی|جدید|کل)){0,2}|موجودی(?:\\s+(?:حساب|کارت|قابل\\s+برداشت|فعلی|قبلی|کل)){0,2}|balance(?:\\s+available)?|available\\s+balance|bal)\\s*[:=\\-]?\\s*([0-9][0-9,.]*(?:/\\d{3})*)(?:\\s*(ریال|ريال|تومان|تومن|rials?|tomans?))?",
        RegexOption.IGNORE_CASE,
    )
    private val strongBalanceCueRegex = Regex(
        "(?:(?:مانده(?:\\s+(?:حساب|قابل\\s+برداشت|فعلی|قبلی|جدید|کل)){0,2}|موجودی\\s+(?:حساب|کارت|قابل\\s+برداشت|فعلی|قبلی|کل)|balance(?:\\s+available)?|available\\s+balance|bal)\\s*[:=\\-]?\\s*[0-9][0-9,./]*|موجودی\\s*[:=\\-]?\\s*[0-9][0-9,./]*\\s*(?:ریال|ريال|تومان|تومن|rials?|tomans?))",
        RegexOption.IGNORE_CASE,
    )
    private val strongAccountBalanceCueRegex = Regex(
        "(?:مانده(?:\\s+(?:حساب|قابل\\s+برداشت|فعلی|قبلی|جدید|کل)){0,2}|موجودی\\s+(?:حساب|کارت|قابل\\s+برداشت|فعلی|قبلی|کل)|balance(?:\\s+available)?|available\\s+balance|bal)\\s*[:=\\-]?\\s*[0-9][0-9,./]*",
        RegexOption.IGNORE_CASE,
    )
    private val missedCallRegex = Regex(
        "(?:تعداد\\s+\\d+\\s+تماس|تماس\\s+از\\s+دست\\s+رفته|تماس\\s+بی\\s*پاسخ|missed\\s+call)",
        RegexOption.IGNORE_CASE,
    )
    private val panCandidateRegex = Regex(
        "\\b(\\d{4}[-\\s]\\d{2}[*\\dxX]{2}[-\\s*]*[*\\dxX]{4}[-\\s*]*\\d{4}|\\d{6,8}[-\\s*]*[*xX]{2,8}[-\\s*]*\\d{4}|\\d{16})\\b",
        RegexOption.IGNORE_CASE,
    )
    private val bankBinPrefixes = listOf(
        "62198619", "621986", "603799", "610433", "991975", "603769",
        "627353", "585983", "589210", "627381", "636949", "606373",
        "502229", "639347", "628023", "603770", "639217", "589463",
        "622106", "639194", "627884", "627412", "502806", "504706",
        "636214", "502938", "639607", "504172", "627488", "502910",
        "639346", "505416", "505785", "627760", "502908", "585947",
        "627961",
    )
    private val installmentCountRegex = Regex("\\d+\\s*قسطه?")
    private val discountPercentRegex = Regex(
        "(?:\\d{1,3}\\s*[%٪]\\s*(?:off|تخفیف)|[%٪]\\s*\\d{1,3}\\s*(?:off|تخفیف)|(?:off|تخفیف)\\s*[:=]?\\s*\\d{1,3}\\s*[%٪])",
        RegexOption.IGNORE_CASE,
    )
    private val discountAmountPhraseRegex = Regex(
        "(?:\\d+\\s*(?:هزار|میلیون)\\s*(?:تومان|تومن|تومانی|تومنی|ریال|ریالی)\\s*(?:تخفیف|هدیه)|تخفیف\\s+\\d+\\s*(?:هزار|میلیون)\\s*(?:تومان|تومن|تومانی|تومنی|ریال|ریالی))",
    )
    private val explicitPromoCodeRegex = Regex(
        "(?:کد|code)\\s*[:=]\\s*[a-z0-9][a-z0-9_-]{2,}",
        RegexOption.IGNORE_CASE,
    )
    private val suspiciousLinkRegex = Regex(
        "https?://(?:bit\\.ly|goo\\.gl|t\\.co|is\\.gd|rb\\.gy|tinyurl\\.com|v\\.gd|ow\\.ly)/\\S+",
        RegexOption.IGNORE_CASE,
    )

    private val otpPhrases = listOf(
        "رمز یکبار", "رمز پویا", "کد تایید", "کد تائید", "کد فعالسازی",
        "کد فعال سازی", "کد احراز", "کد ورود", "کد تغییر", "کد بازیابی",
        "کد عملیات", "رمز دوم", "رمز عملیات", "verification code",
        "your code is", "your code:", "otp", "one-time", "one time password",
        "login code", "security code", "verify code", "confirmation code",
        "activation code", "auth code",
    )

    private val coreBankPhrases = listOf(
        "واریز", "واريز", "برداشت", "مانده حساب", "مانده قابل برداشت",
        "مانده:", "موجودی حساب", "موجودی کارت", "کارت بانک", "حساب بانک",
        "تراکنش", "انتقال وجه", "انتقال کارت", "کارت به کارت", "ساتنا",
        "سود سپرده", "صورتحساب بانک", "کسر از حساب",
    )

    private val bankActionVerbs = listOf(
        "واریز", "واريز", "برداشت", "خرید", "خريد", "انتقال", "کسر",
        "بدهکار", "بستانکار", "سود سپرده", "کارت به کارت", "ساتنا",
        "variz", "bardasht", "deposit", "withdraw", "credit", "debit", "purchase",
    )

    private val bankSpecificActionVerbs = listOf(
        "واریز", "واريز", "برداشت", "انتقال", "سود سپرده",
        "کارت به کارت", "ساتنا", "variz", "bardasht", "deposit", "withdraw",
    )

    private val nonBankWalletOrBnplPhrases = listOf(
        "دیجی پی", "دیجیپی", "اسنپ پی", "اسنپپی", "ازکی وام",
        "اسنپ بیمه", "اسنپبیمه", "کیف پول", "جیب جت", "جیبجت",
        "زرین پال", "زرینپال", "زیبال", "وندار", "ون دار", "وندی",
        "پی پینگ", "لندو", "بیمیتو", "بیمه بازار", "بیمه دات کام",
        "تپسی دکتر", "دیجی کالا", "دیجیکالا", "سوپرمارکت فوری",
        "dgka.me", "dgpay.ir", "l.snpy.ir", "topickshop",
        "my.irancell.ir", "irancell.ir", "id=bnpl", "بن خرید", "بسته اینترنتی",
    )

    private val nonBankWalletWordPhrases = listOf("تارا", "ازکی")

    private val thirdPartyReceiptPhrases = listOf(
        "با تشکر از پرداخت شما", "هزینه تراکنش با احتساب",
        "مالیات بر ارزش افزوده", "درگاه پرداخت", "شماره پیگیری بانکی",
        "سرویس اعتباری", "تسویه کنید",
    )

    private val bankWordPhrases = listOf("پایا", "شبا")

    private val bankLoanPhrases = listOf(
        "سررسید قسط", "کسر قسط", "قسط تسهیلات", "قسط وام",
        "پرداخت قسط", "اقساط تسهیلات", "اقساط وام",
    )

    private val promoOptOuts = listOf(
        "لغو11", "لغو 11", "لغو ارسال", "عدم دریافت", "unsubscribe", "unsub",
    )

    private val bnplInstallmentPhrases = listOf("قسطی", "قسطه", "اقساطی")

    private val carrierBrands = listOf(
        "ایرانسل", "ایرانسل من", "irancell", "my.irancell.ir", "irancell.ir",
        "همراه اول", "mci.ir", "رایتل", "rightel.ir", "شاتل موبایل",
    )

    private val carrierWalletTerms = listOf(
        "جیب جت", "جیبجت", "بسته اینترنت", "بسته مکالمه",
        "ترافیک اینترنت", "حجم رایگان", "حجم باقیمانده", "درخواست اعتبار", "شارژ",
        "اینترنت رایگان", "گیگ اینترنت", "گیگابایت", "مگابایت",
    )

    private val bankMarketingPhrases = listOf("قرعه کشی", "نصب اپلیکیشن", "جشنواره", "جایزه")

    private val nonBankShopPhrases = listOf(
        "کد رهگیری", "کد پیگیری", "مرسوله", "بسته پستی", "تیپاکس",
    )

    private val bankSenderTokens = listOf(
        "blubank", "blu-bank", "wepod", "bankino", "mellat", "bankmellat",
        "mellatbank", "mellibank", "bankmelli", "saderat", "banksaderat",
        "saman", "banksaman", "sb24", "pasargad", "bankpasargad", "tejarat",
        "banktejarat", "sepah", "banksepah", "maskan", "bankmaskan",
        "keshavarzi", "bki", "refah", "bankrefah", "parsian", "eghtesad",
        "enbank", "shahrbank", "bankshahr", "ayandeh", "ba24", "daybank",
        "bankdey", "sarmayeh", "sarmaye", "resalat", "rqbank", "mehriran",
        "qmb", "karafarin", "sinabank", "banksina", "gardeshgari",
        "tourismbank", "iranzamin", "iran zamin", "izbank", "postbank",
        "ttbank", "middleeastbank", "mebank",
    )

    private val bankSenderWordTokens = listOf(
        "blu", "bmi", "melli", "bsi", "bpi", "pec", "shahr", "dey",
        "mehr", "sina", "sanat", "bim", "ansar", "hekmat",
    )

    private val bankNamePhrases = listOf(
        "بلوبانک", "بلو بانک", "بلوجونیور", "بلو جونیور", "ویپاد", "وی پاد", "بانکینو",
        "بانک ملی", "همراه بانک ملی", "حساب ملی", "کارت ملی", "موبایل بانک ملی",
        "بانک ملت", "بهپرداخت ملت", "همراه بانک ملت", "حساب ملت", "موبایل بانک ملت",
        "بانک صادرات", "همراه بانک صادرات", "حساب صادرات",
        "بانک تجارت", "همراه بانک تجارت", "حساب تجارت",
        "بانک سپه", "همراه بانک سپه", "حساب سپه",
        "بانک مسکن", "همراه بانک مسکن", "حساب مسکن",
        "بانک کشاورزی", "همراه بانک کشاورزی", "حساب کشاورزی", "bki.ir", "bki. ir",
        "بانک رفاه", "همراه بانک رفاه", "حساب رفاه",
        "بانک پاسارگاد", "همراه بانک پاسارگاد", "حساب پاسارگاد",
        "بانک پارسیان", "همراه بانک پارسیان", "حساب پارسیان",
        "اقتصاد نوین", "بانک اقتصاد",
        "بانک شهر", "همراه بانک شهر", "حساب شهر",
        "بانک اینده", "همراه بانک اینده",
        "بانک دی", "همراه بانک دی",
        "بانک سامان", "سامان بانک", "همراه بانک سامان", "حساب سامان",
        "بانک سرمایه", "بانک انصار", "بانک ایران زمین", "ایران زمین",
        "بانک کارافرین", "بانک سینا", "بانک حکمت", "بانک رسالت",
        "قرض الحسنه رسالت", "بانک مهر ایران", "قرض الحسنه مهر", "بانک مهر",
        "بانک گردشگری", "بانک صنعت", "پست بانک", "توسعه تعاون",
        "بانک خاورمیانه",
    )

    private val billPhrases = listOf(
        "قبض", "اببها", "برقبها", "گازبها", "تلفن ثابت", "عوارض",
        "شناسه قبض", "شناسه پرداخت", "بدهی قبض", "مبلغ قبض", "قبوض",
        "صورتحساب برق", "صورتحساب اب", "صورتحساب گاز", "صورتحساب تلفن",
        "خلافی خودرو", "عوارض خودرو", "بیمه شخص ثالث", "جریمه",
    )

    private val govPhrases = listOf(
        "سامانه ثنا", "قوه قضاییه", "قوه قضائیه", "ابلاغیه", "سازمان ثبت",
        "ثبت احوال", "اداره مالیات", "سازمان مالیاتی", "مالیات بر ارزش",
        "بیمه تامین", "تامین اجتماعی", "سازمان بهزیستی", "سجام", "کد بورسی",
        "نیروی انتظامی", "پلیس فتا", "ناجا", "سازمان سنجش", "وزارت",
        "فرمانداری", "استانداری", "شهرداری", "دادگاه", "دادسرا",
        "پزشکی قانونی", "سازمان بورس", "بانک مرکزی", "سازمان امور",
    )

    private val govSenders = listOf(
        "adliran", "sana", "epolice", "dolat", "gov", "sanjesh", "shahrdari",
    )

    private val govShortCodes = listOf("141", "110", "112", "114", "115", "123", "125")

    private val operatorPhrases = listOf(
        "ایرانسل", "irancell.ir", "my.irancell.ir", "جیب جت", "جیبجت",
        "همراه اول", "رایتل", "شاتل موبایل", "بسته اینترنت",
        "بسته مکالمه", "ترافیک اینترنت", "حجم باقیمانده", "حجم رایگان",
        "شارژ", "اعتبار حساب", "اعتبار شما", "مگابایت", "گیگابایت",
        "مکالمه رایگان", "سرویس پیامکی", "سرویس ارزش", "خط اختصاصی", "مخابرات",
        "تماس از دست رفته", "تماس بی پاسخ", "missed call",
    )

    private val operatorSenders = listOf(
        "irancell", "mci", "mtn", "rightel", "shatel", "100", "1000", "2000",
    )

    private val orderPhrases = listOf(
        "سفارش", "مرسوله", "بسته پستی", "ارسال بسته", "تحویل بسته",
        "کد رهگیری", "کد پیگیری", "پست پیشتاز", "تیپاکس", "پست سفارشی",
        "مرجوعی", "بازگشت مرسوله", "tracking", "ارسال شد", "تحویل داده شد",
        "در حال ارسال", "در مسیر تحویل", "ارسال از انبار", "صندوق پستی",
    )

    private val orderSenders = listOf(
        "digikala", "snappfood", "tap30", "divar", "basalam",
        "torob", "emalls", "bamilo", "takhfifan", "netbarg",
        "snappbox", "snappexpress", "alopeyk", "miare", "post", "tipax",
    )

    private val travelPhrases = listOf(
        "پرواز", "بلیط هواپیما", "بلیط قطار", "بلیط اتوبوس", "رزرو هتل",
        "اقامتگاه", "فرودگاه", "ترمینال", "گیت پرواز", "بوردینگ",
        "boarding", "check-in", "چک-این", "ویزا", "پاسپورت", "گذرنامه",
    )

    private val travelSenders = listOf(
        "alibaba", "flytoday", "snapptrip", "trip.com", "jabama", "shab.ir",
        "hotelyar", "iran air", "mahan", "kish air", "aseman", "ata",
        "caspian", "meraj", "taban", "varesh", "zagros", "qeshm air",
        "safarme", "flightio", "ghasedak24", "charter", "safar724", "mrbilit",
    )

    private val discountPhrases = listOf(
        "کد تخفیف", "کوپن", "voucher", "coupon", "درصد تخفیف",
        "تخفیف ویژه", "بن تخفیف", "بن خرید", "اعتبار هدیه", "هدیه تخفیف",
    )

    private val strongPhishingPhrases = listOf(
        "برنده شدید", "برنده شده اید", "حساب شما مسدود", "برای جلوگیری از مسدود",
        "فیشینگ", "ارز دیجیتال رایگان", "سرمایهگذاری با سود", "سود تضمینی",
        "درامد میلیونی", "درامد روزانه", "کلیک کنید", "click here",
    )

    private val urgencyWords = listOf(
        "فوری", "urgent", "اکنون", "سریع", "همین الان", "مسدود", "ابلاغیه",
    )

    private val suspiciousPhrases = strongPhishingPhrases + listOf(
        "جایزه", "حساب مسدود", "بروزرسانی اطلاعات", "کسب درامد",
    )

    private val promoPhrases = listOf(
        "تبلیغ", "پیشنهاد ویژه", "فروش ویژه", "جشنواره", "حراج",
        "فروش فوقالعاده", "فروش فوق العاده", "عضویت", "معرفی محصول",
        "ارسال رایگان", "نصب اپلیکیشن", "دانلود", "ثبت نام رایگان",
        "لغو ارسال 11", "opt out", "opt-out", "بازاریابی",
        "همکاری در فروش", "نمایندگی",
    )
}
