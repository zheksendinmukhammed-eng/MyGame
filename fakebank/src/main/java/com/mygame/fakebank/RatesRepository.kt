package com.mygame.fakebank

import android.content.Context
import okhttp3.OkHttpClient
import okhttp3.Request
import org.json.JSONArray
import org.json.JSONObject
import org.xmlpull.v1.XmlPullParser
import org.xmlpull.v1.XmlPullParserFactory
import java.io.StringReader
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Locale
import java.util.concurrent.TimeUnit

data class Rate(
    val code: String,
    val name: String,
    val quant: Int,
    val value: Double,
    val change: Double,
    val date: String
)

object RatesRepository {

    private val client = OkHttpClient.Builder()
        .connectTimeout(15, TimeUnit.SECONDS)
        .readTimeout(25, TimeUnit.SECONDS)
        .build()

    private val priority = listOf(
        "USD", "EUR", "RUB", "GBP", "CNY", "TRY", "CHF", "JPY", "AED", "KRW", "GEL", "UAH"
    )

    private const val PREFS = "rates_cache"
    private const val KEY_RATES = "rates"
    private const val KEY_TIME = "fetched_at"

    fun fetch(date: Calendar = Calendar.getInstance()): List<Rate> {
        val fmt = SimpleDateFormat("dd.MM.yyyy", Locale.US)
        val url = "https://nationalbank.kz/rss/get_rates.cfm?fdate=${fmt.format(date.time)}"
        val body = client.newCall(Request.Builder().url(url).build()).execute().use { resp ->
            check(resp.isSuccessful) { "HTTP ${resp.code}" }
            resp.body?.string().orEmpty()
        }
        val rates = sortRates(parse(body))
        check(rates.isNotEmpty()) { "Пустой ответ" }
        return rates
    }

    fun parse(xml: String): List<Rate> {
        val parser = XmlPullParserFactory.newInstance().newPullParser()
        parser.setInput(StringReader(xml))
        val rates = mutableListOf<Rate>()
        var inItem = false
        var text = StringBuilder()
        var code = ""
        var name = ""
        var value = 0.0
        var quant = 1
        var change = 0.0
        var feedDate = ""
        while (parser.eventType != XmlPullParser.END_DOCUMENT) {
            when (parser.eventType) {
                XmlPullParser.START_TAG -> {
                    text = StringBuilder()
                    when (parser.name) {
                        "item" -> {
                            inItem = true
                            code = ""; name = ""; value = 0.0; quant = 1; change = 0.0
                        }
                        "rates" -> feedDate = parser.getAttributeValue(null, "date").orEmpty()
                    }
                }

                XmlPullParser.TEXT -> text.append(parser.text)

                XmlPullParser.END_TAG -> when (parser.name) {
                    "title" -> if (inItem) code = text.toString().trim()
                    "fullname" -> if (inItem) name = text.toString().trim()
                    "description" -> if (inItem) {
                        value = text.toString().trim().replace(",", ".").toDoubleOrNull() ?: 0.0
                    }
                    "quant" -> if (inItem) {
                        quant = text.toString().trim().toIntOrNull() ?: 1
                    }
                    "change" -> if (inItem) {
                        change = text.toString().trim().replace(",", ".").toDoubleOrNull() ?: 0.0
                    }
                    "date" -> if (!inItem && feedDate.isEmpty()) feedDate = text.toString().trim()
                    "item" -> {
                        inItem = false
                        if (code.isNotEmpty() && value > 0.0) {
                            rates.add(Rate(code, name, quant, value, change, feedDate))
                        }
                    }
                }
            }
            parser.next()
        }
        return rates
    }

    fun sortRates(rates: List<Rate>): List<Rate> {
        return rates.sortedWith(
            compareBy({ priority.indexOf(it.code).let { i -> if (i == -1) 100 else i } }, { it.code })
        )
    }

    fun kztPerUnit(rate: Rate): Double = rate.value / rate.quant

    fun cached(ctx: Context): Pair<List<Rate>, Long>? {
        val raw = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .getString(KEY_RATES, null) ?: return null
        return try {
            val arr = JSONArray(raw)
            val rates = (0 until arr.length()).map { i ->
                val o = arr.getJSONObject(i)
                Rate(
                    o.getString("c"),
                    o.getString("n"),
                    o.getInt("q"),
                    o.getDouble("v"),
                    o.getDouble("ch"),
                    o.getString("d")
                )
            }
            Pair(rates, ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getLong(KEY_TIME, 0L))
        } catch (e: Exception) {
            null
        }
    }

    fun cache(ctx: Context, rates: List<Rate>) {
        val arr = JSONArray()
        rates.forEach { r ->
            val o = JSONObject()
            o.put("c", r.code)
            o.put("n", r.name)
            o.put("q", r.quant)
            o.put("v", r.value)
            o.put("ch", r.change)
            o.put("d", r.date)
            arr.put(o)
        }
        ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
            .putString(KEY_RATES, arr.toString())
            .putLong(KEY_TIME, System.currentTimeMillis())
            .apply()
    }

    fun flag(code: String): String = when (code) {
        "USD" -> "🇺🇸"
        "EUR" -> "🇪🇺"
        "RUB" -> "🇷🇺"
        "GBP" -> "🇬🇧"
        "CNY" -> "🇨🇳"
        "JPY" -> "🇯🇵"
        "CHF" -> "🇨🇭"
        "TRY" -> "🇹🇷"
        "AED" -> "🇦🇪"
        "KRW" -> "🇰🇷"
        "GEL" -> "🇬🇪"
        "UAH" -> "🇺🇦"
        "KGS" -> "🇰🇬"
        "UZS" -> "🇺🇿"
        "AZN" -> "🇦🇿"
        "AMD" -> "🇦🇲"
        "BYN" -> "🇧🇾"
        "TJS" -> "🇹🇯"
        "TMT" -> "🇹🇲"
        "MDL" -> "🇲🇩"
        "PLN" -> "🇵🇱"
        "CZK" -> "🇨🇿"
        "SEK" -> "🇸🇪"
        "NOK" -> "🇳🇴"
        "DKK" -> "🇩🇰"
        "CAD" -> "🇨🇦"
        "AUD" -> "🇦🇺"
        "NZD" -> "🇳🇿"
        "SGD" -> "🇸🇬"
        "HKD" -> "🇭🇰"
        "INR" -> "🇮🇳"
        "BRL" -> "🇧🇷"
        "ZAR" -> "🇿🇦"
        "IRR" -> "🇮🇷"
        "PKR" -> "🇵🇰"
        "XDR" -> "🏦"
        else -> "🌐"
    }

    fun ruName(code: String): String = when (code) {
        "USD" -> "Доллар США"
        "EUR" -> "Евро"
        "RUB" -> "Российский рубль"
        "GBP" -> "Фунт стерлингов"
        "CNY" -> "Юань"
        "JPY" -> "Японская иена"
        "CHF" -> "Швейцарский франк"
        "TRY" -> "Турецкая лира"
        "AED" -> "Дирхам ОАЭ"
        "KRW" -> "Южнокорейская вона"
        else -> ""
    }
}
