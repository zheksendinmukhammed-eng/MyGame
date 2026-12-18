package com.mygame.offline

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
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

class BankActivity : AppCompatActivity() {

    private lateinit var bank: LocalBank
    private lateinit var tvBalance: TextView
    private val adapter = TransactionAdapter()
    private val dateFormat = SimpleDateFormat("dd.MM.yyyy HH:mm", Locale.getDefault())

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        bank = LocalBank.get(this)
        setContentView(R.layout.activity_bank)

        tvBalance = findViewById(R.id.tvBalance)
        val transactionsView = findViewById<RecyclerView>(R.id.transactions)
        transactionsView.layoutManager = LinearLayoutManager(this)
        transactionsView.adapter = adapter

        findViewById<View>(R.id.btnDeposit).setOnClickListener { showAmountDialog(true) }
        findViewById<View>(R.id.btnWithdraw).setOnClickListener { showAmountDialog(false) }
        findViewById<View>(R.id.btnReset).setOnClickListener { confirmReset() }

        refresh()
    }

    private fun refresh() {
        tvBalance.text = getString(R.string.balance_format, bank.balance)
        adapter.submit(bank.transactions(), dateFormat)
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
                val done = if (deposit) bank.deposit(amount) else bank.withdraw(amount)
                if (done) {
                    Toast.makeText(
                        this,
                        getString(if (deposit) R.string.deposit_done else R.string.withdraw_done, amount),
                        Toast.LENGTH_SHORT
                    ).show()
                } else {
                    Toast.makeText(this, R.string.not_enough_money, Toast.LENGTH_SHORT).show()
                }
                refresh()
            }
            .setNegativeButton(android.R.string.cancel, null)
            .show()
    }

    private fun confirmReset() {
        AlertDialog.Builder(this)
            .setMessage(R.string.reset_confirm)
            .setPositiveButton(R.string.btn_reset) { _, _ ->
                bank.reset()
                refresh()
            }
            .setNegativeButton(android.R.string.cancel, null)
            .show()
    }
}

class TransactionAdapter : RecyclerView.Adapter<TransactionAdapter.Holder>() {

    private val items = mutableListOf<LocalTransaction>()
    private var format: SimpleDateFormat = SimpleDateFormat("dd.MM.yyyy HH:mm", Locale.getDefault())

    fun submit(list: List<LocalTransaction>, format: SimpleDateFormat) {
        this.format = format
        items.clear()
        items.addAll(list.reversed())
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
        holder.tvDate.text = format.format(Date(item.at))
    }

    private fun typeLabel(context: android.content.Context, type: String): String = when (type) {
        "deposit" -> context.getString(R.string.tx_deposit)
        "withdraw" -> context.getString(R.string.tx_withdraw)
        "game_win" -> context.getString(R.string.tx_game_win)
        "game_blackjack" -> context.getString(R.string.tx_game_blackjack)
        "game_push" -> context.getString(R.string.tx_game_push)
        "game_lose" -> context.getString(R.string.tx_game_lose)
        else -> type
    }
}
