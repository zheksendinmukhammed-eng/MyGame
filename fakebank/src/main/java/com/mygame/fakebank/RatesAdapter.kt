package com.mygame.fakebank

import android.view.LayoutInflater
import android.view.ViewGroup
import androidx.recyclerview.widget.RecyclerView
import com.mygame.fakebank.databinding.ItemRateBinding
import java.util.Locale

class RatesAdapter(private var rates: List<Rate> = emptyList()) :
    RecyclerView.Adapter<RatesAdapter.Holder>() {

    fun submit(newRates: List<Rate>) {
        rates = newRates
        notifyDataSetChanged()
    }

    class Holder(val binding: ItemRateBinding) : RecyclerView.ViewHolder(binding.root)

    override fun onCreateViewHolder(parent: ViewGroup, viewType: Int): Holder {
        val binding = ItemRateBinding.inflate(LayoutInflater.from(parent.context), parent, false)
        return Holder(binding)
    }

    override fun getItemCount(): Int = rates.size

    override fun onBindViewHolder(holder: Holder, position: Int) {
        val rate = rates[position]
        val ctx = holder.binding.root.context
        holder.binding.flagEmoji.text = RatesRepository.flag(rate.code)
        val ruName = RatesRepository.ruName(rate.code)
        holder.binding.textCode.text =
            if (ruName.isNotEmpty()) "${rate.code} · $ruName" else "${rate.code} · ${rate.name}"

        val sign = if (rate.change > 0) "▲ +" else if (rate.change < 0) "▼ " else "— "
        holder.binding.textChange.text =
            sign + String.format(Locale("ru"), "%,.2f", rate.change).replace('\u00A0', ' ') + " за день"
        val color = when {
            rate.change > 0 -> ctx.getColor(R.color.green)
            rate.change < 0 -> ctx.getColor(R.color.red)
            else -> ctx.getColor(R.color.text_grey)
        }
        holder.binding.textChange.setTextColor(color)

        holder.binding.textRate.text =
            String.format(Locale("ru"), "%,.2f ₸", rate.value).replace('\u00A0', ' ')
    }
}
