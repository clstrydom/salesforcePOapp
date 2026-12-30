package com.clstrydom.poapp.ui

import android.text.format.DateUtils
import java.math.BigDecimal
import java.text.DecimalFormatSymbols
import java.text.NumberFormat
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import java.util.Currency
import java.util.Locale

object Fmt {
    /** The org's currency, from values/bootconfig.xml. */
    var currencyCode = "USD"

    fun money(value: BigDecimal?): String =
        NumberFormat.getCurrencyInstance().apply { currency = Currency.getInstance(currencyCode) }
            .format(value ?: BigDecimal.ZERO)

    fun number(value: BigDecimal?): String =
        NumberFormat.getNumberInstance().apply { maximumFractionDigits = 2 }.format(value ?: BigDecimal.ZERO)

    /** Salesforce Date ("2026-12-26") for display. */
    fun day(value: String?): String? = value?.let { v -> runCatching { day(LocalDate.parse(v)) }.getOrDefault(v) }

    fun day(date: LocalDate): String = date.format(DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM))

    /** Salesforce Datetime ("2026-12-06T02:24:33.000Z") for display in local time. */
    fun dateTime(value: String?): String? =
        value?.let { v -> runCatching { dateTime(Instant.parse(v).toEpochMilli()) }.getOrDefault(v) }

    fun dateTime(millis: Long): String =
        Instant.ofEpochMilli(millis).atZone(ZoneId.systemDefault())
            .format(DateTimeFormatter.ofLocalizedDateTime(FormatStyle.MEDIUM, FormatStyle.SHORT))

    /** "5 minutes ago", "Yesterday". */
    fun ago(millis: Long): String {
        val now = System.currentTimeMillis()
        if (now - millis < DateUtils.MINUTE_IN_MILLIS) return "just now"
        return DateUtils.getRelativeTimeSpanString(millis, now, DateUtils.MINUTE_IN_MILLIS).toString()
    }

    /**
     * Cleans up what's typed in a number box: digits and one decimal separator
     * (the user's own), at most two decimals. Many keyboards only offer a dot,
     * so in comma locales a dot counts as the comma.
     */
    fun cleanNumberInput(text: String, locale: Locale = Locale.getDefault()): String {
        val separator = DecimalFormatSymbols.getInstance(locale).decimalSeparator
        val normal = if (separator == ',') text.replace('.', ',') else text
        val whole = normal.substringBefore(separator).filter { it in '0'..'9' }.take(10)
        if (separator !in normal) return whole
        return whole + separator + normal.substringAfter(separator).filter { it in '0'..'9' }.take(2)
    }

    /** The value of a cleaned number box, or null while it holds no number. */
    fun parseNumber(text: String): BigDecimal? = text.replace(',', '.').toBigDecimalOrNull()

    /** A value as it would be typed into a number box. */
    fun numberInput(value: BigDecimal, locale: Locale = Locale.getDefault()): String =
        value.toPlainString().replace('.', DecimalFormatSymbols.getInstance(locale).decimalSeparator)
}
