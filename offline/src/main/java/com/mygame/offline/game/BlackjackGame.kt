package com.mygame.offline.game

import kotlin.random.Random

enum class Phase { BET, PLAYER_TURN, DEALER_TURN, ROUND_OVER }

enum class RoundResult { WIN, LOSE, PUSH, BLACKJACK, BUST }

class BlackjackGame(random: Random = Random.Default) {

    private val deck = Deck(random)
    val playerHand = Hand()
    val dealerHand = Hand()
    private val botHandsInternal = mutableListOf<Hand>()

    val botHands: List<Hand> get() = botHandsInternal

    var phase: Phase = Phase.BET
        private set
    var bet: Int = 0
        private set
    var result: RoundResult? = null
        private set
    private val botResultsInternal = mutableListOf<RoundResult>()

    val botResults: List<RoundResult> get() = botResultsInternal

    fun canDeal(): Boolean = phase == Phase.BET || phase == Phase.ROUND_OVER

    fun deal(betAmount: Int, bots: Int = 0) {
        require(betAmount > 0) { "Ставка должна быть больше нуля" }
        require(bots in 0..MAX_BOTS) { "Неверное число ботов" }
        phase = Phase.PLAYER_TURN
        bet = betAmount
        result = null
        playerHand.cards.clear()
        dealerHand.cards.clear()
        botHandsInternal.clear()
        botResultsInternal.clear()
        repeat(bots) { botHandsInternal.add(Hand()) }
        repeat(bots) { botResultsInternal.add(RoundResult.PUSH) }
        repeat(2) {
            playerHand.add(deck.deal())
            botHandsInternal.forEach { it.add(deck.deal()) }
            dealerHand.add(deck.deal())
        }
        if (playerHand.isBlackjack() || dealerHand.isBlackjack()) {
            playOut()
        }
    }

    fun canHit(): Boolean = phase == Phase.PLAYER_TURN

    fun hit(): Card {
        check(phase == Phase.PLAYER_TURN) { "Сейчас нельзя взять карту" }
        val card = deck.deal()
        playerHand.add(card)
        if (playerHand.isBust()) playOut()
        return card
    }

    fun canDouble(): Boolean =
        phase == Phase.PLAYER_TURN && playerHand.cards.size == 2 && playerHand.score() < 21

    fun double(): Card {
        check(canDouble()) { "Сейчас нельзя удвоить" }
        bet *= 2
        val card = deck.deal()
        playerHand.add(card)
        if (playerHand.isBust()) playOut() else playOut()
        return card
    }

    fun stand() {
        check(phase == Phase.PLAYER_TURN) { "Сейчас нельзя остановиться" }
        playOut()
    }

    private fun playOut() {
        phase = Phase.DEALER_TURN
        for (hand in botHandsInternal) {
            while (hand.score() < 17) {
                hand.add(deck.deal())
            }
        }
        while (dealerHand.score() < 17) {
            dealerHand.add(deck.deal())
        }
        finishRound()
    }

    private fun finishRound() {
        phase = Phase.ROUND_OVER
        botResultsInternal.clear()
        for (hand in botHandsInternal) {
            botResultsInternal.add(handResult(hand))
        }
        result = handResult(playerHand)
    }

    private fun handResult(hand: Hand): RoundResult = when {
        hand.isBust() -> RoundResult.BUST
        hand.isBlackjack() && !dealerHand.isBlackjack() -> RoundResult.BLACKJACK
        dealerHand.isBust() -> RoundResult.WIN
        hand.score() > dealerHand.score() -> RoundResult.WIN
        hand.score() < dealerHand.score() -> RoundResult.LOSE
        else -> RoundResult.PUSH
    }

    fun serverResult(): String = when (result) {
        RoundResult.BLACKJACK -> "blackjack"
        RoundResult.WIN -> "win"
        RoundResult.PUSH -> "push"
        else -> "lose"
    }

    companion object {
        const val MAX_BOTS = 2
    }
}
