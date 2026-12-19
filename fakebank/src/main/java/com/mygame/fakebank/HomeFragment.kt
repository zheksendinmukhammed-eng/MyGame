package com.mygame.fakebank

import android.os.Bundle
import android.view.LayoutInflater
import android.view.View
import android.view.ViewGroup
import androidx.appcompat.app.AlertDialog
import androidx.fragment.app.Fragment
import androidx.recyclerview.widget.LinearLayoutManager
import com.mygame.fakebank.databinding.FragmentHomeBinding

class HomeFragment : Fragment() {

    private var _binding: FragmentHomeBinding? = null
    private val binding get() = _binding!!
    private val adapter = TransactionsAdapter()

    override fun onCreateView(
        inflater: LayoutInflater,
        container: ViewGroup?,
        savedInstanceState: Bundle?
    ): View {
        _binding = FragmentHomeBinding.inflate(inflater, container, false)
        return binding.root
    }

    override fun onViewCreated(view: View, savedInstanceState: Bundle?) {
        super.onViewCreated(view, savedInstanceState)
        binding.transactionsList.layoutManager = LinearLayoutManager(requireContext())
        binding.transactionsList.adapter = adapter

        binding.actionTopUp.setOnClickListener { showTopUpDialog() }
        binding.actionTransfer.setOnClickListener {
            startActivity(android.content.Intent(requireContext(), TransferActivity::class.java))
        }
        binding.actionExchange.setOnClickListener {
            (activity as? MainActivity)?.openTab(R.id.nav_convert)
        }
        binding.actionRates.setOnClickListener {
            (activity as? MainActivity)?.openTab(R.id.nav_rates)
        }

        refresh()
    }

    override fun onResume() {
        super.onResume()
        refresh()
    }

    private fun refresh() {
        val ctx = requireContext()
        binding.textBalance.text = BankStore.format(BankStore.balance(ctx)) + " ₸"
        val history = BankStore.history(ctx)
        adapter.submit(history)
        binding.emptyHistory.visibility = if (history.isEmpty()) View.VISIBLE else View.GONE
    }

    private fun showTopUpDialog() {
        val ctx = requireContext()
        val input = android.widget.EditText(ctx)
        input.hint = "Сумма в ₸"
        input.inputType = android.text.InputType.TYPE_CLASS_NUMBER
        val padding = (20 * resources.displayMetrics.density).toInt()
        val wrapper = android.widget.FrameLayout(ctx)
        wrapper.setPadding(padding, padding / 2, padding, 0)
        wrapper.addView(input)

        AlertDialog.Builder(ctx)
            .setTitle("Пополнить")
            .setView(wrapper)
            .setPositiveButton("Пополнить") { _, _ ->
                val amount = input.text.toString().replace(" ", "").toDoubleOrNull()?.toLong() ?: 0L
                if (amount > 0) {
                    BankStore.topUp(ctx, amount)
                    refresh()
                    android.widget.Toast.makeText(
                        ctx,
                        "Зачислено " + BankStore.format(amount) + " ₸",
                        android.widget.Toast.LENGTH_SHORT
                    ).show()
                }
            }
            .setNegativeButton("Отмена", null)
            .show()
    }

    override fun onDestroyView() {
        super.onDestroyView()
        _binding = null
    }
}
