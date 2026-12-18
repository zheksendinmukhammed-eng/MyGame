package com.mygame.offline

import android.content.Intent
import android.os.Bundle
import android.view.View
import android.widget.Button
import android.widget.LinearLayout
import android.widget.TextView
import android.widget.Toast
import androidx.appcompat.app.AlertDialog
import androidx.appcompat.app.AppCompatActivity
import com.mygame.offline.game.BlackjackGame
import com.mygame.offline.game.Card
import com.mygame.offline.game.Phase
import com.mygame.offline.game.RoundResult

class GameActivity : AppCompatActivity() {

    private val bank by lazy { LocalBank.get(this) }
    private val sound by lazy { SoundPlayer.get(this) }
    private val game = BlackjackGame()

    private lateinit var tvBalance: TextView
    private lateinit var tvBet: TextView
    private lateinit var tvDealerScore: TextView
    private lateinit var tvPlayerScore: TextView
    private lateinit var tvStatus: TextView
    private lateinit var dealerRow: LinearLayout
    private lateinit var playerRow: LinearLayout
    private lateinit var botsRow: LinearLayout
    private lateinit var btnDeal: Button
    private lateinit var btnHit: Button
    private lateinit var btnStand: Button
    private lateinit var btnDouble: Button
    private lateinit var btnBetMinus: Button
    private lateinit var btnBetPlus: Button
    private lateinit var btnSound: Button
    private val playerButtons = mutableListOf<Button>()

    private var bet = MIN_BET
    private var players = 1
    private var busy = false

    private val botBalances = mutableListOf<Long>()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContentView(R.layout.activity_game)

        tvBalance = findViewById(R.id.tvBalance)
        tvBet = findViewById(R.id.tvBet)
        tvDealerScore = findViewById(R.id.tvDealerScore)
        tvPlayerScore = findViewById(R.id.tvPlayerScore)
        tvStatus = findViewById(R.id.tvStatus)
        dealerRow = findViewById(R.id.dealerRow)
        playerRow = findViewById(R.id.playerRow)
        botsRow = findViewById(R.id.botsRow)
        btnDeal = findViewById(R.id.btnDeal)
        btnHit = findViewById(R.id.btnHit)
        btnStand = findViewById(R.id.btnStand)
        btnDouble = findViewById(R.id.btnDouble)
        btnBetMinus = findViewById(R.id.btnBetMinus)
        btnBetPlus = findViewById(R.id.btnBetPlus)
        btnSound = findViewById(R.id.btnSound)

        loadBots()
        players = getSharedPreferences("table_prefs", MODE_PRIVATE).getInt(KEY_PLAYERS, 1)

        playerButtons.add(findViewById(R.id.btnPlayers1))
        playerButtons.add(findViewById(R.id.btnPlayers2))
        playerButtons.add(findViewById(R.id.btnPlayers3))
        playerButtons.forEachIndexed { index, button ->
            button.setOnClickListener {
                if (game.phase == Phase.BET || game.phase == Phase.ROUND_OVER) {
                    players = index + 1
                    savePlayers()
                    render()
                }
            }
        }

        findViewById<Button>(R.id.btnBank).setOnClickListener {
            startActivity(Intent(this, BankActivity::class.java))
        }
        btnSound.setOnClickListener {
            sound.enabled = !sound.enabled
            render()
            Toast.makeText(
                this,
                getString(if (sound.enabled) R.string.sound_on else R.string.sound_off),
                Toast.LENGTH_SHORT
            ).show()
        }

        btnDeal.setOnClickListener { startRound() }
        btnHit.setOnClickListener { onHit() }
        btnStand.setOnClickListener { onStand() }
        btnDouble.setOnClickListener { onDouble() }
        btnBetMinus.setOnClickListener { changeBet(-BET_STEP) }
        btnBetPlus.setOnClickListener { changeBet(BET_STEP) }

