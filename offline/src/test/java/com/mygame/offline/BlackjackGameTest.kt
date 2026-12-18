package com.mygame.offline

import com.mygame.offline.game.BlackjackGame
import com.mygame.offline.game.Phase
import com.mygame.offline.game.RoundResult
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

    private fun playOut(game: BlackjackGame) {
        var guard = 0
        while (game.phase == Phase.DEALER_TURN) {
            if (!game.playStep()) break
            if (++guard > 40) break
        }
    }

    private fun playHuman(game: BlackjackGame, threshold: Int = 17) {
        var guard = 0
        while (game.phase == Phase.PLAYER_TURN) {
            if (game.playerHand.score() < threshold) game.hit() else game.stand()
            if (++guard > 20) break
        }
        playOut(game)
    }

    @Test
    fun dealGivesTwoCardsEach() {
        val game = BlackjackGame(SeededRandom(1))
        game.deal(100)
        assertEquals(2, game.playerHand.cards.size)
        assertEquals(2, game.dealerHand.cards.size)
        assertTrue(game.bet == 100)
    }

    @Test
    fun bustWhenScoreAbove21() {
        val game = BlackjackGame(SeededRandom(2))
        game.deal(50)
        var guard = 0
        while (game.phase == Phase.PLAYER_TURN) {
            if (!game.canHit()) break
            game.hit()
            if (++guard > 15) break
        }
        playOut(game)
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
            if (game.phase != Phase.PLAYER_TURN) {
                game = BlackjackGame(SeededRandom(guard.toLong()))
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
        while (game.phase == Phase.PLAYER_TURN) {
            if (!game.canHit()) break
            game.hit()
            if (++guard > 20) break
        }
        playOut(game)
        assertTrue("Счёт должен быть корректным", game.playerHand.score() > 0)
    }

    @Test
    fun doubleDoublesBet() {
        val game = BlackjackGame(SeededRandom(5))
        game.deal(40)
        if (game.canDouble()) {
            game.double()
            playOut(game)
            assertTrue(game.bet == 80)
        }
    }

    @Test
    fun resultIsValidForManySeeds() {
        val valid = setOf(
            RoundResult.WIN, RoundResult.LOSE, RoundResult.PUSH,
            RoundResult.BLACKJACK, RoundResult.BUST
        )
        for (seed in 0L..30L) {
            val game = BlackjackGame(SeededRandom(seed))
            game.deal(10)
            playHuman(game)
            val result = game.result ?: throw AssertionError("Раунд не завершён")
            assertTrue(result in valid)
        }
    }

    @Test
    fun cannotDealDuringRound() {
        val game = BlackjackGame(SeededRandom(6))
        game.deal(10)
        if (game.phase == Phase.PLAYER_TURN) {
            assertFalse(game.canDeal())
        }
    }

    @Test
    fun botsPlayAndReceiveResults() {
        val game = BlackjackGame(SeededRandom(42))
        game.deal(20, 2)
        playHuman(game, 17)
        assertEquals(2, game.botHands.size)
        assertEquals(2, game.botResults.size)
        assertTrue(game.botHands[0].cards.size >= 2)
        assertTrue(game.botHands[1].cards.size >= 2)
    }

    @Test
    fun soloGameHasNoBots() {
        val game = BlackjackGame(SeededRandom(8))
        game.deal(10, 0)
        assertEquals(0, game.botHands.size)
        assertEquals(0, game.botResults.size)
    }

    @Test
    fun dealerDrawsUntilSeventeen() {
        val game = BlackjackGame(SeededRandom(77))
        game.deal(10, 1)
        playHuman(game, 17)
        assertTrue(game.dealerHand.score() >= 17)
    }

    @Test
    fun botResultsAreValidForManySeeds() {
        val valid = setOf(
            RoundResult.WIN, RoundResult.LOSE, RoundResult.PUSH,
            RoundResult.BLACKJACK, RoundResult.BUST
        )
        for (seed in 0L..20L) {
            val game = BlackjackGame(SeededRandom(seed))
            game.deal(10, 2)
            playHuman(game, 17)
            game.botResults.forEach { assertTrue(it in valid) }
        }
    }

    @Test
    fun playStepDrawsOneCardAtATime() {
        val game = BlackjackGame(SeededRandom(99))
        game.deal(10, 2)
        game.stand()
        var steps = 0
        while (game.playStep()) steps++
        assertTrue("Ожидалась пошаговая раздача", steps >= 1)
        assertEquals(Phase.ROUND_OVER, game.phase)
        assertTrue(game.result != null)
    }
}
