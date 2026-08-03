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
var compactBaseSequences =
    Enumerable.Range(0, edgeBaseSequenceCount).ToArray();
compactBaseSequences[edgeBaseSequence] = 777;
leftEdgeSequences[edgeBaseSequence * SmbGame.TilePixels] =
    compactBaseSequences[edgeBaseSequence];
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
        compactBaseSequences,
        leftEdgeSequences,
        rightEdgeSequences) == compactBaseSequences[edgeBaseSequence],
    "left edge must remain unclipped at a tile boundary");
Assert(
    SmbTileEdgeClip.ResolveSequence(
        edgeBaseSequence,
        edgeBaseSequenceCount,
        0,
        15,
        transparentTileSequence,
        compactBaseSequences,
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
        compactBaseSequences,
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
        compactBaseSequences,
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
        compactBaseSequences,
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
        compactBaseSequences,
        leftEdgeSequences,
        rightEdgeSequences) == compactBaseSequences[edgeBaseSequence],
    "interior tile sequences must use the compact atlas mapping");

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
    Assert(
        localCampaign.Levels.Count == 32,
        "private campaign must contain all 32 main courses");
    Assert(
        localCampaign.Areas.Count == 45,
        "private campaign must include all 13 auxiliary areas");
    for (var world = 1; world <= 8; world++)
    {
        for (var stage = 1; stage <= 4; stage++)
        {
            var index = (world - 1) * 4 + stage - 1;
            Assert(
                localCampaign.Levels[index].Id == $"{world}-{stage}",
                $"private campaign order changed at WORLD {world}-{stage}");
        }
    }
    Assert(
        localCampaign.Levels.Count(level =>
            level.Theme == SmbLevelTheme.Overworld) == 20 &&
        localCampaign.Levels.Count(level =>
            level.Theme == SmbLevelTheme.Underground) == 2 &&
        localCampaign.Levels.Count(level =>
            level.Theme == SmbLevelTheme.Water) == 2 &&
        localCampaign.Levels.Count(level =>
            level.Theme == SmbLevelTheme.Castle) == 8,
        "private campaign theme coverage changed");
    Assert(
        localCampaign.Levels.Count(level =>
            level.GoalKind == SmbGoalKind.Flagpole) == 20 &&
        localCampaign.Levels.Count(level =>
            level.GoalKind == SmbGoalKind.AreaExit) == 4 &&
        localCampaign.Levels.Count(level =>
            level.GoalKind == SmbGoalKind.CastleAxe) == 8,
        "private campaign goal coverage changed");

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
        "WORLD 1-1 first Goomba lost the original enemy-stream page bias");
    Assert(
        world11.EnemySpawns[3].X - world11.EnemySpawns[2].X ==
            24 * SmbGame.SubpixelsPerPixel,
        "WORLD 1-1 grouped enemies must keep the original $18 pixel spacing");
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
    var world21 = localCampaign.Levels[4];
    Assert(
        world21.EnemySpawns.Any(enemy =>
            enemy.Kind == SmbEnemyKind.Spring &&
            enemy.X / SmbGame.TileSubpixels == 188),
        "WORLD 2-1 springboard was not reconstructed from ROM metatiles");
    var world22 = localCampaign.Levels[5];
    Assert(
        world22.Tiles[189, 7].Kind == SmbTileKind.Pipe &&
        world22.Tiles[189, 8].Kind == SmbTileKind.Pipe,
        "WORLD 2-2 underwater side pipe lost collision");
    var world23 = localCampaign.Levels[6];
    Assert(
        world23.Tiles[15, 10].Kind == SmbTileKind.HardBlock &&
        world23.Tiles[15, 10].FrameKey == "overworld:99",
        "WORLD 2-3 bridge metatile must be visible and solid");
    var world84 = localCampaign.Levels[^1];
    Assert(
        world84.EnemySpawns.Any(enemy =>
            enemy.Kind == SmbEnemyKind.Princess) &&
        world84.EnemySpawns.All(enemy =>
            enemy.Kind != SmbEnemyKind.Toad),
        "WORLD 8-4 must end with Princess Peach");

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
    var smallMarioVisibleBounds = new SmbSpriteVisibleBounds(
        Left: 10,
        Top: 16,
        Right: 22,
        Bottom: 32);
    var leftEdgeActor = new SmbRenderActor(
        SmbSpriteKey.GoombaWalk1,
        X: -smallMarioVisibleBounds.Left,
        Y: -smallMarioVisibleBounds.Top);
    Assert(
        leftEdgeActor.HasVisiblePixelsInsideViewport(
            SmbGame.ViewportWidthPixels,
            SmbGame.ViewportHeightPixels,
            SmbGame.ActorCarrierPixels,
            smallMarioVisibleBounds),
        "transparent carrier padding may cross the viewport edge");
    Assert(
        !(leftEdgeActor with
        {
            X = leftEdgeActor.X - 0.01f,
        }).HasVisiblePixelsInsideViewport(
            SmbGame.ViewportWidthPixels,
            SmbGame.ViewportHeightPixels,
            SmbGame.ActorCarrierPixels,
            smallMarioVisibleBounds),
        "an actor with visible pixels crossing the left edge must be culled");
    var rightEdgeActor = leftEdgeActor with
    {
        X = SmbGame.ViewportWidthPixels -
            smallMarioVisibleBounds.Right,
        Y = SmbGame.ViewportHeightPixels -
            smallMarioVisibleBounds.Bottom,
    };
    Assert(
        rightEdgeActor.HasVisiblePixelsInsideViewport(
            SmbGame.ViewportWidthPixels,
            SmbGame.ViewportHeightPixels,
            SmbGame.ActorCarrierPixels,
            smallMarioVisibleBounds),
        "visible pixels touching the right/bottom edge must remain visible");
    Assert(
        !(rightEdgeActor with
        {
            X = rightEdgeActor.X + 0.01f,
        }).HasVisiblePixelsInsideViewport(
            SmbGame.ViewportWidthPixels,
            SmbGame.ViewportHeightPixels,
            SmbGame.ActorCarrierPixels,
            smallMarioVisibleBounds),
        "an actor with visible pixels crossing the right edge must be culled");
    var playerEdgeActor = new SmbRenderActor(
        SmbSpriteKey.PlayerSmallRun2Left,
        X: -10f,
        Y: 0f,
        KeepVisibleHorizontally: true);
    var clampedPlayerEdgeActor =
        playerEdgeActor.ClampVisiblePixelsHorizontally(
            SmbGame.ViewportWidthPixels,
            SmbGame.ActorCarrierPixels,
            smallMarioVisibleBounds);
    Assert(
        Math.Abs(
            clampedPlayerEdgeActor.X +
            smallMarioVisibleBounds.Left) < 0.001f &&
        clampedPlayerEdgeActor.HasVisiblePixelsInsideViewport(
            SmbGame.ViewportWidthPixels,
            SmbGame.ViewportHeightPixels,
            SmbGame.ActorCarrierPixels,
            smallMarioVisibleBounds),
        "player animation frames must remain visible at the left viewport edge");

    var leftBoundaryGame =
        new SmbGame(SmbCampaign.CreateDevelopmentCampaign());
    for (var frame = 0; frame < 240; frame++)
        leftBoundaryGame.Step(new SmbInput(Left: true));
    var leftBoundarySnapshot =
        leftBoundaryGame.BuildRenderSnapshot();
    Assert(
        leftBoundaryGame.PlayerX == leftBoundaryGame.CameraX &&
        leftBoundaryGame.PlayerVelocityX == 0 &&
        !leftBoundaryGame.PlayerFacesRight &&
        leftBoundarySnapshot.Actors[0].Sprite ==
            SmbSpriteKey.PlayerSmallIdleLeft &&
        leftBoundarySnapshot.Actors[0].KeepVisibleHorizontally,
        "repeated left input at the camera wall must clamp position, " +
        "clear speed, and render the left-facing idle player");

    var localManifestPath = Path.GetFullPath(
        Path.Combine(
            AppContext.BaseDirectory,
            "..", "..", "..", "..", "..",
            "smb_asset_manifest.local.json"));
    Assert(
        File.Exists(localManifestPath),
        "generated SMB runtime manifest was not found");
    using var localManifest = System.Text.Json.JsonDocument.Parse(
        File.ReadAllText(localManifestPath));
    var manifestRoot = localManifest.RootElement;
    Assert(
        manifestRoot.GetProperty("levelTileSets").EnumerateObject().Count() == 45,
        "runtime manifest must map all 32 courses and 13 auxiliary areas");
    Assert(
        manifestRoot.GetProperty("spriteSequences").EnumerateObject().Count() == 147,
        "runtime manifest actor atlas coverage changed");
    Assert(
        manifestRoot.GetProperty("spriteVisibleBounds")
            .EnumerateObject()
            .Count() == 147,
        "runtime manifest must contain visible bounds for every actor sprite");
    Assert(
        manifestRoot.GetProperty("musicTracks").EnumerateObject().Count() == 16,
        "runtime manifest must contain all 16 music tracks");
    Assert(
        manifestRoot.GetProperty("resources")
            .GetProperty("worldHud")
            .GetString()?
            .EndsWith(
                "smb_world_hud_dynamic_root.vpcf",
                StringComparison.Ordinal) == true,
        "runtime manifest lost the dynamic WORLD-stage HUD");
    Assert(
        manifestRoot.GetProperty("tileEdgeClips")
            .EnumerateObject()
            .All(tileSet =>
                tileSet.Value.GetProperty("atlasSequenceCount").GetInt32()
                <= 920 &&
                tileSet.Value.GetProperty("baseSequences")
                    .GetArrayLength() ==
                tileSet.Value.GetProperty("baseSequenceCount").GetInt32()),
        "a generated SMB tile atlas exceeds the ResourceCompiler-safe contract");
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
