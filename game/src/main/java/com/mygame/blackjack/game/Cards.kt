package com.mygame.blackjack.game

import kotlin.random.Random

enum class Suit { SPADES, HEARTS, DIAMONDS, CLUBS }

enum class Rank(val display: String, val value: Int) {
    TWO("2", 2), THREE("3", 3), FOUR("4", 4), FIVE("5", 5), SIX("6", 6),
    SEVEN("7", 7), EIGHT("8", 8), NINE("9", 9), TEN("10", 10),
    JACK("J", 10), QUEEN("Q", 10), KING("K", 10), ACE("A", 11)
}

data class Card(val suit: Suit, val rank: Rank) {
    val isRed: Boolean get() = suit == Suit.HEARTS || suit == Suit.DIAMONDS
    val suitSymbol: String
        get() = when (suit) {
            Suit.SPADES -> "\u2660"
            Suit.HEARTS -> "\u2665"
            Suit.DIAMONDS -> "\u2666"
            Suit.CLUBS -> "\u2663"
        }
}

class Deck(random: Random = Random.Default) {
    private val cards = mutableListOf<Card>()

    init {
        for (suit in Suit.values()) {
            for (rank in Rank.values()) {
                cards.add(Card(suit, rank))
            }
        }
        shuffle(random)
    }

    fun shuffle(random: Random = Random.Default) {
        for (i in cards.size - 1 downTo 1) {
            val j = random.nextInt(i + 1)
            cards[i] = cards[j].also { cards[j] = cards[i] }
        }
    }

    fun deal(): Card {
        if (cards.isEmpty()) {
            for (suit in Suit.values()) for (rank in Rank.values()) cards.add(Card(suit, rank))
        }
        return cards.removeAt(cards.size - 1)
    }
}

class Hand {
    val cards = mutableListOf<Card>()

    fun add(card: Card) {
        cards.add(card)
    }

    fun score(): Int {
        var total = 0
        var aces = 0
        for (card in cards) {
            total += card.rank.value
            if (card.rank == Rank.ACE) aces++
        }
        while (total > 21 && aces > 0) {
            total -= 10
            aces--
        }
        return total
    }

    fun isBlackjack(): Boolean = cards.size == 2 && score() == 21

    fun isBust(): Boolean = score() > 21
}
