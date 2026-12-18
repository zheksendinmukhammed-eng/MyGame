package com.mygame.offline

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject

data class LocalTransaction(
    val type: String,
    val amount: Long,
    val balanceAfter: Long,
    val at: Long
)

class LocalBank(context: Context) {

    private val prefs = context.applicationContext
        .getSharedPreferences("local_bank", Context.MODE_PRIVATE)

    var balance: Long
        get() = prefs.getLong(KEY_BALANCE, STARTING_BALANCE)
        private set(value) = prefs.edit().putLong(KEY_BALANCE, value).apply()

    fun withdraw(amount: Long): Boolean {
        if (amount <= 0 || balance < amount) return false
        balance -= amount
        record(TYPE_WITHDRAW, -amount)
        return true
    }

    fun deposit(amount: Long): Boolean {
        if (amount <= 0) return false
        balance += amount
        record(TYPE_DEPOSIT, amount)
        return true
    }

    fun settle(bet: Long, result: String): Long {
        val multiplier = when (result) {
            "blackjack" -> 2.5
            "win" -> 2.0
            "push" -> 1.0
            else -> 0.0
        }
        val payout = (bet * multiplier).toLong()
        if (payout > 0) {
            balance += payout
            record("game_" + result, payout - bet)
        } else {
            record("game_" + result, -bet)
        }
        return payout
    }

    fun transactions(): List<LocalTransaction> {
        val array = JSONArray(prefs.getString(KEY_TRANSACTIONS, "[]") ?: "[]")
        val list = mutableListOf<LocalTransaction>()
        for (i in 0 until array.length()) {
            val item = array.getJSONObject(i)
            list.add(
                LocalTransaction(
                    type = item.optString("type"),
                    amount = item.optLong("amount"),
                    balanceAfter = item.optLong("balanceAfter"),
                    at = item.optLong("at")
                )
            )
        }
        return list
    }

    fun reset() {
        balance = STARTING_BALANCE
        prefs.edit().remove(KEY_TRANSACTIONS).apply()
        record(TYPE_DEPOSIT, STARTING_BALANCE)
    }

    private fun record(type: String, amount: Long) {
        val array = JSONArray(prefs.getString(KEY_TRANSACTIONS, "[]") ?: "[]")
        val item = JSONObject()
            .put("type", type)
            .put("amount", amount)
            .put("balanceAfter", balance)
            .put("at", System.currentTimeMillis())
        array.put(item)
        val trimmed = JSONArray()
        for (i in 0 until array.length().coerceAtMost(MAX_TRANSACTIONS)) {
            trimmed.put(array.get(i))
        }
        prefs.edit().putString(KEY_TRANSACTIONS, trimmed.toString()).apply()
    }

    companion object {
        const val STARTING_BALANCE = 1000L
        const val TYPE_DEPOSIT = "deposit"
        const val TYPE_WITHDRAW = "withdraw"
        private const val KEY_BALANCE = "balance"
        private const val KEY_TRANSACTIONS = "transactions"
        private const val MAX_TRANSACTIONS = 200

        @Volatile
        private var instance: LocalBank? = null

        fun get(context: Context): LocalBank =
            instance ?: synchronized(this) {
                instance ?: LocalBank(context.applicationContext).also { instance = it }
            }
    }
}
