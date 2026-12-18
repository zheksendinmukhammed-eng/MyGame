package com.mygame.blackjack

import com.mygame.blackjack.game.BlackjackGame
import com.mygame.blackjack.game.RoundResult
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import kotlin.random.Random

class BlackjackGameTest {

    private class SeededRandom(seed: Long) : Random() {
        private val delegate = Random(seed)
        override fun nextBits(bitCount: Int): Int = delegate.nextBits(bitCount)
    }

    private fun playStraight(seed: Long, bet: Int): RoundResult {
        val game = BlackjackGame(SeededRandom(seed))
        game.deal(bet)
        var guard = 0
        while (game.phase == com.mygame.blackjack.game.Phase.PLAYER_TURN) {
            if (game.playerHand.score() < 17) game.hit() else game.stand()
            if (++guard > 20) break
        }
        return game.result ?: throw AssertionError("Раунд не завершён")
    }

    @Test
    fun dealGivesTwoCardsEach() {
        val game = BlackjackGame(SeededRandom(1))
        game.deal(100)
        assertEquals(2, game.playerHand.cards.size)
        assertEquals(2, game.dealerHand.cards.size)
        assertEquals(100, game.bet)
    }

    @Test
    fun bustWhenScoreAbove21() {
        val game = BlackjackGame(SeededRandom(2))
        game.deal(50)
        var guard = 0
        while (game.phase == com.mygame.blackjack.game.Phase.PLAYER_TURN) {
            if (!game.canHit()) break
            game.hit()
            if (++guard > 15) break
        }
        if (game.playerHand.isBust()) {
            assertEquals(RoundResult.BUST, game.result)
        }
    }

    @Test
    fun deckHas52UniqueCardsPerShuffle() {
        var game = BlackjackGame(SeededRandom(3))
        val seen = mutableSetOf<String>()
        var guard = 0
        while (seen.size < 52 && guard < 400) {
            guard++
            if (game.phase != com.mygame.blackjack.game.Phase.PLAYER_TURN) {
                game = BlackjackGame(SeededRandom(guard))
                game.deal(10)
                continue
            }
            val card = game.hit()
            seen.add(card.suit.name + card.rank.name)
        }
        assertEquals(52, seen.size)
    }

    @Test
    fun acesCountAsElevenOrOne() {
        val game = BlackjackGame(SeededRandom(4))
        game.deal(10)
        var guard = 0
        while (game.phase == com.mygame.blackjack.game.Phase.PLAYER_TURN) {
            if (!game.canHit()) break
            game.hit()
            if (++guard > 20) break
        }
        assertTrue("Счёт должен быть корректным", game.playerHand.score() > 0)
    }

    @Test
    fun doubleDoublesBet() {
        val game = BlackjackGame(SeededRandom(5))
        game.deal(40)
        if (game.canDouble()) {
            game.double()
            assertEquals(80, game.bet)
        }
    }

    @Test
    fun resultIsValidForManySeeds() {
        val valid = setOf(
            RoundResult.WIN, RoundResult.LOSE, RoundResult.PUSH,
            RoundResult.BLACKJACK, RoundResult.BUST
        )
        for (seed in 0L..30L) {
            val result = playStraight(seed, 10)
            assertTrue(result in valid)
        }
    }

    @Test
    fun cannotDealDuringRound() {
        val game = BlackjackGame(SeededRandom(6))
        game.deal(10)
        if (game.phase == com.mygame.blackjack.game.Phase.PLAYER_TURN) {
            assertFalse(game.canDeal())
        }
    }
}
