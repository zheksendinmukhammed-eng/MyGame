package com.mygame.bank.net

import android.content.Context
import okhttp3.Call
import okhttp3.Callback
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import okhttp3.Response
import org.json.JSONArray
import org.json.JSONObject
import java.io.IOException
import java.util.concurrent.TimeUnit

data class Session(
    val token: String,
    val username: String,
    val balance: Long
)

data class Transaction(
    val id: String,
    val type: String,
    val amount: Long,
    val balanceAfter: Long,
    val at: String
)

class BankApi(context: Context) {

    private val prefs = context.getSharedPreferences("bank_session", Context.MODE_PRIVATE)
    private val client = OkHttpClient.Builder()
        .connectTimeout(10, TimeUnit.SECONDS)
        .readTimeout(10, TimeUnit.SECONDS)
        .build()

    var baseUrl: String
        get() = prefs.getString(KEY_BASE_URL, DEFAULT_BASE_URL) ?: DEFAULT_BASE_URL
        set(value) = prefs.edit().putString(KEY_BASE_URL, value.trimEnd('/')).apply()

    var token: String?
        get() = prefs.getString(KEY_TOKEN, null)
        set(value) = prefs.edit().putString(KEY_TOKEN, value).apply()

    var username: String?
        get() = prefs.getString(KEY_USERNAME, null)
        set(value) = prefs.edit().putString(KEY_USERNAME, value).apply()

    var balance: Long
        get() = prefs.getLong(KEY_BALANCE, 0L)
        set(value) = prefs.edit().putLong(KEY_BALANCE, value).apply()

    val isLoggedIn: Boolean get() = token != null

    fun logout() {
        token = null
        username = null
        balance = 0L
    }

    fun register(username: String, password: String, onResult: (Session?, String?) -> Unit) {
        post("/api/register", authJson(username, password), null) { balance, error ->
            completeAuth(username, balance, error, onResult)
        }
    }

    fun login(username: String, password: String, onResult: (Session?, String?) -> Unit) {
        post("/api/login", authJson(username, password), null) { balance, error ->
            completeAuth(username, balance, error, onResult)
        }
    }

    private fun completeAuth(
        username: String,
        balance: Long?,
        error: String?,
        onResult: (Session?, String?) -> Unit
    ) {
        if (balance == null) {
            onResult(null, error)
        } else {
            onResult(Session(token ?: "", username.trim(), balance), null)
        }
    }

    fun refreshBalance(onResult: (Long?, String?) -> Unit) {
        get("/api/me") { data, error ->
            if (data == null) {
                onResult(null, error)
            } else {
                val balance = data.optJSONObject("user")?.optLong("balance")
                if (balance != null) {
                    this.balance = balance
                    onResult(balance, null)
                } else {
                    onResult(null, "Некорректный ответ сервера")
                }
            }
        }
    }

    fun deposit(amount: Long, onResult: (Long?, String?) -> Unit) {
        post("/api/deposit", JSONObject().put("amount", amount), requireToken(), onResult)
    }

    fun withdraw(amount: Long, onResult: (Long?, String?) -> Unit) {
        post("/api/withdraw", JSONObject().put("amount", amount), requireToken(), onResult)
    }

    fun transactions(onResult: (List<Transaction>?, String?) -> Unit) {
        val request = Request.Builder()
            .url(baseUrl + "/api/transactions")
            .header("Authorization", "Bearer " + (token ?: ""))
            .build()
        client.newCall(request).enqueue(object : Callback {
            override fun onFailure(call: Call, e: IOException) {
                onResult(null, "Нет связи с банком: проверьте адрес сервера")
            }

            override fun onResponse(call: Call, response: Response) {
                val text = response.body?.string() ?: ""
                val data = try { JSONObject(text) } catch (e: Exception) { null }
                if (!response.isSuccessful || data == null) {
                    onResult(null, data?.optString("error") ?: "Ошибка сервера (" + response.code + ")")
                    return
                }
                val array: JSONArray = data.optJSONArray("transactions") ?: JSONArray()
                val list = mutableListOf<Transaction>()
                for (i in 0 until array.length()) {
                    val t = array.getJSONObject(i)
                    list.add(
                        Transaction(
                            id = t.optString("id"),
                            type = t.optString("type"),
                            amount = t.optLong("amount"),
                            balanceAfter = t.optLong("balanceAfter"),
                            at = t.optString("at")
                        )
                    )
                }
                onResult(list, null)
            }
        })
    }

    private fun requireToken(): String = token
        ?: throw IllegalStateException("Нужно войти в аккаунт")

    private fun authJson(username: String, password: String): JSONObject =
        JSONObject().put("username", username.trim()).put("password", password)

    private fun get(path: String, onResult: (JSONObject?, String?) -> Unit) {
        val request = Request.Builder()
            .url(baseUrl + path)
            .header("Authorization", "Bearer " + (token ?: ""))
            .build()
        execute(request, onResult)
    }

    private fun post(
        path: String,
        body: JSONObject,
        token: String?,
        onResult: (Long?, String?) -> Unit
    ) {
        val json = "application/json; charset=utf-8".toMediaType()
        val request = Request.Builder()
            .url(baseUrl + path)
            .post(body.toString().toRequestBody(json))
            .apply { if (token != null) header("Authorization", "Bearer " + token) }
            .build()
        execute(request) { data, error ->
            if (data == null) {
                onResult(null, error)
            } else {
                val balance = data.optJSONObject("user")?.optLong("balance")
                if (balance != null) {
                    this.balance = balance
                    onResult(balance, null)
                } else {
                    onResult(null, data.optString("error", "Некорректный ответ сервера"))
                }
            }
        }
    }

    private fun execute(request: Request, onResult: (JSONObject?, String?) -> Unit) {
        client.newCall(request).enqueue(object : Callback {
            override fun onFailure(call: Call, e: IOException) {
                onResult(null, "Нет связи с банком: проверьте адрес сервера")
            }

            override fun onResponse(call: Call, response: Response) {
                val text = response.body?.string() ?: ""
                val data = try { JSONObject(text) } catch (e: Exception) { null }
                if (!response.isSuccessful || data == null) {
                    val message = data?.optString("error")
                        ?: "Ошибка сервера (" + response.code + ")"
                    onResult(null, message)
                    return
                }
                if (data.has("token") && data.has("user")) {
                    val user = data.getJSONObject("user")
                    token = data.getString("token")
                    username = user.optString("username")
                    balance = user.optLong("balance")
                }
                onResult(data, null)
            }
        })
    }

    companion object {
        const val DEFAULT_BASE_URL = "http://10.0.2.2:8080"
        private const val KEY_BASE_URL = "base_url"
        private const val KEY_TOKEN = "token"
        private const val KEY_USERNAME = "username"
        private const val KEY_BALANCE = "balance"

        @Volatile
        private var instance: BankApi? = null

        fun get(context: Context): BankApi =
            instance ?: synchronized(this) {
                instance ?: BankApi(context.applicationContext).also { instance = it }
            }
    }
}
