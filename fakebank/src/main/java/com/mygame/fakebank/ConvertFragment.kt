package com.mygame.fakebank

import android.os.Bundle
import android.text.Editable
import android.text.TextWatcher
import android.view.LayoutInflater
import android.view.View
import android.view.ViewGroup
import android.widget.AdapterView
import android.widget.ArrayAdapter
import androidx.fragment.app.Fragment
import com.mygame.fakebank.databinding.FragmentConvertBinding
import java.util.Locale
import kotlin.concurrent.thread

class ConvertFragment : Fragment() {

    private var _binding: FragmentConvertBinding? = null
    private val binding get() = _binding!!
    private var rates: List<Rate> = emptyList()

    override fun onCreateView(
        inflater: LayoutInflater,
        container: ViewGroup?,
        savedInstanceState: Bundle?
    ): View {
        _binding = FragmentConvertBinding.inflate(inflater, container, false)
        return binding.root
    }

    override fun onViewCreated(view: View, savedInstanceState: Bundle?) {
        super.onViewCreated(view, savedInstanceState)

        val cached = RatesRepository.cached(requireContext())
        if (cached != null) {
            onRates(cached.first)
        }
        thread {
            runCatching { RatesRepository.fetch() }.onSuccess { fresh ->
                RatesRepository.cache(requireContext(), fresh)
                activity?.runOnUiThread {
                    if (_binding != null) onRates(fresh)
                }
            }
        }

        binding.editAmount.addTextChangedListener(object : TextWatcher {
            override fun beforeTextChanged(s: CharSequence?, a: Int, b: Int, c: Int) {}
            override fun onTextChanged(s: CharSequence?, a: Int, b: Int, c: Int) {}
            override fun afterTextChanged(s: Editable?) {
                convert()
            }
        })

        val listener = object : AdapterView.OnItemSelectedListener {
            override fun onItemSelected(p: AdapterView<*>?, v: View?, pos: Int, id: Long) {
                convert()
            }

            override fun onNothingSelected(p: AdapterView<*>?) {}
        }
        binding.spinnerFrom.onItemSelectedListener = listener
        binding.spinnerTo.onItemSelectedListener = listener

        binding.buttonSwap.setOnClickListener {
            val from = binding.spinnerFrom.selectedItemPosition
            val to = binding.spinnerTo.selectedItemPosition
            binding.spinnerFrom.setSelection(to)
            binding.spinnerTo.setSelection(from)
        }
    }

    private fun onRates(newRates: List<Rate>) {
        rates = newRates
        val codes = mutableListOf("KZT")
        codes.addAll(newRates.map { it.code })
        val adapter = ArrayAdapter(
            requireContext(),
            android.R.layout.simple_spinner_item,
            codes
        )
        adapter.setDropDownViewResource(android.R.layout.simple_spinner_dropdown_item)
        binding.spinnerFrom.adapter = adapter
        binding.spinnerTo.adapter = ArrayAdapter(
            requireContext(),
            android.R.layout.simple_spinner_item,
            codes
        ).also { it.setDropDownViewResource(android.R.layout.simple_spinner_dropdown_item) }
        binding.spinnerFrom.setSelection(1.coerceAtMost(codes.size - 1))
        binding.spinnerTo.setSelection(0)
        binding.textConvertDate.text = newRates.firstOrNull()?.date?.let {
            "По официальному курсу НацБанка РК · $it"
        } ?: "По официальному курсу НацБанка РК"
        convert()
    }

    private fun kztPerUnit(code: String): Double? {
        if (code == "KZT") return 1.0
        val r = rates.firstOrNull { it.code == code } ?: return null
        return RatesRepository.kztPerUnit(r)
    }

    private fun convert() {
        if (_binding == null) return
        val amountStr = binding.editAmount.text.toString().replace(",", ".").trim()
        val amount = amountStr.toDoubleOrNull()
        val from = binding.spinnerFrom.selectedItem as? String ?: return
        val to = binding.spinnerTo.selectedItem as? String ?: return
        val fromRate = kztPerUnit(from)
        val toRate = kztPerUnit(to)

        if (fromRate == null || toRate == null) {
            binding.textResult.text = "…"
            binding.textRateInfo.text = if (rates.isEmpty()) "Загрузка курса…" else ""
            return
        }

        if (amount == null || amount <= 0.0) {
            binding.textResult.text = "0"
            val one = fromRate / toRate
            binding.textRateInfo.text =
                "1 $from = " + fmt(one) + " $to"
            return
        }

        val result = amount * fromRate / toRate
        binding.textResult.text = fmt(result) + " $to"
        val one = fromRate / toRate
        binding.textRateInfo.text =
            "1 $from = " + fmt(one) + " $to · " +
                "1 $to = " + fmt(1.0 / one) + " $from"
    }

    private fun fmt(v: Double): String {
        val f = String.format(Locale("ru"), "%,.2f", v).replace('\u00A0', ' ')
        return f.trimEnd('0').trimEnd(',', '.').ifEmpty { "0" }
    }

    override fun onDestroyView() {
        super.onDestroyView()
        _binding = null
    }
}
