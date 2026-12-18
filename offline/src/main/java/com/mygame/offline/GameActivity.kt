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
    private val game = BlackjackGame()

    private lateinit var tvBalance: TextView
    private lateinit var tvBet: TextView
    private lateinit var tvDealerScore: TextView
    private lateinit var tvPlayerScore: TextView
    private lateinit var tvStatus: TextView
    private lateinit var dealerRow: LinearLayout
    private lateinit var playerRow: LinearLayout
    private lateinit var btnDeal: Button
    private lateinit var btnHit: Button
    private lateinit var btnStand: Button
    private lateinit var btnDouble: Button
    private lateinit var btnBetMinus: Button
    private lateinit var btnBetPlus: Button

    private var bet = MIN_BET
    private var settled = true
    private var busy = false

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
        btnDeal = findViewById(R.id.btnDeal)
        btnHit = findViewById(R.id.btnHit)
        btnStand = findViewById(R.id.btnStand)
        btnDouble = findViewById(R.id.btnDouble)
        btnBetMinus = findViewById(R.id.btnBetMinus)
        btnBetPlus = findViewById(R.id.btnBetPlus)

        findViewById<Button>(R.id.btnBank).setOnClickListener {
            startActivity(Intent(this, BankActivity::class.java))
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

    private fun changeBet(delta: Int) {
        if (game.phase != Phase.BET && game.phase != Phase.ROUND_OVER) return
        bet = (bet + delta).coerceIn(MIN_BET, MAX_BET)
        render()
    }

    private fun startRound() {
        if (!bank.withdraw(bet.toLong())) {
            Toast.makeText(this, R.string.not_enough_money, Toast.LENGTH_LONG).show()
            return
        }
        game.deal(bet)
        settled = game.phase == Phase.ROUND_OVER
        render()
        if (settled) settleRound()
    }

    private fun onHit() {
        if (!game.canHit()) return
        game.hit()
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
        render()
        settleRound()
    }

    private fun settleRound() {
        if (settled) return
        settled = true
        val payout = bank.settle(game.bet.toLong(), game.serverResult())
        render()
        val message = when (game.result) {
            RoundResult.BLACKJACK -> getString(R.string.result_blackjack)
            RoundResult.WIN -> getString(R.string.result_win)
            RoundResult.PUSH -> getString(R.string.result_push)
            RoundResult.LOSE -> getString(R.string.result_lose)
            else -> getString(R.string.result_bust)
        } + "\n" + getString(R.string.payout_format, payout)
        AlertDialog.Builder(this)
            .setMessage(message)
            .setPositiveButton(android.R.string.ok, null)
            .show()
    }

    private fun render() {
        tvBalance.text = getString(R.string.balance_format, bank.balance)
        tvBet.text = getString(R.string.bet_format, bet)
        tvDealerScore.text = dealerScoreText()
        tvPlayerScore.text = getString(R.string.score_format, game.playerHand.score())
        tvStatus.text = statusText()

        dealerRow.removeAllViews()
        game.dealerHand.cards.forEachIndexed { index, card ->
            dealerRow.addView(makeCard(card, hideDealer(index)))
        }
        playerRow.removeAllViews()
        game.playerHand.cards.forEach { card ->
            playerRow.addView(makeCard(card, false))
        }

        btnDeal.isEnabled = game.canDeal() && !busy
        btnHit.isEnabled = game.canHit() && !busy
        btnStand.isEnabled = game.canHit() && !busy
        btnDouble.isEnabled = game.canDouble() && !busy
        btnBetMinus.isEnabled = (game.phase == Phase.BET || game.phase == Phase.ROUND_OVER) && !busy
        btnBetPlus.isEnabled = btnBetMinus.isEnabled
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
    }
}
