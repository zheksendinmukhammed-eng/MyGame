package com.mygame.fakebank

import android.os.Bundle
import android.view.LayoutInflater
import android.widget.Toast
import androidx.appcompat.app.AppCompatActivity
import com.mygame.fakebank.databinding.ActivityTransferBinding

class TransferActivity : AppCompatActivity() {

    private lateinit var binding: ActivityTransferBinding

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        binding = ActivityTransferBinding.inflate(LayoutInflater.from(this))
        setContentView(binding.root)

        updateAvailable()

        binding.buttonBack.setOnClickListener { finish() }

        binding.buttonSend.setOnClickListener {
            val recipient = binding.editRecipient.text.toString().trim()
            val amount = binding.editAmount.text.toString()
                .replace(" ", "").replace(",", ".").toDoubleOrNull()?.toLong() ?: 0L

            when {
                recipient.isEmpty() -> {
                    binding.editRecipient.error = "Укажите получателя"
                }

                amount <= 0L -> {
                    binding.editAmount.error = "Укажите сумму"
                }

                amount > BankStore.balance(this) -> {
                    binding.editAmount.error = "Недостаточно средств"
                }

                else -> {
                    if (BankStore.transfer(this, recipient, amount)) {
                        Toast.makeText(
                            this,
                            "Переведено " + BankStore.format(amount) + " ₸ — $recipient",
                            Toast.LENGTH_LONG
                        ).show()
                        finish()
                    }
                }
            }
        }
    }

    private fun updateAvailable() {
        binding.textAvailable.text =
            "Доступно: " + BankStore.format(BankStore.balance(this)) + " ₸"
    }
}
