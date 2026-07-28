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
      "enemies": []
    }
  ]
}
""";
var parsed = SmbCampaign.LoadJson(json);
Assert(parsed.Levels.Count == 1, "campaign JSON did not load");
Assert(parsed.Levels[0].Width == 20, "campaign width was not preserved");

var courseClearGame = new SmbGame(parsed);
var sawLevelCompleted = false;
for (var frame = 0;
    frame < 1200 && courseClearGame.State != SmbGameState.LevelComplete;
    frame++)
{
    courseClearGame.Step(new SmbInput(Right: true, Run: true));
    sawLevelCompleted |= courseClearGame.Events.Any(
        gameEvent => gameEvent.Kind == SmbEventKind.LevelCompleted);
}
Assert(
    courseClearGame.State == SmbGameState.LevelComplete,
    "running through the goal did not begin the course-clear sequence");
Assert(
    courseClearGame.CourseClearPhase == SmbCourseClearPhase.FlagSlide,
    "course clear must begin by sliding down the flagpole");
Assert(sawLevelCompleted, "flagpole sound event was not emitted");
var flagpoleSnapshot = courseClearGame.BuildRenderSnapshot();
Assert(
    flagpoleSnapshot.Actors.Any(
        actor => actor.Sprite == SmbSpriteKey.GoalFlag),
    "course-clear snapshot did not include the descending goal flag");
Assert(
    flagpoleSnapshot.Actors.Any(
        actor => actor.Sprite is
            SmbSpriteKey.PlayerSmallFlagpole1 or
            SmbSpriteKey.PlayerSmallFlagpole2),
    "course-clear snapshot did not include Mario on the flagpole");
Assert(
    flagpoleSnapshot.Actors.Any(
        actor => actor.Sprite is
            SmbSpriteKey.Score100 or
            SmbSpriteKey.Score400 or
            SmbSpriteKey.Score800 or
            SmbSpriteKey.Score2000 or
            SmbSpriteKey.Score5000),
    "flagpole score popup was not rendered");

var courseClearPhases = new HashSet<SmbCourseClearPhase>();
var sawTimeBonusTick = false;
for (var frame = 0;
    frame < 1800 && !courseClearGame.CourseClearSummaryVisible;
    frame++)
{
    courseClearPhases.Add(courseClearGame.CourseClearPhase);
    courseClearGame.Step(new SmbInput());
    sawTimeBonusTick |= courseClearGame.Events.Any(
        gameEvent => gameEvent.Kind == SmbEventKind.TimeBonusTick);
}
Assert(
    courseClearGame.CourseClearSummaryVisible,
    "single-level campaign did not reach its replayable course-clear card");
Assert(
    courseClearPhases.Contains(SmbCourseClearPhase.Turn) &&
    courseClearPhases.Contains(SmbCourseClearPhase.CastleWalk) &&
    courseClearPhases.Contains(SmbCourseClearPhase.TimeBonus) &&
    courseClearPhases.Contains(SmbCourseClearPhase.CastleFlag) &&
    courseClearPhases.Contains(SmbCourseClearPhase.OutroDelay),
    "course-clear sequence skipped an original-game phase");
Assert(sawTimeBonusTick, "remaining time was not converted into score");
Assert(
    courseClearGame.TimeSeconds == 0 &&
    courseClearGame.CourseClearTimeBonusScore > 0,
    "course-clear time bonus did not settle");
var settlementSnapshot = courseClearGame.BuildRenderSnapshot();
Assert(
    settlementSnapshot.CourseClear.SummaryVisible &&
    settlementSnapshot.Actors.Count == 0,
    "settlement card must hide the completed level actors");
var firstGoalTime = courseClearGame.CourseClearTimeBonusScore / 50;
courseClearGame.Step(new SmbInput(Restart: true));
Assert(
    courseClearGame.State == SmbGameState.Ready &&
    !courseClearGame.CourseClearSummaryVisible,
    "R did not restart from the course-clear card");

var fireworkTimeAdjustment = (1 - firstGoalTime % 10 + 10) % 10;
var fireworkCampaign = SmbCampaign.LoadJson(
    json.Replace(
        "\"timeLimitSeconds\": 60",
        $"\"timeLimitSeconds\": {60 + fireworkTimeAdjustment}",
        StringComparison.Ordinal));
var fireworkGame = new SmbGame(fireworkCampaign);
for (var frame = 0;
    frame < 1200 && fireworkGame.State != SmbGameState.LevelComplete;
    frame++)
{
    fireworkGame.Step(new SmbInput(Right: true, Run: true));
}
Assert(
    fireworkGame.CourseClearTimeBonusScore / 50 % 10 == 1,
    "firework branch setup did not preserve the original time-tail rule");
var sawFirework = false;
for (var frame = 0; frame < 1800 && !sawFirework; frame++)
{
    fireworkGame.Step(new SmbInput());
    sawFirework = fireworkGame.Events.Any(
        gameEvent => gameEvent.Kind == SmbEventKind.Firework);
}
Assert(sawFirework, "time tail 1 did not emit the original firework event");
Assert(
    fireworkGame.BuildRenderSnapshot().Actors.Any(
        actor => actor.Sprite == SmbSpriteKey.Firework1),
    "firework event did not expose its first animation frame");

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
