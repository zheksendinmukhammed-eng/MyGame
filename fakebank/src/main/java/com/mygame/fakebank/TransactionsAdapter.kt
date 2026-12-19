package com.mygame.fakebank

import android.view.LayoutInflater
import android.view.ViewGroup
import androidx.recyclerview.widget.RecyclerView
import com.mygame.fakebank.databinding.ItemTransactionBinding

class TransactionsAdapter(private var items: List<Transaction> = emptyList()) :
    RecyclerView.Adapter<TransactionsAdapter.Holder>() {

    fun submit(newItems: List<Transaction>) {
        items = newItems
        notifyDataSetChanged()
    }

    class Holder(val binding: ItemTransactionBinding) : RecyclerView.ViewHolder(binding.root)

    override fun onCreateViewHolder(parent: ViewGroup, viewType: Int): Holder {
        val binding = ItemTransactionBinding.inflate(LayoutInflater.from(parent.context), parent, false)
        return Holder(binding)
    }

    override fun getItemCount(): Int = items.size

    override fun onBindViewHolder(holder: Holder, position: Int) {
        val tx = items[position]
        val ctx = holder.binding.root.context
        holder.binding.txIcon.text = if (tx.isIncome) "↓" else "↑"
        holder.binding.txTitle.text = tx.title
        holder.binding.txDate.text = BankStore.formatDateTime(tx.time)
        val sign = if (tx.isIncome) "+" else "−"
        holder.binding.txAmount.text = sign + BankStore.format(tx.amount) + " ₸"
        holder.binding.txAmount.setTextColor(
            ctx.getColor(if (tx.isIncome) R.color.green else R.color.red)
        )
    }
}
