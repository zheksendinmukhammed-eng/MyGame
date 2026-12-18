package com.mygame.blackjack.game

import kotlin.random.Random

enum class Phase { BET, PLAYER_TURN, DEALER_TURN, ROUND_OVER }

enum class RoundResult { WIN, LOSE, PUSH, BLACKJACK, BUST }

class BlackjackGame(random: Random = Random.Default) {

    private val deck = Deck(random)
    val playerHand = Hand()
    val dealerHand = Hand()

    var phase: Phase = Phase.BET
        private set
    var bet: Int = 0
        private set
    var result: RoundResult? = null
        private set

    fun canDeal(): Boolean = phase == Phase.BET || phase == Phase.ROUND_OVER

    fun deal(betAmount: Int) {
        require(betAmount > 0) { "Ставка должна быть больше нуля" }
        phase = Phase.PLAYER_TURN
        bet = betAmount
        result = null
        playerHand.cards.clear()
        dealerHand.cards.clear()
        playerHand.add(deck.deal())
        dealerHand.add(deck.deal())
        playerHand.add(deck.deal())
        dealerHand.add(deck.deal())
        if (playerHand.isBlackjack() || dealerHand.isBlackjack()) {
            finishRound()
        }
    }

    fun canHit(): Boolean = phase == Phase.PLAYER_TURN

    fun hit(): Card {
        check(phase == Phase.PLAYER_TURN) { "Сейчас нельзя взять карту" }
        val card = deck.deal()
        playerHand.add(card)
        if (playerHand.isBust()) finishRound()
        return card
    }

    fun canDouble(): Boolean =
        phase == Phase.PLAYER_TURN && playerHand.cards.size == 2 && playerHand.score() < 21

    fun double(): Card {
        check(canDouble()) { "Сейчас нельзя удвоить" }
        bet *= 2
        val card = deck.deal()
        playerHand.add(card)
        if (playerHand.isBust()) finishRound() else dealerTurn()
        return card
    }

    fun stand() {
        check(phase == Phase.PLAYER_TURN) { "Сейчас нельзя остановиться" }
        dealerTurn()
    }

    private fun dealerTurn() {
        phase = Phase.DEALER_TURN
        while (dealerHand.score() < 17) {
            dealerHand.add(deck.deal())
        }
        finishRound()
    }

    private fun finishRound() {
        phase = Phase.ROUND_OVER
        result = when {
            playerHand.isBust() -> RoundResult.BUST
            playerHand.isBlackjack() && !dealerHand.isBlackjack() -> RoundResult.BLACKJACK
            dealerHand.isBust() -> RoundResult.WIN
            playerHand.score() > dealerHand.score() -> RoundResult.WIN
            playerHand.score() < dealerHand.score() -> RoundResult.LOSE
            else -> RoundResult.PUSH
        }
    }

    fun serverResult(): String = when (result) {
        RoundResult.BLACKJACK -> "blackjack"
        RoundResult.WIN -> "win"
        RoundResult.PUSH -> "push"
        else -> "lose"
    }
}
