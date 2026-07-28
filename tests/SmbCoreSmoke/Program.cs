using SwiftParticleMenuDemo.Smb;

static void Assert(bool condition, string message)
{
    if (!condition)
        throw new InvalidOperationException(message);
}

var campaign = SmbCampaign.CreateDevelopmentCampaign();
var game = new SmbGame(campaign);
Assert(game.State == SmbGameState.Ready, "new game must begin ready");
Assert(game.Lives == 3, "new game must begin with three lives");

var sawSmallJumpSoundEvent = false;
for (var frame = 0; frame < 30; frame++)
{
    game.Step(new SmbInput(
        Right: true,
        Jump: frame is >= 10 and < 25,
        Run: true));
    sawSmallJumpSoundEvent |= game.Events.Any(
        gameEvent =>
            gameEvent.Kind == SmbEventKind.Jump &&
            gameEvent.Value == (int)SmbPlayerPower.Small);
}

Assert(game.Frame == 30, "fixed step frame counter drifted");
Assert(game.PlayerX > 2 * SmbGame.TileSubpixels, "player did not move right");
Assert(game.State == SmbGameState.Running, "initial movement caused an early death");
Assert(sawSmallJumpSoundEvent, "small-player jump sound event was not emitted");

var pauseGame = new SmbGame(campaign);
pauseGame.Step(new SmbInput());
pauseGame.Step(new SmbInput(Pause: true));
Assert(pauseGame.State == SmbGameState.Paused, "pause input did not pause the game");
Assert(
    pauseGame.Events.Any(gameEvent => gameEvent.Kind == SmbEventKind.PauseToggled),
    "pause sound event was not emitted");

var snapshot = game.BuildRenderSnapshot();
Assert(snapshot.Tiles.GetLength(0) == 16, "renderer must receive 16 visible tile columns");
Assert(snapshot.Tiles.GetLength(1) == 15, "renderer must receive 15 tile rows");
Assert(snapshot.Actors.Count > 0, "renderer snapshot must include the player");
var bufferedSnapshot = game.BuildRenderSnapshot(17, 15);
Assert(
    bufferedSnapshot.Tiles.GetLength(0) == 17,
    "pixel scrolling requires one entering tile buffer column");

const int edgeBaseSequenceCount = 144;
const int edgeBaseSequence = 27;
const int transparentTileSequence = 0;
var leftEdgeSequences =
    new int[edgeBaseSequenceCount * SmbGame.TilePixels];
var rightEdgeSequences =
    new int[edgeBaseSequenceCount * SmbGame.TilePixels];
leftEdgeSequences[edgeBaseSequence * SmbGame.TilePixels] =
    edgeBaseSequence;
leftEdgeSequences[
    edgeBaseSequence * SmbGame.TilePixels + 15] = 901;
rightEdgeSequences[
    edgeBaseSequence * SmbGame.TilePixels] =
    transparentTileSequence;
rightEdgeSequences[
    edgeBaseSequence * SmbGame.TilePixels + 1] = 902;
rightEdgeSequences[
    edgeBaseSequence * SmbGame.TilePixels + 15] = 903;
Assert(
    SmbTileEdgeClip.ResolveSequence(
        edgeBaseSequence,
        edgeBaseSequenceCount,
        0,
        0,
        transparentTileSequence,
        leftEdgeSequences,
        rightEdgeSequences) == edgeBaseSequence,
    "left edge must remain unclipped at a tile boundary");
Assert(
    SmbTileEdgeClip.ResolveSequence(
        edgeBaseSequence,
        edgeBaseSequenceCount,
        0,
        15,
        transparentTileSequence,
        leftEdgeSequences,
        rightEdgeSequences) == 901,
    "left edge must select the 15-pixel pre-clipped frame");
Assert(
    SmbTileEdgeClip.ResolveSequence(
        edgeBaseSequence,
        edgeBaseSequenceCount,
        16,
        0,
        transparentTileSequence,
        leftEdgeSequences,
        rightEdgeSequences) == transparentTileSequence,
    "right buffer must be transparent at a tile boundary");
Assert(
    SmbTileEdgeClip.ResolveSequence(
        edgeBaseSequence,
        edgeBaseSequenceCount,
        16,
        1,
        transparentTileSequence,
        leftEdgeSequences,
        rightEdgeSequences) == 902,
    "right edge must select the one-pixel visible frame");
Assert(
    SmbTileEdgeClip.ResolveSequence(
        edgeBaseSequence,
        edgeBaseSequenceCount,
        16,
        15,
        transparentTileSequence,
        leftEdgeSequences,
        rightEdgeSequences) == 903,
    "right edge must select the 15-pixel visible frame");
Assert(
    SmbTileEdgeClip.ResolveSequence(
        edgeBaseSequence,
        edgeBaseSequenceCount,
        8,
        9,
        transparentTileSequence,
        leftEdgeSequences,
        rightEdgeSequences) == edgeBaseSequence,
    "interior tile sequences must not be remapped");

