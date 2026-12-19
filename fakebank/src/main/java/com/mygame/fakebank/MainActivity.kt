package com.mygame.fakebank

import android.os.Bundle
import android.view.LayoutInflater
import androidx.appcompat.app.AppCompatActivity
import com.mygame.fakebank.databinding.ActivityMainBinding

class MainActivity : AppCompatActivity() {

    private lateinit var binding: ActivityMainBinding
    private var suppressSelection = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        binding = ActivityMainBinding.inflate(LayoutInflater.from(this))
        setContentView(binding.root)

        binding.bottomNav.setOnItemSelectedListener { item ->
            if (suppressSelection) return@setOnItemSelectedListener true
            openTab(item.itemId, force = true)
            true
        }

        if (supportFragmentManager.findFragmentById(R.id.container) == null) {
            openTab(R.id.nav_home, force = true)
        }
    }

    fun openTab(itemId: Int, force: Boolean = false) {
        suppressSelection = true
        binding.bottomNav.selectedItemId = itemId
        suppressSelection = false
        if (!force) return
        val fragment = when (itemId) {
            R.id.nav_rates -> RatesFragment()
            R.id.nav_convert -> ConvertFragment()
            else -> HomeFragment()
        }
        supportFragmentManager.beginTransaction()
            .replace(R.id.container, fragment)
            .commit()
    }
}
