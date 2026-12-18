package com.mygame.offline

import android.content.Context
import android.media.AudioAttributes
import android.media.SoundPool

class SoundPlayer(context: Context) {

    private val prefs = context.applicationContext
        .getSharedPreferences("sound_prefs", Context.MODE_PRIVATE)

    private val soundPool = SoundPool.Builder()
        .setMaxStreams(4)
        .setAudioAttributes(
            AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_GAME)
                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                .build()
        )
        .build()

    private val ids = mapOf(
        FLIP to soundPool.load(context, R.raw.card_flip, 1),
        CHIP to soundPool.load(context, R.raw.chip, 1),
        WIN to soundPool.load(context, R.raw.win, 1),
        BLACKJACK to soundPool.load(context, R.raw.blackjack, 1),
        LOSE to soundPool.load(context, R.raw.lose, 1),
        PUSH to soundPool.load(context, R.raw.push, 1)
    )

    var enabled: Boolean
        get() = prefs.getBoolean(KEY_ENABLED, true)
        set(value) = prefs.edit().putBoolean(KEY_ENABLED, value).apply()

    fun play(name: String) {
        if (!enabled) return
        val id = ids[name] ?: return
        soundPool.play(id, 1f, 1f, 1, 0, 1f)
    }

    companion object {
        const val FLIP = "flip"
        const val CHIP = "chip"
        const val WIN = "win"
        const val BLACKJACK = "blackjack"
        const val LOSE = "lose"
        const val PUSH = "push"
        private const val KEY_ENABLED = "enabled"

        @Volatile
        private var instance: SoundPlayer? = null

        fun get(context: Context): SoundPlayer =
            instance ?: synchronized(this) {
                instance ?: SoundPlayer(context.applicationContext).also { instance = it }
            }
    }
}
