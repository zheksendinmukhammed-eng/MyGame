package com.mygame.fakebank

import android.os.Bundle
import android.view.LayoutInflater
import android.view.View
import android.view.ViewGroup
import androidx.fragment.app.Fragment
import androidx.recyclerview.widget.LinearLayoutManager
import com.mygame.fakebank.databinding.FragmentRatesBinding
import kotlin.concurrent.thread

class RatesFragment : Fragment() {

    private var _binding: FragmentRatesBinding? = null
    private val binding get() = _binding!!
    private val adapter = RatesAdapter()

    override fun onCreateView(
        inflater: LayoutInflater,
        container: ViewGroup?,
        savedInstanceState: Bundle?
    ): View {
        _binding = FragmentRatesBinding.inflate(inflater, container, false)
        return binding.root
    }

    override fun onViewCreated(view: View, savedInstanceState: Bundle?) {
        super.onViewCreated(view, savedInstanceState)
        binding.ratesList.layoutManager = LinearLayoutManager(requireContext())
        binding.ratesList.adapter = adapter
        binding.swipe.setOnRefreshListener { load() }

        val cached = RatesRepository.cached(requireContext())
        if (cached != null) {
            show(cached.first)
        } else {
            load()
        }
    }

    private fun show(rates: List<Rate>) {
        adapter.submit(rates)
        val date = rates.firstOrNull()?.date.orEmpty()
        binding.textRatesDate.text = if (date.isNotEmpty()) {
            "Официальный курс НацБанка РК · $date"
        } else {
            "Официальный курс НацБанка РК"
        }
        binding.errorText.visibility = if (rates.isEmpty()) View.VISIBLE else View.GONE
    }

    private fun load() {
        binding.errorText.visibility = View.GONE
        binding.progress.visibility = View.VISIBLE
        thread {
            val result = runCatching { RatesRepository.fetch() }
            activity?.runOnUiThread {
                if (_binding == null) return@runOnUiThread
                binding.progress.visibility = View.GONE
                binding.swipe.isRefreshing = false
                result.onSuccess { rates ->
                    RatesRepository.cache(requireContext(), rates)
                    show(rates)
                }.onFailure { e ->
                    val cached = RatesRepository.cached(requireContext())
                    if (cached != null && cached.first.isNotEmpty()) {
                        show(cached.first)
                    } else {
                        adapter.submit(emptyList())
                        binding.textRatesDate.text = "Официальный курс НацБанка РК"
                        binding.errorText.text =
                            "Не удалось загрузить курс:\n${e.message}\n\nПотяните вниз, чтобы повторить."
                        binding.errorText.visibility = View.VISIBLE
                    }
                }
            }
        }
    }

    override fun onDestroyView() {
        super.onDestroyView()
        _binding = null
    }
}