const string json = """
{
  "schemaVersion": 1,
  "levels": [
    {
      "id": "json-test",
      "spawnX": 2,
      "spawnY": 11,
      "goalX": 18,
      "timeLimitSeconds": 60,
      "rows": [
        "....................",
        "....................",
        "..................F.",
        "..................F.",
        "..................F.",
        "..................F.",
        "..................F.",
        "..................F.",
        "..................F.",
        "........?.........F.",
        "..................F.",
        "..................F.",
        "..................F.",
        "####################",
        "####################"
      ],
      "enemies": [{ "type": "goomba", "x": 8, "y": 12 }]
    }
  ]
}
""";
var parsed = SmbCampaign.LoadJson(json);
Assert(parsed.Levels.Count == 1, "campaign JSON did not load");
Assert(parsed.Levels[0].Width == 20, "campaign width was not preserved");

var checkedInCampaignPath = Path.GetFullPath(
    Path.Combine(
        AppContext.BaseDirectory,
        "..", "..", "..", "..", "..",
        "smb_campaign.json"));
Assert(File.Exists(checkedInCampaignPath), "checked-in campaign file was not found");
var checkedInCampaign = SmbCampaign.LoadJson(
    File.ReadAllText(checkedInCampaignPath));
Assert(checkedInCampaign.Levels.Count > 0, "checked-in campaign contains no levels");

var localCampaignPath = Path.GetFullPath(
    Path.Combine(
        AppContext.BaseDirectory,
        "..", "..", "..", "..", "..",
        "smb_campaign.local.json"));
if (File.Exists(localCampaignPath))
{
    var localCampaign = SmbCampaign.LoadJson(
        File.ReadAllText(localCampaignPath));
    var world11 = localCampaign.Levels[0];
    Assert(world11.Id == "1-1", "private campaign must begin at WORLD 1-1");
    Assert(world11.Width == 223, "WORLD 1-1 metatile width changed");
    Assert(world11.Height == 15, "WORLD 1-1 HUD padding changed");
    Assert(
        world11.GoalX / SmbGame.TileSubpixels == 198,
        "WORLD 1-1 flag position changed");
    Assert(world11.EnemySpawns.Count == 17, "WORLD 1-1 enemy expansion changed");
    Assert(
        world11.EnemySpawns[0].X / SmbGame.TileSubpixels == 22,
        "WORLD 1-1 first Goomba lost the initial NES screen offset");
    Assert(
        world11.Tiles[0, 13].Kind == SmbTileKind.Ground &&
        world11.Tiles[0, 13].FrameKey == "overworld:84",
        "WORLD 1-1 ground lost its exact metatile frame");
    Assert(
        world11.Tiles[64, 8].Kind == SmbTileKind.HiddenOneUp &&
        world11.Tiles[64, 8].FrameKey is null &&
        world11.Tiles[64, 8].Contents == SmbBlockContents.OneUp,
        "WORLD 1-1 invisible 1UP block contract changed");
    Assert(
        world11.Tiles[94, 9].Contents == SmbBlockContents.MultiCoin &&
        world11.Tiles[94, 9].UsesRemaining == 10,
        "WORLD 1-1 multi-coin brick contract changed");
    Assert(
        world11.Tiles[101, 9].Contents == SmbBlockContents.Star,
        "WORLD 1-1 star brick contract changed");

    var idleWorld11 = new SmbGame(localCampaign);
    for (var frame = 0; frame < 300; frame++)
        idleWorld11.Step(new SmbInput());
    Assert(
        idleWorld11.State == SmbGameState.Running &&
        idleWorld11.Lives == 3,
        "WORLD 1-1 must not kill an idle player during the opening screen");
    var groundedSnapshot = idleWorld11.BuildRenderSnapshot();
    var playerCarrier = groundedSnapshot.Actors[0];
    Assert(
        Math.Abs(
            playerCarrier.Y +
            SmbGame.ActorCarrierPixels -
            13 * SmbGame.TilePixels) < 0.01f,
        "player sprite carrier bottom must align with the WORLD 1-1 ground");
}

var deterministicA = new SmbGame(campaign);
var deterministicB = new SmbGame(campaign);
for (var frame = 0; frame < 600; frame++)
{
    var input = new SmbInput(
        Left: frame % 240 >= 180,
        Right: frame % 240 < 180,
        Jump: frame % 90 is >= 10 and < 30,
        Run: frame % 120 < 80,
        Fire: frame % 50 == 0);
    deterministicA.Step(input);
    deterministicB.Step(input);
}
Assert(deterministicA.PlayerX == deterministicB.PlayerX, "horizontal simulation is nondeterministic");
Assert(deterministicA.PlayerY == deterministicB.PlayerY, "vertical simulation is nondeterministic");
Assert(deterministicA.Score == deterministicB.Score, "score simulation is nondeterministic");
Assert(deterministicA.State == deterministicB.State, "state simulation is nondeterministic");

Console.WriteLine(
    $"SMB core smoke tests passed: frame={game.Frame}, " +
    $"x={game.PlayerX / (float)SmbGame.SubpixelsPerPixel:F2}, " +
    $"state={game.State}, actors={snapshot.Actors.Count}.");
