package com.mygame.fakebank

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

data class Transaction(
    val title: String,
    val amount: Long,
    val isIncome: Boolean,
    val time: Long
)

object BankStore {

    private const val PREFS = "fake_bank"
    private const val KEY_BALANCE = "balance"
    private const val KEY_TX = "transactions"
    private const val DEFAULT_BALANCE = 250_000L

    fun balance(ctx: Context): Long =
        prefs(ctx).getLong(KEY_BALANCE, DEFAULT_BALANCE)

    fun topUp(ctx: Context, amount: Long) {
        if (amount <= 0) return
        save(
            ctx,
            balance(ctx) + amount,
            Transaction("Пополнение", amount, true, System.currentTimeMillis())
        )
    }

    fun transfer(ctx: Context, to: String, amount: Long): Boolean {
        if (amount <= 0) return false
        val current = balance(ctx)
        if (amount > current) return false
        save(
            ctx,
            current - amount,
            Transaction("Перевод: $to", amount, false, System.currentTimeMillis())
        )
        return true
    }

    fun history(ctx: Context): List<Transaction> {
        return try {
            val arr = JSONArray(prefs(ctx).getString(KEY_TX, "[]") ?: "[]")
            (0 until arr.length()).map { i ->
                val o = arr.getJSONObject(i)
                Transaction(
                    o.optString("t", ""),
                    o.optLong("a", 0L),
                    o.optBoolean("in", false),
                    o.optLong("d", 0L)
                )
            }
        } catch (e: Exception) {
            emptyList()
        }
    }

    private fun save(ctx: Context, newBalance: Long, tx: Transaction) {
        val arr = try {
            JSONArray(prefs(ctx).getString(KEY_TX, "[]") ?: "[]")
        } catch (e: Exception) {
            JSONArray()
        }
        val o = JSONObject()
        o.put("t", tx.title)
        o.put("a", tx.amount)
        o.put("in", tx.isIncome)
        o.put("d", tx.time)
        val newArr = JSONArray()
        newArr.put(o)
        for (i in 0 until minOf(arr.length(), 49)) newArr.put(arr.getJSONObject(i))
        prefs(ctx).edit()
            .putLong(KEY_BALANCE, newBalance)
            .putString(KEY_TX, newArr.toString())
            .apply()
    }

    private fun prefs(ctx: Context) =
        ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    fun format(amount: Long): String =
        String.format(Locale("ru"), "%,d", amount).replace('\u00A0', ' ')

    fun formatDateTime(time: Long): String {
        val fmt = SimpleDateFormat("d MMM, HH:mm", Locale("ru"))
        return fmt.format(Date(time))
    }
}
