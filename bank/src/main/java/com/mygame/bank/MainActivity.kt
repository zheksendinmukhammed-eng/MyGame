package com.mygame.bank

import android.os.Bundle
import android.view.LayoutInflater
import android.view.View
import android.view.ViewGroup
import android.widget.EditText
import android.widget.TextView
import android.widget.Toast
import androidx.appcompat.app.AlertDialog
import androidx.appcompat.app.AppCompatActivity
import androidx.recyclerview.widget.LinearLayoutManager
import androidx.recyclerview.widget.RecyclerView
import com.mygame.bank.net.BankApi
import com.mygame.bank.net.Transaction
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

class MainActivity : AppCompatActivity() {

    private lateinit var api: BankApi
    private lateinit var tvBalance: TextView
    private lateinit var tvUsername: TextView
    private lateinit var transactionsView: RecyclerView
    private val adapter = TransactionAdapter()
    private val dateFormat = SimpleDateFormat("dd.MM.yyyy HH:mm", Locale.getDefault())

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        api = BankApi.get(this)
        if (!api.isLoggedIn) {
            finish()
            return
        }
        setContentView(R.layout.activity_main)

        tvBalance = findViewById(R.id.tvBalance)
        tvUsername = findViewById(R.id.tvUsername)
        transactionsView = findViewById(R.id.transactions)
        transactionsView.layoutManager = LinearLayoutManager(this)
        transactionsView.adapter = adapter

        tvUsername.text = api.username ?: ""

        findViewById<View>(R.id.btnDeposit).setOnClickListener { showAmountDialog(true) }
        findViewById<View>(R.id.btnWithdraw).setOnClickListener { showAmountDialog(false) }
        findViewById<View>(R.id.btnLogout).setOnClickListener {
            api.logout()
            finish()
        }

        refresh()
    }

    private fun refresh() {
        tvBalance.text = getString(R.string.balance_format, api.balance)
        api.refreshBalance { _, _ -> runOnUiThread { updateBalance() } }
        api.transactions { list, error ->
            runOnUiThread {
                if (error != null) {
                    Toast.makeText(this, error, Toast.LENGTH_LONG).show()
                    return@runOnUiThread
                }
                adapter.submit(list ?: emptyList(), dateFormat)
            }
        }
    }

    private fun updateBalance() {
        tvBalance.text = getString(R.string.balance_format, api.balance)
    }

    private fun showAmountDialog(deposit: Boolean) {
        val input = EditText(this)
        input.hint = getString(R.string.hint_amount)
        input.inputType = android.text.InputType.TYPE_CLASS_NUMBER
        AlertDialog.Builder(this)
            .setTitle(getString(if (deposit) R.string.deposit_title else R.string.withdraw_title))
            .setView(input)
            .setPositiveButton(android.R.string.ok) { _, _ ->
                val amount = input.text.toString().toLongOrNull()
                if (amount == null || amount <= 0) {
                    Toast.makeText(this, R.string.error_amount, Toast.LENGTH_SHORT).show()
                    return@setPositiveButton
                }
                moveMoney(deposit, amount)
            }
            .setNegativeButton(android.R.string.cancel, null)
            .show()
    }

    private fun moveMoney(deposit: Boolean, amount: Long) {
        val action: (Long?, String?) -> Unit = { _, error ->
            runOnUiThread {
                if (error != null) {
                    Toast.makeText(this, error, Toast.LENGTH_LONG).show()
                } else {
                    Toast.makeText(
                        this,
                        getString(if (deposit) R.string.deposit_done else R.string.withdraw_done, amount),
                        Toast.LENGTH_SHORT
                    ).show()
                }
                refresh()
            }
        }
        if (deposit) api.deposit(amount, action) else api.withdraw(amount, action)
    }
}

class TransactionAdapter : RecyclerView.Adapter<TransactionAdapter.Holder>() {

    private val items = mutableListOf<Transaction>()
    private var format: SimpleDateFormat = SimpleDateFormat("dd.MM.yyyy HH:mm", Locale.getDefault())

    fun submit(list: List<Transaction>, format: SimpleDateFormat) {
        this.format = format
        items.clear()
        items.addAll(list)
        notifyDataSetChanged()
    }

    class Holder(view: View) : RecyclerView.ViewHolder(view) {
        val tvType: TextView = view.findViewById(R.id.tvType)
        val tvAmount: TextView = view.findViewById(R.id.tvAmount)
        val tvDate: TextView = view.findViewById(R.id.tvDate)
    }

    override fun onCreateViewHolder(parent: ViewGroup, viewType: Int): Holder {
        val view = LayoutInflater.from(parent.context)
            .inflate(R.layout.item_transaction, parent, false)
        return Holder(view)
    }

    override fun getItemCount(): Int = items.size

    override fun onBindViewHolder(holder: Holder, position: Int) {
        val item = items[position]
        holder.tvType.text = typeLabel(holder.itemView.context, item.type)
        holder.tvAmount.text = (if (item.amount >= 0) "+" else "") + item.amount.toString() + " ₣"
        holder.tvAmount.setTextColor(
            holder.itemView.context.getColor(
                if (item.amount >= 0) R.color.transaction_positive else R.color.transaction_negative
            )
        )
        val date = try {
            format.format(Date(parseIso(item.at)))
        } catch (e: Exception) {
            item.at
        }
        holder.tvDate.text = date
    }

    private fun parseIso(value: String): Long = try {
        java.text.SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss", Locale.US)
            .apply { timeZone = java.util.TimeZone.getTimeZone("UTC") }
            .parse(value.take(19))?.time ?: 0L
    } catch (e: Exception) {
        0L
    }

    private fun typeLabel(context: android.content.Context, type: String): String = when (type) {
        "deposit" -> context.getString(R.string.tx_deposit)
        "withdraw" -> context.getString(R.string.tx_withdraw)
        "signup_bonus" -> context.getString(R.string.tx_bonus)
        "game_win" -> context.getString(R.string.tx_game_win)
        "game_blackjack" -> context.getString(R.string.tx_game_blackjack)
        "game_push" -> context.getString(R.string.tx_game_push)
        "game_lose" -> context.getString(R.string.tx_game_lose)
        else -> type
    }
}