        render()
    }

    override fun onResume() {
        super.onResume()
        render()
    }

    private fun loadBots() {
        val prefs = getSharedPreferences("bots_prefs", MODE_PRIVATE)
        botBalances.clear()
        repeat(BlackjackGame.MAX_BOTS) {
            botBalances.add(prefs.getLong("bot_balance_$it", BOT_START_BALANCE))
        }
    }

    private fun saveBots() {
        val editor = getSharedPreferences("bots_prefs", MODE_PRIVATE).edit()
        botBalances.forEachIndexed { index, value ->
            editor.putLong("bot_balance_$index", value)
        }
        editor.apply()
    }

    private fun savePlayers() {
        getSharedPreferences("table_prefs", MODE_PRIVATE)
            .edit().putInt(KEY_PLAYERS, players).apply()
    }

    private fun changeBet(delta: Int) {
        if (game.phase != Phase.BET && game.phase != Phase.ROUND_OVER) return
        bet = (bet + delta).coerceIn(MIN_BET, MAX_BET)
        sound.play(SoundPlayer.CHIP)
        render()
    }

    private fun startRound() {
        if (!bank.withdraw(bet.toLong())) {
            Toast.makeText(this, R.string.not_enough_money, Toast.LENGTH_LONG).show()
            return
        }
        busy = true
        val bots = players - 1
        game.deal(bet, bots)
        busy = false
        sound.play(SoundPlayer.FLIP)
        render()
        if (game.phase == Phase.ROUND_OVER) settleRound()
    }

    private fun onHit() {
        if (!game.canHit()) return
        game.hit()
        sound.play(SoundPlayer.FLIP)
        if (game.phase == Phase.ROUND_OVER) settleRound()
        render()
    }

    private fun onStand() {
        if (!game.canHit()) return
        game.stand()
        settleRound()
        render()
    }

    private fun onDouble() {
        if (!game.canDouble()) return
        if (!bank.withdraw(game.bet.toLong())) {
            Toast.makeText(this, R.string.not_enough_money_double, Toast.LENGTH_SHORT).show()
            return
        }
        game.double()
        sound.play(SoundPlayer.FLIP)
        settleRound()
        render()
    }

    private fun settleRound() {
        if (game.phase != Phase.ROUND_OVER) return
        val payout = bank.settle(game.bet.toLong(), game.serverResult())
        applyBotResults()
        render()
        when (game.result) {
            RoundResult.BLACKJACK -> sound.play(SoundPlayer.BLACKJACK)
            RoundResult.WIN -> sound.play(SoundPlayer.WIN)
            RoundResult.PUSH -> sound.play(SoundPlayer.PUSH)
            else -> sound.play(SoundPlayer.LOSE)
        }
        val message = buildString {
            append(
                when (game.result) {
                    RoundResult.BLACKJACK -> getString(R.string.result_blackjack)
                    RoundResult.WIN -> getString(R.string.result_win)
                    RoundResult.PUSH -> getString(R.string.result_push)
                    RoundResult.LOSE -> getString(R.string.result_lose)
                    else -> getString(R.string.result_bust)
                }
            )
            append("\n")
            append(getString(R.string.payout_format, payout))
            if (game.botResults.isNotEmpty()) {
                append("\n\n")
                game.botResults.forEachIndexed { index, botResult ->
                    append(
                        getString(
                            R.string.bot_result_line,
                            index + 1,
                            resultLabel(botResult),
                            botBalances[index]
                        )
                    )
                    append("\n")
                }
            }
        }
        AlertDialog.Builder(this)
            .setMessage(message)
            .setPositiveButton(android.R.string.ok, null)
            .show()
    }

    private fun applyBotResults() {
        if (game.botHands.size != game.botResults.size) return
        game.botResults.forEachIndexed { index, botResult ->
            if (index >= botBalances.size) return@forEachIndexed
            botBalances[index] = (botBalances[index] + botDelta(BOT_BET, botResult))
                .coerceIn(0L, 10_000_000L)
        }
        saveBots()
    }

    private fun botDelta(bet: Int, result: RoundResult): Long = when (result) {
        RoundResult.WIN -> bet.toLong()
        RoundResult.BLACKJACK -> (bet * 1.5).toLong()
        RoundResult.LOSE -> -bet.toLong()
        RoundResult.BUST -> -bet.toLong()
        RoundResult.PUSH -> 0L
    }

    private fun resultLabel(result: RoundResult): String = when (result) {
        RoundResult.BLACKJACK -> getString(R.string.label_blackjack)
        RoundResult.WIN -> getString(R.string.label_win)
        RoundResult.PUSH -> getString(R.string.label_push)
        RoundResult.LOSE -> getString(R.string.label_lose)
        RoundResult.BUST -> getString(R.string.label_bust)
    }

    private fun render() {
        tvBalance.text = getString(R.string.balance_format, bank.balance)
        tvBet.text = getString(R.string.bet_format, bet)
        tvDealerScore.text = dealerScoreText()
        tvPlayerScore.text = getString(R.string.score_format, game.playerHand.score())
        tvStatus.text = statusText()
        btnSound.text = getString(if (sound.enabled) R.string.sound_icon_on else R.string.sound_icon_off)

        renderBots()

        dealerRow.removeAllViews()
        game.dealerHand.cards.forEachIndexed { index, card ->
            dealerRow.addView(makeCard(card, hideDealer(index)))
        }
        playerRow.removeAllViews()
        game.playerHand.cards.forEach { card ->
            playerRow.addView(makeCard(card, false))
        }

        val canConfigure = (game.phase == Phase.BET || game.phase == Phase.ROUND_OVER) && !busy
        btnDeal.isEnabled = game.canDeal() && !busy
        btnHit.isEnabled = game.canHit() && !busy
        btnStand.isEnabled = game.canHit() && !busy
        btnDouble.isEnabled = game.canDouble() && !busy
        btnBetMinus.isEnabled = canConfigure
        btnBetPlus.isEnabled = canConfigure
        playerButtons.forEachIndexed { index, button ->
            button.isEnabled = canConfigure
            button.alpha = if (players == index + 1) 1.0f else 0.45f
        }
    }

    private fun renderBots() {
        botsRow.removeAllViews()
        val botCount = if (game.phase == Phase.BET || game.phase == Phase.ROUND_OVER) {
            if (game.phase == Phase.BET || game.botHands.isEmpty()) players - 1 else game.botHands.size
        } else {
            game.botHands.size
        }
        repeat(botCount) { index ->
            botsRow.addView(makeBotBlock(index))
        }
    }

    private fun makeBotBlock(index: Int): View {
        val block = LinearLayout(this)
        block.orientation = LinearLayout.VERTICAL
        block.setPadding(0, 8, 0, 8)

        val hand = game.botHands.getOrNull(index)
        val title = TextView(this)
        val balance = botBalances.getOrNull(index) ?: BOT_START_BALANCE
        title.text = getString(
            R.string.bot_title,
            index + 1,
            balance
        ) + if (hand != null) " · " + getString(R.string.score_format, hand.score()) else ""
        title.setTextColor(resources.getColor(R.color.text_secondary, theme))
        title.textSize = 13f
        block.addView(title)

        val row = LinearLayout(this)
        row.orientation = LinearLayout.HORIZONTAL
        hand?.cards?.forEach { card ->
            row.addView(makeCard(card, false))
        }
        block.addView(row)
        return block
    }

    private fun hideDealer(index: Int): Boolean =
        game.phase == Phase.PLAYER_TURN && index == 1

    private fun dealerScoreText(): String =
        if (game.phase == Phase.PLAYER_TURN && game.dealerHand.cards.size > 1) {
            getString(R.string.score_format, game.dealerHand.cards[0].rank.value)
        } else {
            getString(R.string.score_format, game.dealerHand.score())
        }

    private fun statusText(): String = when {
        game.phase == Phase.BET -> getString(R.string.status_place_bet)
        game.phase == Phase.PLAYER_TURN -> getString(R.string.status_your_turn)
        game.phase == Phase.DEALER_TURN -> getString(R.string.status_dealer)
        game.result == RoundResult.BLACKJACK -> getString(R.string.result_blackjack)
        game.result == RoundResult.WIN -> getString(R.string.result_win)
        game.result == RoundResult.LOSE -> getString(R.string.result_lose)
        game.result == RoundResult.PUSH -> getString(R.string.result_push)
        game.result == RoundResult.BUST -> getString(R.string.result_bust)
        else -> getString(R.string.status_place_bet)
    }

    private fun makeCard(card: Card, hidden: Boolean): View {
        val view = CardView(this)
        view.card = if (hidden) null else card
        view.layoutParams = LinearLayout.LayoutParams(
            resources.getDimensionPixelSize(R.dimen.card_width),
            resources.getDimensionPixelSize(R.dimen.card_height)
        ).apply { marginEnd = resources.getDimensionPixelSize(R.dimen.card_gap) }
        return view
    }

    companion object {
        private const val MIN_BET = 10
        private const val MAX_BET = 10000
        private const val BET_STEP = 10
        private const val BOT_BET = 50
        private const val BOT_START_BALANCE = 1000L
        private const val KEY_PLAYERS = "players"
    }
}
