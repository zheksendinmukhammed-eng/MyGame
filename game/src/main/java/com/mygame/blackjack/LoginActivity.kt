package com.mygame.blackjack

import android.content.Intent
import android.os.Bundle
import android.widget.Button
import android.widget.EditText
import android.widget.Toast
import androidx.appcompat.app.AppCompatActivity
import com.mygame.blackjack.net.BankApi
import com.mygame.blackjack.net.Session

class LoginActivity : AppCompatActivity() {

    private lateinit var api: BankApi

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        api = BankApi.get(this)
        if (api.isLoggedIn) {
            openGame()
            return
        }
        setContentView(R.layout.activity_login)

        val serverEdit = findViewById<EditText>(R.id.editServer)
        val userEdit = findViewById<EditText>(R.id.editUsername)
        val passEdit = findViewById<EditText>(R.id.editPassword)
        val btnLogin = findViewById<Button>(R.id.btnLogin)
        val btnRegister = findViewById<Button>(R.id.btnRegister)

        serverEdit.setText(api.baseUrl)

        btnLogin.setOnClickListener {
            authenticate { onResult -> api.login(userEdit.text.toString(), passEdit.text.toString(), onResult) }
        }
        btnRegister.setOnClickListener {
            authenticate { onResult -> api.register(userEdit.text.toString(), passEdit.text.toString(), onResult) }
        }
    }

    private fun authenticate(call: ((Session?, String?) -> Unit) -> Unit) {
        val serverEdit = findViewById<EditText>(R.id.editServer)
        api.baseUrl = serverEdit.text.toString()
        setBusy(true)
        call { session, error ->
            runOnUiThread {
                setBusy(false)
                if (session != null) {
                    openGame()
                } else {
                    Toast.makeText(this, error ?: "Ошибка входа", Toast.LENGTH_LONG).show()
                }
            }
        }
    }

    private fun setBusy(busy: Boolean) {
        findViewById<Button>(R.id.btnLogin).isEnabled = !busy
        findViewById<Button>(R.id.btnRegister).isEnabled = !busy
    }

    private fun openGame() {
        startActivity(Intent(this, GameActivity::class.java))
        finish()
    }
}
