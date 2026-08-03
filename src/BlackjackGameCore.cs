namespace SwiftParticleBlackjackDemo;

internal sealed class BlackjackGame
{
    public const int MaximumVisibleCardsPerHand = 8;

    private readonly Random random;
    private readonly IReadOnlyList<BlackjackCard>? fixedDeck;
    private readonly List<BlackjackCard> deck = [];
    private int drawIndex;

    public BlackjackGame(Random random)
    {
        this.random = random;
    }

    internal BlackjackGame(params BlackjackCard[] fixedDeck)
    {
        random = Random.Shared;
        this.fixedDeck = fixedDeck;
    }

    public List<BlackjackCard> PlayerHand { get; } = [];
    public List<BlackjackCard> DealerHand { get; } = [];
    public BlackjackOutcome Outcome { get; private set; } = BlackjackOutcome.Playing;
    public bool IsPlaying => Outcome == BlackjackOutcome.Playing;
    public bool IsDealerHoleRevealed => !IsPlaying;
    public BlackjackScore PlayerScore => Evaluate(PlayerHand);
    public BlackjackScore DealerScore => Evaluate(DealerHand);
    public BlackjackScore VisibleDealerScore =>
        DealerHand.Count == 0
            ? default
            : Evaluate([DealerHand[0]]);

    public void StartNewRound()
    {
        BuildAndShuffleDeck();
        PlayerHand.Clear();
        DealerHand.Clear();
        Outcome = BlackjackOutcome.Playing;

        PlayerHand.Add(Draw());
        DealerHand.Add(Draw());
        PlayerHand.Add(Draw());
        DealerHand.Add(Draw());

        var playerBlackjack = PlayerScore.Total == 21;
        var dealerBlackjack = DealerScore.Total == 21;
        if (playerBlackjack && dealerBlackjack)
        {
            Outcome = BlackjackOutcome.BlackjackPush;
        }
        else if (playerBlackjack)
        {
            Outcome = BlackjackOutcome.PlayerBlackjack;
        }
        else if (dealerBlackjack)
        {
            Outcome = BlackjackOutcome.DealerBlackjack;
        }
    }

    public BlackjackCard? Hit()
    {
        if (!IsPlaying)
            return null;

        var card = Draw();
        PlayerHand.Add(card);
        var score = PlayerScore.Total;
        if (score > 21)
        {
            Outcome = BlackjackOutcome.PlayerBust;
        }
        else if (score == 21)
        {
            ResolveDealer();
        }

        return card;
    }

    public void Stand()
    {
        if (IsPlaying)
        {
            ResolveDealer();
        }
    }

    private void ResolveDealer()
    {
        // S17: the dealer stands on every 17, including a soft 17.
        while (DealerScore.Total < 17)
        {
            DealerHand.Add(Draw());
        }

        var dealerTotal = DealerScore.Total;
        var playerTotal = PlayerScore.Total;
        Outcome = dealerTotal > 21
            ? BlackjackOutcome.DealerBust
            : playerTotal > dealerTotal
                ? BlackjackOutcome.PlayerWin
                : playerTotal < dealerTotal
                    ? BlackjackOutcome.DealerWin
                    : BlackjackOutcome.Push;
    }

    private void BuildAndShuffleDeck()
    {
        deck.Clear();
        drawIndex = 0;
        if (fixedDeck is not null)
        {
            deck.AddRange(fixedDeck);
            return;
        }

        foreach (var suit in Enum.GetValues<BlackjackSuit>())
        {
            for (var rank = 1; rank <= 13; rank++)
            {
                deck.Add(new BlackjackCard(rank, suit));
            }
        }

        for (var index = deck.Count - 1; index > 0; index--)
        {
            var swapIndex = random.Next(index + 1);
            (deck[index], deck[swapIndex]) = (deck[swapIndex], deck[index]);
        }
    }

    private BlackjackCard Draw()
    {
        if (drawIndex >= deck.Count)
        {
            throw new InvalidOperationException("The blackjack deck is empty.");
        }

        return deck[drawIndex++];
    }

    private static BlackjackScore Evaluate(IReadOnlyList<BlackjackCard> hand)
    {
        var total = 0;
        var aces = 0;
        foreach (var card in hand)
        {
            if (card.Rank == 1)
            {
                aces++;
                total += 11;
            }
            else
            {
                total += Math.Min(card.Rank, 10);
            }
        }

        var isSoft = aces > 0;
        while (total > 21 && aces > 0)
        {
            total -= 10;
            aces--;
        }

        return new BlackjackScore(total, isSoft && aces > 0);
    }
}

internal readonly record struct BlackjackCard(int Rank, BlackjackSuit Suit)
{
    public int Sequence => ((int)Suit * 13) + (Rank - 1);

    public string ShortName
    {
        get
        {
            var rank = Rank switch
            {
                1 => "A",
                11 => "J",
                12 => "Q",
                13 => "K",
                _ => Rank.ToString()
            };
            var suit = Suit switch
            {
                BlackjackSuit.Clubs => "♣",
                BlackjackSuit.Diamonds => "♦",
                BlackjackSuit.Hearts => "♥",
                BlackjackSuit.Spades => "♠",
                _ => "?"
            };
            return rank + suit;
        }
    }
}

internal readonly record struct BlackjackScore(int Total, bool IsSoft);

internal enum BlackjackSuit
{
    Clubs,
    Diamonds,
    Hearts,
    Spades
}

internal enum BlackjackOutcome
{
    Playing,
    PlayerBlackjack,
    DealerBlackjack,
    BlackjackPush,
    PlayerBust,
    DealerBust,
    PlayerWin,
    DealerWin,
    Push
}
