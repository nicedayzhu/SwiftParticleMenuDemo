using SwiftParticleBlackjackDemo;

static void Assert(bool condition, string message)
{
    if (!condition)
        throw new InvalidOperationException(message);
}

static BlackjackCard Card(int rank, BlackjackSuit suit = BlackjackSuit.Clubs) =>
    new(rank, suit);

static BlackjackGame Start(params BlackjackCard[] deck)
{
    var game = new BlackjackGame(deck);
    game.StartNewRound();
    return game;
}

var playerNatural = Start(
    Card(1, BlackjackSuit.Spades),
    Card(9),
    Card(13, BlackjackSuit.Hearts),
    Card(7));
Assert(
    playerNatural.Outcome == BlackjackOutcome.PlayerBlackjack,
    "a player-only natural must win immediately");

var bothNatural = Start(
    Card(1, BlackjackSuit.Spades),
    Card(1, BlackjackSuit.Hearts),
    Card(13, BlackjackSuit.Clubs),
    Card(12, BlackjackSuit.Diamonds));
Assert(
    bothNatural.Outcome == BlackjackOutcome.BlackjackPush,
    "simultaneous naturals must push");

var dealerNatural = Start(Card(10), Card(1), Card(8), Card(13));
Assert(
    dealerNatural.Outcome == BlackjackOutcome.DealerBlackjack,
    "a dealer-only natural must settle before player input");

var aceConversion = Start(Card(1), Card(5), Card(6), Card(9), Card(9));
Assert(
    aceConversion.PlayerScore == new BlackjackScore(17, true),
    "ace must initially count as 11 in a soft hand");
aceConversion.Hit();
Assert(
    aceConversion.PlayerScore == new BlackjackScore(16, false),
    "ace must convert from 11 to 1 before the hand busts");

var dealerSoft17 = Start(Card(10), Card(1), Card(8), Card(6), Card(2));
dealerSoft17.Stand();
Assert(
    dealerSoft17.DealerScore == new BlackjackScore(17, true),
    "dealer must recognize a soft 17");
Assert(
    dealerSoft17.DealerHand.Count == 2,
    "S17 rule requires the dealer to stand on soft 17");
Assert(
    dealerSoft17.Outcome == BlackjackOutcome.PlayerWin,
    "player 18 must beat dealer soft 17");

var dealerDraw = Start(Card(10), Card(9), Card(8), Card(6), Card(2));
dealerDraw.Stand();
Assert(
    dealerDraw.DealerHand.Count == 3 && dealerDraw.DealerScore.Total == 17,
    "dealer below 17 must draw until reaching the stand threshold");
Assert(
    dealerDraw.Outcome == BlackjackOutcome.PlayerWin,
    "player 18 must beat dealer 17 after the forced draw");

var playerHits21 = Start(
    Card(10), Card(10), Card(5), Card(6), Card(6), Card(2));
var cardTo21 = playerHits21.Hit();
Assert(cardTo21 == Card(6), "HIT must return the exact card used by the deal animation");
Assert(
    playerHits21.PlayerScore.Total == 21 &&
    playerHits21.DealerHand.Count == 3 &&
    playerHits21.Outcome == BlackjackOutcome.PlayerWin,
    "a player 21 must automatically resolve the dealer turn");

var playerBust = Start(
    Card(10), Card(10), Card(6), Card(6), Card(13), Card(2));
playerBust.Hit();
Assert(
    playerBust.Outcome == BlackjackOutcome.PlayerBust,
    "a total above 21 must immediately bust");
Assert(
    playerBust.DealerHand.Count == 2,
    "dealer must not draw after the player has already busted");
Assert(playerBust.Hit() is null, "settled rounds must reject further HIT actions");

var push = Start(Card(10), Card(10), Card(8), Card(8));
push.Stand();
Assert(push.Outcome == BlackjackOutcome.Push, "equal non-natural totals must push");

Console.WriteLine("Blackjack core smoke tests passed.");
