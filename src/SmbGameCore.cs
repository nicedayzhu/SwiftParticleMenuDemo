using System.Text.Json;
using System.Text.Json.Serialization;

namespace SwiftParticleMenuDemo.Smb;

/// <summary>
/// Deterministic, renderer-independent input sampled once per 60 Hz game frame.
/// </summary>
public readonly record struct SmbInput(
    bool Left = false,
    bool Right = false,
    bool Jump = false,
    bool Run = false,
    bool Fire = false,
    bool Pause = false,
    bool Restart = false);

public enum SmbGameState
{
    Ready,
    Running,
    Paused,
    PlayerDying,
    LevelComplete,
    GameOver
}

public enum SmbCourseClearPhase
{
    None,
    FlagSlide,
    Turn,
    CastleWalk,
    TimeBonus,
    CastleFlag,
    Fireworks,
    OutroDelay,
    Summary
}

public enum SmbPlayerPower
{
    Small,
    Large,
    Fire
}

public enum SmbTileKind
{
    Empty,
    Ground,
    Brick,
    QuestionCoin,
    QuestionPower,
    HiddenCoin,
    HiddenOneUp,
    UsedBlock,
    HardBlock,
    Pipe,
    FlagPole,
    Castle
}

public enum SmbBlockContents
{
    Empty,
    Coin,
    MultiCoin,
    PowerUp,
    Star,
    OneUp,
    Vine
}

/// <summary>
/// Separates collision/gameplay semantics from the exact private asset frame.
/// FrameKey is null for authored semantic campaigns and set to values such as
/// "overworld:84" for locally extracted ROM metatiles.
/// </summary>
public readonly record struct SmbTileCell(
    SmbTileKind Kind,
    string? FrameKey = null,
    SmbBlockContents Contents = SmbBlockContents.Empty,
    int UsesRemaining = 0)
{
    public static implicit operator SmbTileCell(SmbTileKind kind) =>
        new(kind);
}

public enum SmbEnemyKind
{
    Goomba,
    Koopa
}

public enum SmbItemKind
{
    Coin,
    Mushroom,
    FireFlower,
    Star,
    OneUp
}

public enum SmbEventKind
{
    Jump,
    Stomp,
    PlayerHurt,
    PlayerDied,
    CoinCollected,
    BlockBumped,
    BrickBroken,
    PowerUpSpawned,
    PowerUpCollected,
    Fireball,
    EnemyDefeated,
    OneUp,
    TimeWarning,
    PauseToggled,
    LevelCompleted,
    TimeBonusTick,
    Firework,
    GameOver
}

public readonly record struct SmbEvent(
    SmbEventKind Kind,
    int X,
    int Y,
    int Value = 0);

public enum SmbSpriteKey
{
    None,
    PlayerSmallIdleRight,
    PlayerSmallIdleLeft,
    PlayerSmallRun1Right,
    PlayerSmallRun1Left,
    PlayerSmallRun2Right,
    PlayerSmallRun2Left,
    PlayerSmallRun3Right,
    PlayerSmallRun3Left,
    PlayerSmallJumpRight,
    PlayerSmallJumpLeft,
    PlayerLargeIdleRight,
    PlayerLargeIdleLeft,
    PlayerLargeRun1Right,
    PlayerLargeRun1Left,
    PlayerLargeRun2Right,
    PlayerLargeRun2Left,
    PlayerLargeRun3Right,
    PlayerLargeRun3Left,
    PlayerLargeJumpRight,
    PlayerLargeJumpLeft,
    PlayerFireIdleRight,
    PlayerFireIdleLeft,
    PlayerFireRun1Right,
    PlayerFireRun1Left,
    PlayerFireRun2Right,
    PlayerFireRun2Left,
    PlayerFireRun3Right,
    PlayerFireRun3Left,
    PlayerFireJumpRight,
    PlayerFireJumpLeft,
    PlayerDeath,
    GoombaWalk1,
    GoombaWalk2,
    GoombaSquashed,
    KoopaWalk1Left,
    KoopaWalk1Right,
    KoopaWalk2Left,
    KoopaWalk2Right,
    KoopaShell,
    Mushroom,
    FireFlower1,
    FireFlower2,
    Star1,
    Star2,
    OneUp,
    Coin1,
    Coin2,
    Coin3,
    Fireball1,
    Fireball2,
    PlayerSmallFlagpole1,
    PlayerSmallFlagpole2,
    PlayerSmallFlagpoleTurn,
    PlayerLargeFlagpole1,
    PlayerLargeFlagpole2,
    PlayerLargeFlagpoleTurn,
    PlayerFireFlagpole1,
    PlayerFireFlagpole2,
    PlayerFireFlagpoleTurn,
    GoalFlag,
    CastleFlag,
    Firework1,
    Firework2,
    Firework3,
    Score100,
    Score400,
    Score800,
    Score2000,
    Score5000
}

public sealed record SmbRenderActor(
    SmbSpriteKey Sprite,
    float X,
    float Y,
    bool Visible = true);

public sealed record SmbCourseClearSnapshot(
    SmbCourseClearPhase Phase,
    int FlagpoleScore,
    int TimeBonusScore,
    bool SummaryVisible);

public sealed record SmbRenderSnapshot(
    string LevelId,
    SmbGameState State,
    SmbPlayerPower Power,
    int Score,
    int Coins,
    int Lives,
    int TimeSeconds,
    float CameraX,
    float CameraSubTileOffset,
    SmbTileCell[,] Tiles,
    IReadOnlyList<SmbRenderActor> Actors,
    SmbCourseClearSnapshot CourseClear);

public static class SmbTileEdgeClip
{
    public static int ResolveSequence(
        int baseSequence,
        int baseSequenceCount,
        int viewportColumn,
        int cameraSubTileOffset,
        int transparentSequence,
        IReadOnlyList<int> leftSequences,
        IReadOnlyList<int> rightSequences,
        int viewportColumns = SmbLevel.ViewportWidthTiles)
    {
        if (baseSequenceCount <= 0)
            throw new ArgumentOutOfRangeException(nameof(baseSequenceCount));
        if (baseSequence < 0 || baseSequence >= baseSequenceCount)
            throw new ArgumentOutOfRangeException(nameof(baseSequence));
        if (transparentSequence < 0 ||
            transparentSequence >= baseSequenceCount)
        {
            throw new ArgumentOutOfRangeException(nameof(transparentSequence));
        }

        var offset = Math.Clamp(
            cameraSubTileOffset,
            0,
            SmbGame.TilePixels - 1);
        var mappingIndex =
            baseSequence * SmbGame.TilePixels +
            offset;
        if (leftSequences.Count !=
                baseSequenceCount * SmbGame.TilePixels ||
            rightSequences.Count !=
                baseSequenceCount * SmbGame.TilePixels)
        {
            throw new ArgumentException(
                "Tile edge sequence maps do not match the base atlas.");
        }

        if (viewportColumn == 0)
            return leftSequences[mappingIndex];

        if (viewportColumn == viewportColumns)
            return rightSequences[mappingIndex];

        return baseSequence;
    }
}

public sealed class SmbCampaign
{
    public const int SupportedSchemaVersion = 1;

    public SmbCampaign(IReadOnlyList<SmbLevel> levels)
    {
        if (levels.Count == 0)
            throw new ArgumentException("A campaign must contain at least one level.", nameof(levels));

        Levels = levels;
    }

    public IReadOnlyList<SmbLevel> Levels { get; }

    public static SmbCampaign LoadJson(string json)
    {
        var options = new JsonSerializerOptions
        {
            PropertyNameCaseInsensitive = true,
            ReadCommentHandling = JsonCommentHandling.Skip,
            AllowTrailingCommas = true
        };
        var source = JsonSerializer.Deserialize<CampaignSource>(json, options)
            ?? throw new InvalidDataException("Smb campaign JSON is empty.");

        if (source.SchemaVersion != SupportedSchemaVersion)
        {
            throw new InvalidDataException(
                $"Unsupported smb campaign schema {source.SchemaVersion}; " +
                $"expected {SupportedSchemaVersion}.");
        }

        if (source.Levels is not { Count: > 0 })
            throw new InvalidDataException("Smb campaign contains no levels.");

        var ids = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        var levels = new List<SmbLevel>(source.Levels.Count);
        foreach (var levelSource in source.Levels)
        {
            if (string.IsNullOrWhiteSpace(levelSource.Id) || !ids.Add(levelSource.Id))
                throw new InvalidDataException("Every smb level must have a unique non-empty id.");
            var rowCount = levelSource.MetatileRows?.Count ??
                levelSource.Rows?.Count ??
                0;
            if (rowCount < SmbLevel.ViewportHeightTiles)
            {
                throw new InvalidDataException(
                    $"Level '{levelSource.Id}' must contain at least " +
                    $"{SmbLevel.ViewportHeightTiles} rows.");
            }

            var width = levelSource.MetatileRows is { Count: > 0 }
                ? levelSource.MetatileRows.Max(row => row?.Count ?? 0)
                : levelSource.Rows!.Max(row => row?.Length ?? 0);
            if (width < SmbLevel.ViewportWidthTiles)
            {
                throw new InvalidDataException(
                    $"Level '{levelSource.Id}' must be at least " +
                    $"{SmbLevel.ViewportWidthTiles} tiles wide.");
            }

            var tiles = new SmbTileCell[width, rowCount];
            for (var y = 0; y < rowCount; y++)
            {
                if (levelSource.MetatileRows is { Count: > 0 } metatileRows)
                {
                    var row = metatileRows[y] ?? [];
                    for (var x = 0; x < width; x++)
                    {
                        var metatile = x < row.Count ? row[x] : 0;
                        tiles[x, y] = ParseMetatile(
                            metatile,
                            levelSource.Theme,
                            levelSource.Id);
                    }
                }
                else
                {
                    var row = levelSource.Rows![y] ?? string.Empty;
                    for (var x = 0; x < width; x++)
                    {
                        var marker = x < row.Length ? row[x] : '.';
                        tiles[x, y] = ParseTile(marker, levelSource.Id, x, y);
                    }
                }
            }

            var enemies = (levelSource.Enemies ?? [])
                .Select(enemy => new SmbEnemySpawn(
                    ParseEnemy(enemy.Type, levelSource.Id),
                    enemy.X * SmbGame.TileSubpixels,
                    enemy.Y * SmbGame.TileSubpixels))
                .ToArray();

            levels.Add(new SmbLevel(
                levelSource.Id,
                string.IsNullOrWhiteSpace(levelSource.Name)
                    ? levelSource.Id
                    : levelSource.Name,
                tiles,
                levelSource.SpawnX * SmbGame.TileSubpixels,
                levelSource.SpawnY * SmbGame.TileSubpixels,
                Math.Clamp(levelSource.GoalX, 1, width - 1) * SmbGame.TileSubpixels,
                Math.Clamp(levelSource.TimeLimitSeconds, 30, 999),
                enemies));
        }

        return new SmbCampaign(levels);
    }

    public static SmbCampaign CreateDevelopmentCampaign()
    {
        const int width = 96;
        const int height = SmbLevel.ViewportHeightTiles;
        var tiles = new SmbTileCell[width, height];

        for (var x = 0; x < width; x++)
        {
            if ((x >= 22 && x <= 24) || (x >= 55 && x <= 57))
                continue;

            tiles[x, height - 1] = SmbTileKind.Ground;
            tiles[x, height - 2] = SmbTileKind.Ground;
        }

        tiles[8, 9] = SmbTileKind.QuestionCoin;
        tiles[12, 9] = SmbTileKind.Brick;
        tiles[13, 9] = SmbTileKind.QuestionPower;
        tiles[14, 9] = SmbTileKind.Brick;
        tiles[15, 9] = SmbTileKind.QuestionCoin;
        tiles[16, 9] = SmbTileKind.Brick;
        tiles[13, 5] = SmbTileKind.QuestionCoin;

        AddPipe(tiles, 28, height - 4, 2);
        AddPipe(tiles, 38, height - 5, 3);
        AddPipe(tiles, 48, height - 6, 4);

        for (var step = 0; step < 6; step++)
        {
            for (var y = 0; y <= step; y++)
                tiles[68 + step, height - 3 - y] = SmbTileKind.HardBlock;
        }

        for (var y = 3; y < height - 2; y++)
            tiles[88, y] = SmbTileKind.FlagPole;
        tiles[92, height - 3] = SmbTileKind.Castle;

        var enemies = new[]
        {
            new SmbEnemySpawn(
                SmbEnemyKind.Goomba,
                18 * SmbGame.TileSubpixels,
                (height - 3) * SmbGame.TileSubpixels),
            new SmbEnemySpawn(
                SmbEnemyKind.Goomba,
                34 * SmbGame.TileSubpixels,
                (height - 3) * SmbGame.TileSubpixels),
            new SmbEnemySpawn(
                SmbEnemyKind.Koopa,
                45 * SmbGame.TileSubpixels,
                (height - 4) * SmbGame.TileSubpixels),
            new SmbEnemySpawn(
                SmbEnemyKind.Goomba,
                62 * SmbGame.TileSubpixels,
                (height - 3) * SmbGame.TileSubpixels)
        };

        return new SmbCampaign(
        [
            new SmbLevel(
                "dev-1",
                "Development Course",
                tiles,
                2 * SmbGame.TileSubpixels,
                (height - 3) * SmbGame.TileSubpixels,
                88 * SmbGame.TileSubpixels,
                300,
                enemies)
        ]);
    }

    private static void AddPipe(
        SmbTileCell[,] tiles,
        int x,
        int topY,
        int height)
    {
        for (var y = topY; y < topY + height; y++)
        {
            tiles[x, y] = SmbTileKind.Pipe;
            tiles[x + 1, y] = SmbTileKind.Pipe;
        }
    }

    private static SmbTileKind ParseTile(char marker, string levelId, int x, int y)
    {
        return marker switch
        {
            '.' or ' ' => SmbTileKind.Empty,
            '#' => SmbTileKind.Ground,
            'B' => SmbTileKind.Brick,
            '?' => SmbTileKind.QuestionCoin,
            'M' => SmbTileKind.QuestionPower,
            'U' => SmbTileKind.UsedBlock,
            'H' => SmbTileKind.HardBlock,
            'P' => SmbTileKind.Pipe,
            'F' => SmbTileKind.FlagPole,
            'C' => SmbTileKind.Castle,
            _ => throw new InvalidDataException(
                $"Level '{levelId}' contains unknown tile '{marker}' at ({x},{y}).")
        };
    }

    private static SmbTileCell ParseMetatile(
        int metatile,
        string? theme,
        string levelId)
    {
        if (metatile is < 0 or > 255)
        {
            throw new InvalidDataException(
                $"Level '{levelId}' contains invalid metatile {metatile}.");
        }

        var normalizedTheme = string.IsNullOrWhiteSpace(theme)
            ? "overworld"
            : theme.Trim().ToLowerInvariant();
        var kind = metatile switch
        {
            0 => SmbTileKind.Empty,
            16 or 17 or 18 or 19 or 20 or 21 =>
                SmbTileKind.Pipe,
            36 or 37 => SmbTileKind.FlagPole,
            >= 69 and <= 75 => SmbTileKind.Castle,
            84 => SmbTileKind.Ground,
            >= 81 and <= 94 => SmbTileKind.Brick,
            95 => SmbTileKind.HiddenCoin,
            96 => SmbTileKind.HiddenOneUp,
            97 or 98 or 105 => SmbTileKind.HardBlock,
            192 => SmbTileKind.QuestionCoin,
            193 => SmbTileKind.QuestionPower,
            196 => SmbTileKind.UsedBlock,
            _ => SmbTileKind.Empty
        };
        var contents = metatile switch
        {
            85 or 90 or 193 => SmbBlockContents.PowerUp,
            86 or 91 => SmbBlockContents.Vine,
            87 or 92 => SmbBlockContents.Star,
            88 or 93 => SmbBlockContents.MultiCoin,
            89 or 94 or 96 => SmbBlockContents.OneUp,
            95 or 192 => SmbBlockContents.Coin,
            _ => SmbBlockContents.Empty
        };
        var usesRemaining =
            contents == SmbBlockContents.MultiCoin ? 10 : 1;

        // Invisible blocks intentionally start without a rendered frame.
        var frameKey = metatile is 95 or 96
            ? null
            : $"{normalizedTheme}:{metatile}";
        return new SmbTileCell(
            kind,
            frameKey,
            contents,
            usesRemaining);
    }

    private static SmbEnemyKind ParseEnemy(string? value, string levelId)
    {
        return value?.Trim().ToLowerInvariant() switch
        {
            "goomba" => SmbEnemyKind.Goomba,
            "koopa" => SmbEnemyKind.Koopa,
            _ => throw new InvalidDataException(
                $"Level '{levelId}' contains unsupported enemy type '{value}'.")
        };
    }

    private sealed class CampaignSource
    {
        public int SchemaVersion { get; init; }
        public List<LevelSource>? Levels { get; init; }
    }

    private sealed class LevelSource
    {
        public string Id { get; init; } = string.Empty;
        public string Name { get; init; } = string.Empty;
        public int SpawnX { get; init; } = 2;
        public int SpawnY { get; init; } = 10;
        public int GoalX { get; init; } = 14;
        public int TimeLimitSeconds { get; init; } = 300;
        public string Theme { get; init; } = "overworld";
        public List<string?>? Rows { get; init; }
        public List<List<int>?>? MetatileRows { get; init; }
        public List<EnemySource>? Enemies { get; init; }
    }

    private sealed class EnemySource
    {
        public string? Type { get; init; }
        public int X { get; init; }
        public int Y { get; init; }
    }
}

public sealed class SmbLevel
{
    public const int ViewportWidthTiles = 16;
    public const int ViewportHeightTiles = 15;

    public SmbLevel(
        string id,
        string name,
        SmbTileCell[,] tiles,
        int spawnX,
        int spawnY,
        int goalX,
        int timeLimitSeconds,
        IReadOnlyList<SmbEnemySpawn> enemies)
    {
        Id = id;
        Name = name;
        Tiles = (SmbTileCell[,])tiles.Clone();
        SpawnX = spawnX;
        SpawnY = spawnY;
        GoalX = goalX;
        TimeLimitSeconds = timeLimitSeconds;
        EnemySpawns = enemies;
    }

    public string Id { get; }
    public string Name { get; }
    public SmbTileCell[,] Tiles { get; }
    public int Width => Tiles.GetLength(0);
    public int Height => Tiles.GetLength(1);
    public int SpawnX { get; }
    public int SpawnY { get; }
    public int GoalX { get; }
    public int TimeLimitSeconds { get; }
    public IReadOnlyList<SmbEnemySpawn> EnemySpawns { get; }

    public SmbTileKind GetTile(int x, int y)
    {
        if (x < 0 || x >= Width)
            return SmbTileKind.HardBlock;
        if (y < 0)
            return SmbTileKind.Empty;
        if (y >= Height)
            return SmbTileKind.Empty;
        return Tiles[x, y].Kind;
    }

    public SmbTileCell GetCell(int x, int y)
    {
        if (x < 0 || x >= Width)
            return SmbTileKind.HardBlock;
        if (y < 0 || y >= Height)
            return SmbTileKind.Empty;
        return Tiles[x, y];
    }
}

public readonly record struct SmbEnemySpawn(
    SmbEnemyKind Kind,
    int X,
    int Y);

/// <summary>
/// Fixed-step platform game simulation. All positions and velocities use
/// 1/256 pixel fixed-point integers so identical input streams are deterministic.
/// </summary>
public sealed class SmbGame
{
    public const int FramesPerSecond = 60;
    public const int SubpixelsPerPixel = 256;
    public const int TilePixels = 16;
    public const int TileSubpixels = TilePixels * SubpixelsPerPixel;
    public const int ActorCarrierPixels = 32;
    public const int ViewportWidthPixels =
        SmbLevel.ViewportWidthTiles * TilePixels;
    public const int ViewportHeightPixels =
        SmbLevel.ViewportHeightTiles * TilePixels;

    private const int PlayerWidth = 12 * SubpixelsPerPixel;
    private const int SmallPlayerHeight = 15 * SubpixelsPerPixel;
    private const int LargePlayerHeight = 28 * SubpixelsPerPixel;
    private const int WalkAcceleration = 24;
    private const int RunAcceleration = 36;
    private const int AirAcceleration = 16;
    private const int Friction = 28;
    private const int SkidDeceleration = 52;
    private const int WalkMaximumSpeed = 384;
    private const int RunMaximumSpeed = 640;
    private const int JumpVelocity = -1120;
    private const int RunningJumpVelocity = -1240;
    private const int HeldJumpGravity = 40;
    private const int ReleasedJumpGravity = 96;
    private const int FallingGravity = 80;
    private const int TerminalVelocity = 1152;
    private const int EnemyWalkSpeed = 128;
    private const int FireballSpeed = 640;
    private const int MaximumActiveFireballs = 2;
    private const int CourseClearSlideSpeed = 2 * SubpixelsPerPixel;
    private const int CourseClearWalkSpeed = 384;
    private const int CourseClearTurnFrames = 36;
    private const int CourseClearCastleOffsetTiles = 6;
    private const int CourseClearFlagStartY = 3 * TileSubpixels;
    private const int CourseClearFlagBottomY = 12 * TileSubpixels;
    private const int CourseClearCastleFlagTopY = 120 * SubpixelsPerPixel;
    private const int CourseClearCastleFlagBottomY = 144 * SubpixelsPerPixel;
    private const int CourseClearCastleFlagDelayFrames = 8;
    private const int CourseClearFireworkFrames = 36;
    private const int CourseClearOutroDelayFrames = 90;
    private const int CourseClearNextLevelSummaryFrames = 120;

    private readonly SmbCampaign campaign;
    private readonly List<SmbEnemy> enemies = [];
    private readonly List<SmbItem> items = [];
    private readonly List<SmbProjectile> projectiles = [];
    private readonly List<SmbEvent> events = [];
    private SmbInput previousInput;
    private SmbLevel level = null!;
    private SmbTileCell[,] tiles = null!;
    private int levelIndex;
    private int stateFramesRemaining;
    private int fireCooldownFrames;
    private int invulnerabilityFrames;
    private int starFrames;
    private int cameraX;
    private SmbCourseClearPhase courseClearPhase;
    private int courseClearPhaseFramesRemaining;
    private int courseClearFlagY;
    private int courseClearScoreY;
    private int courseClearFlagpoleScore;
    private int courseClearTimeBonusScore;
    private int courseClearTimeAtGoal;
    private bool courseClearPlayerVisible;
    private int courseClearCastleFlagY;
    private int courseClearFireworksRemaining;
    private int courseClearFireworkOrdinal;
    private int courseClearFireworkFramesRemaining;

    public SmbGame(
        SmbCampaign campaign,
        int initialLives = 3)
    {
        this.campaign = campaign ?? throw new ArgumentNullException(nameof(campaign));
        Lives = Math.Clamp(initialLives, 1, 99);
        LoadLevel(0, preserveScore: true);
        State = SmbGameState.Ready;
    }

    public SmbGameState State { get; private set; }
    public SmbPlayerPower Power { get; private set; }
    public int Score { get; private set; }
    public int Coins { get; private set; }
    public int Lives { get; private set; }
    public int Frame { get; private set; }
    public int TimeFramesRemaining { get; private set; }
    public int PlayerX { get; private set; }
    public int PlayerY { get; private set; }
    public int PlayerVelocityX { get; private set; }
    public int PlayerVelocityY { get; private set; }
    public bool PlayerGrounded { get; private set; }
    public bool PlayerFacesRight { get; private set; } = true;
    public string LevelId => level.Id;
    public int LevelIndex => levelIndex;
    public int TimeSeconds =>
        Math.Max(0, (TimeFramesRemaining + FramesPerSecond - 1) / FramesPerSecond);
    public float CameraX => cameraX / (float)SubpixelsPerPixel;
    public bool IsInvulnerable => invulnerabilityFrames > 0 || starFrames > 0;
    public IReadOnlyList<SmbEvent> Events => events;
    public SmbCourseClearPhase CourseClearPhase => courseClearPhase;
    public int CourseClearFlagpoleScore => courseClearFlagpoleScore;
    public int CourseClearTimeBonusScore => courseClearTimeBonusScore;
    public bool CourseClearSummaryVisible =>
        courseClearPhase == SmbCourseClearPhase.Summary;

    public void Step(SmbInput input)
    {
        events.Clear();
        Frame++;

        if (input.Restart && !previousInput.Restart)
        {
            LoadLevel(levelIndex, preserveScore: false);
            State = SmbGameState.Ready;
            previousInput = input;
            return;
        }

        if (input.Pause && !previousInput.Pause &&
            State is SmbGameState.Running or SmbGameState.Paused)
        {
            State = State == SmbGameState.Paused
                ? SmbGameState.Running
                : SmbGameState.Paused;
            Emit(SmbEventKind.PauseToggled, PlayerX, PlayerY);
        }

        if (State == SmbGameState.Paused)
        {
            previousInput = input;
            return;
        }

        if (State == SmbGameState.Ready)
            State = SmbGameState.Running;

        switch (State)
        {
            case SmbGameState.Running:
                StepRunning(input);
                break;
            case SmbGameState.PlayerDying:
                StepPlayerDying();
                break;
            case SmbGameState.LevelComplete:
                StepLevelComplete();
                break;
            case SmbGameState.GameOver:
                break;
        }

        previousInput = input;
    }

    public SmbRenderSnapshot BuildRenderSnapshot(
        int viewportWidthTiles = SmbLevel.ViewportWidthTiles,
        int viewportHeightTiles = SmbLevel.ViewportHeightTiles)
    {
        if (viewportWidthTiles < SmbLevel.ViewportWidthTiles)
            throw new ArgumentOutOfRangeException(nameof(viewportWidthTiles));
        if (viewportHeightTiles < SmbLevel.ViewportHeightTiles)
            throw new ArgumentOutOfRangeException(nameof(viewportHeightTiles));

        var cameraTile = cameraX / TileSubpixels;
        var tileWindow = new SmbTileCell[viewportWidthTiles, viewportHeightTiles];
        for (var y = 0; y < viewportHeightTiles; y++)
        {
            for (var x = 0; x < viewportWidthTiles; x++)
                tileWindow[x, y] = GetCell(cameraTile + x, y);
        }

        var actorWindow = new List<SmbRenderActor>(24);
        var cameraPixels = cameraX / (float)SubpixelsPerPixel;
        if (State == SmbGameState.LevelComplete)
        {
            AddCourseClearActors(actorWindow, cameraPixels);
        }
        else
        {
            if (State != SmbGameState.GameOver &&
                (invulnerabilityFrames == 0 || (Frame / 3) % 2 == 0))
            {
                var playerCarrier = ResolveActorCarrierPosition(
                    PlayerX,
                    PlayerY,
                    PlayerWidth,
                    GetPlayerHeight(),
                    cameraPixels);
                actorWindow.Add(new SmbRenderActor(
                    ResolvePlayerSprite(),
                    playerCarrier.X,
                    playerCarrier.Y));
            }

            foreach (var enemy in enemies)
            {
                if (!enemy.Active)
                    continue;
                var sprite = ResolveEnemySprite(enemy);
                var enemyCarrier = ResolveActorCarrierPosition(
                    enemy.X,
                    enemy.Y,
                    14 * SubpixelsPerPixel,
                    14 * SubpixelsPerPixel,
                    cameraPixels);
                actorWindow.Add(new SmbRenderActor(
                    sprite,
                    enemyCarrier.X,
                    enemyCarrier.Y));
            }

            foreach (var item in items)
            {
                if (!item.Active)
                    continue;
                var itemCarrier = ResolveActorCarrierPosition(
                    item.X,
                    item.Y,
                    14 * SubpixelsPerPixel,
                    14 * SubpixelsPerPixel,
                    cameraPixels);
                actorWindow.Add(new SmbRenderActor(
                    ResolveItemSprite(item),
                    itemCarrier.X,
                    itemCarrier.Y));
            }

            foreach (var projectile in projectiles)
            {
                if (!projectile.Active)
                    continue;
                var projectileCarrier = ResolveActorCarrierPosition(
                    projectile.X,
                    projectile.Y,
                    8 * SubpixelsPerPixel,
                    8 * SubpixelsPerPixel,
                    cameraPixels);
                actorWindow.Add(new SmbRenderActor(
                    (Frame / 3) % 2 == 0
                        ? SmbSpriteKey.Fireball1
                        : SmbSpriteKey.Fireball2,
                    projectileCarrier.X,
                    projectileCarrier.Y));
            }
        }

        var fractionalCameraPixels =
            (cameraX % TileSubpixels) / (float)SubpixelsPerPixel;
        return new SmbRenderSnapshot(
            level.Id,
            State,
            Power,
            Score,
            Coins,
            Lives,
            TimeSeconds,
            cameraPixels,
            fractionalCameraPixels,
            tileWindow,
            actorWindow,
            new SmbCourseClearSnapshot(
                courseClearPhase,
                courseClearFlagpoleScore,
                courseClearTimeBonusScore,
                CourseClearSummaryVisible));
    }

    private void AddCourseClearActors(
        List<SmbRenderActor> actors,
        float cameraPixels)
    {
        if (courseClearPhase is
            SmbCourseClearPhase.None or
            SmbCourseClearPhase.Summary)
        {
            return;
        }

        if (courseClearPlayerVisible)
        {
            var playerCarrier = ResolveActorCarrierPosition(
                PlayerX,
                PlayerY,
                PlayerWidth,
                GetPlayerHeight(),
                cameraPixels);
            actors.Add(new SmbRenderActor(
                ResolvePlayerSprite(),
                playerCarrier.X,
                playerCarrier.Y));
        }

        AddCourseClearActor(
            actors,
            SmbSpriteKey.GoalFlag,
            level.GoalX - 8 * SubpixelsPerPixel,
            courseClearFlagY,
            16,
            16,
            cameraPixels);

        if (courseClearPhase is
            SmbCourseClearPhase.FlagSlide or
            SmbCourseClearPhase.Turn)
        {
            AddCourseClearActor(
                actors,
                ResolveFlagpoleScoreSprite(courseClearFlagpoleScore),
                level.GoalX + 4 * SubpixelsPerPixel,
                courseClearScoreY,
                courseClearFlagpoleScore >= 1000 ? 24 : 12,
                8,
                cameraPixels);
        }

        if (courseClearPhase >= SmbCourseClearPhase.CastleFlag)
        {
            AddCourseClearActor(
                actors,
                SmbSpriteKey.CastleFlag,
                level.GoalX + CourseClearCastleOffsetTiles * TileSubpixels,
                courseClearCastleFlagY,
                16,
                16,
                cameraPixels);
        }

        if (courseClearPhase != SmbCourseClearPhase.Fireworks)
            return;

        var fireworkSprite = ResolveFireworkSprite();
        if (fireworkSprite == SmbSpriteKey.None)
            return;
        var (fireworkX, fireworkY) = ResolveFireworkPosition(
            courseClearFireworkOrdinal);
        AddCourseClearActor(
            actors,
            fireworkSprite,
            fireworkX,
            fireworkY,
            16,
            16,
            cameraPixels);
    }

    private static void AddCourseClearActor(
        List<SmbRenderActor> actors,
        SmbSpriteKey sprite,
        int bodyX,
        int bodyY,
        int widthPixels,
        int heightPixels,
        float cameraPixels)
    {
        var carrier = ResolveActorCarrierPosition(
            bodyX,
            bodyY,
            widthPixels * SubpixelsPerPixel,
            heightPixels * SubpixelsPerPixel,
            cameraPixels);
        actors.Add(new SmbRenderActor(
            sprite,
            carrier.X,
            carrier.Y));
    }

    private static SmbSpriteKey ResolveFlagpoleScoreSprite(int score) =>
        score switch
        {
            >= 5000 => SmbSpriteKey.Score5000,
            >= 2000 => SmbSpriteKey.Score2000,
            >= 800 => SmbSpriteKey.Score800,
            >= 400 => SmbSpriteKey.Score400,
            _ => SmbSpriteKey.Score100
        };

    private SmbSpriteKey ResolveFireworkSprite()
    {
        if (courseClearFireworkFramesRemaining > 30)
            return SmbSpriteKey.Firework1;
        if (courseClearFireworkFramesRemaining > 24)
            return SmbSpriteKey.Firework2;
        if (courseClearFireworkFramesRemaining > 18)
            return SmbSpriteKey.Firework3;
        return SmbSpriteKey.None;
    }

    private (int X, int Y) ResolveFireworkPosition(int ordinal) =>
        (ordinal % 6) switch
        {
            0 => (
                level.GoalX + 4 * TileSubpixels,
                80 * SubpixelsPerPixel),
            1 => (
                level.GoalX + 7 * TileSubpixels,
                56 * SubpixelsPerPixel),
            2 => (
                level.GoalX + 9 * TileSubpixels,
                88 * SubpixelsPerPixel),
            3 => (
                level.GoalX + 5 * TileSubpixels,
                48 * SubpixelsPerPixel),
            4 => (
                level.GoalX + 8 * TileSubpixels,
                64 * SubpixelsPerPixel),
            _ => (
                level.GoalX + 6 * TileSubpixels,
                96 * SubpixelsPerPixel)
        };

    private static (float X, float Y) ResolveActorCarrierPosition(
        int bodyX,
        int bodyY,
        int bodyWidth,
        int bodyHeight,
        float cameraPixels)
    {
        var bodyWidthPixels = bodyWidth / (float)SubpixelsPerPixel;
        var bodyHeightPixels = bodyHeight / (float)SubpixelsPerPixel;
        return (
            bodyX / (float)SubpixelsPerPixel -
                cameraPixels +
                (bodyWidthPixels - ActorCarrierPixels) * 0.5f,
            bodyY / (float)SubpixelsPerPixel +
                bodyHeightPixels -
                ActorCarrierPixels);
    }

    public SmbTileKind GetTile(int x, int y)
    {
        if (x < 0 || x >= level.Width)
            return SmbTileKind.HardBlock;
        if (y < 0 || y >= level.Height)
            return SmbTileKind.Empty;
        return tiles[x, y].Kind;
    }

    public SmbTileCell GetCell(int x, int y)
    {
        if (x < 0 || x >= level.Width)
            return SmbTileKind.HardBlock;
        if (y < 0 || y >= level.Height)
            return SmbTileKind.Empty;
        return tiles[x, y];
    }

    private void StepRunning(SmbInput input)
    {
        if (invulnerabilityFrames > 0)
            invulnerabilityFrames--;
        if (starFrames > 0)
            starFrames--;
        if (fireCooldownFrames > 0)
            fireCooldownFrames--;

        TimeFramesRemaining--;
        if (TimeFramesRemaining == 10 * FramesPerSecond)
            Emit(SmbEventKind.TimeWarning, PlayerX, PlayerY);
        if (TimeFramesRemaining <= 0)
        {
            BeginDeath();
            return;
        }

        ApplyHorizontalInput(input);
        ApplyJumpAndGravity(input);
        MovePlayerHorizontal();
        MovePlayerVertical();

        if (Power == SmbPlayerPower.Fire &&
            input.Fire && !previousInput.Fire &&
            fireCooldownFrames == 0 &&
            projectiles.Count(projectile => projectile.Active) < MaximumActiveFireballs)
        {
            var direction = PlayerFacesRight ? 1 : -1;
            projectiles.Add(new SmbProjectile
            {
                X = PlayerX + (direction > 0 ? PlayerWidth : -4 * SubpixelsPerPixel),
                Y = PlayerY + 10 * SubpixelsPerPixel,
                VelocityX = direction * FireballSpeed,
                VelocityY = -320,
                Active = true
            });
            fireCooldownFrames = 18;
            Emit(SmbEventKind.Fireball, PlayerX, PlayerY);
        }

        StepEnemies();
        StepItems();
        StepProjectiles();
        ResolvePlayerEnemyCollisions();
        ResolvePlayerItemCollisions();

        if (PlayerY > level.Height * TileSubpixels + 64 * SubpixelsPerPixel)
        {
            BeginDeath();
            return;
        }

        if (PlayerX + PlayerWidth >= level.GoalX)
        {
            BeginCourseClear();
        }

        var targetCamera = Math.Max(
            cameraX,
            PlayerX - 6 * TileSubpixels);
        var maximumCamera = Math.Max(
            0,
            level.Width * TileSubpixels -
            ViewportWidthPixels * SubpixelsPerPixel);
        cameraX = Math.Clamp(targetCamera, 0, maximumCamera);
    }

    private void ApplyHorizontalInput(SmbInput input)
    {
        var direction = input.Left == input.Right
            ? 0
            : input.Left ? -1 : 1;
        if (direction != 0)
        {
            PlayerFacesRight = direction > 0;
            var maximumSpeed = input.Run ? RunMaximumSpeed : WalkMaximumSpeed;
            var acceleration = PlayerGrounded
                ? input.Run ? RunAcceleration : WalkAcceleration
                : AirAcceleration;
            if (Math.Sign(PlayerVelocityX) != 0 &&
                Math.Sign(PlayerVelocityX) != direction)
            {
                PlayerVelocityX += direction * SkidDeceleration;
            }
            else
            {
                PlayerVelocityX += direction * acceleration;
            }
            PlayerVelocityX = Math.Clamp(
                PlayerVelocityX,
                -maximumSpeed,
                maximumSpeed);
        }
        else if (PlayerGrounded)
        {
            PlayerVelocityX = Approach(PlayerVelocityX, 0, Friction);
        }
    }

    private void ApplyJumpAndGravity(SmbInput input)
    {
        if (input.Jump && !previousInput.Jump && PlayerGrounded)
        {
            PlayerVelocityY =
                Math.Abs(PlayerVelocityX) >= WalkMaximumSpeed
                    ? RunningJumpVelocity
                    : JumpVelocity;
            PlayerGrounded = false;
            Emit(SmbEventKind.Jump, PlayerX, PlayerY, (int)Power);
        }

        var gravity = PlayerVelocityY < 0
            ? input.Jump ? HeldJumpGravity : ReleasedJumpGravity
            : FallingGravity;
        PlayerVelocityY = Math.Min(TerminalVelocity, PlayerVelocityY + gravity);
    }

    private void MovePlayerHorizontal()
    {
        PlayerX += PlayerVelocityX;
        var height = GetPlayerHeight();
        if (PlayerVelocityX > 0)
        {
            var tileX = FloorTile(PlayerX + PlayerWidth - 1);
            var top = FloorTile(PlayerY + 2 * SubpixelsPerPixel);
            var bottom = FloorTile(PlayerY + height - 1);
            for (var tileY = top; tileY <= bottom; tileY++)
            {
                if (!IsSolid(GetTile(tileX, tileY)))
                    continue;
                PlayerX = tileX * TileSubpixels - PlayerWidth;
                PlayerVelocityX = 0;
                break;
            }
        }
        else if (PlayerVelocityX < 0)
        {
            var tileX = FloorTile(PlayerX);
            var top = FloorTile(PlayerY + 2 * SubpixelsPerPixel);
            var bottom = FloorTile(PlayerY + height - 1);
            for (var tileY = top; tileY <= bottom; tileY++)
            {
                if (!IsSolid(GetTile(tileX, tileY)))
                    continue;
                PlayerX = (tileX + 1) * TileSubpixels;
                PlayerVelocityX = 0;
                break;
            }
        }
        PlayerX = Math.Max(PlayerX, cameraX);
    }

    private void MovePlayerVertical()
    {
        PlayerGrounded = false;
        PlayerY += PlayerVelocityY;
        var height = GetPlayerHeight();
        if (PlayerVelocityY > 0)
        {
            var tileY = FloorTile(PlayerY + height - 1);
            var left = FloorTile(PlayerX + 2 * SubpixelsPerPixel);
            var right = FloorTile(PlayerX + PlayerWidth - 3 * SubpixelsPerPixel);
            for (var tileX = left; tileX <= right; tileX++)
            {
                if (!IsSolid(GetTile(tileX, tileY)))
                    continue;
                PlayerY = tileY * TileSubpixels - height;
                PlayerVelocityY = 0;
                PlayerGrounded = true;
                break;
            }
        }
        else if (PlayerVelocityY < 0)
        {
            var tileY = FloorTile(PlayerY);
            var left = FloorTile(PlayerX + 2 * SubpixelsPerPixel);
            var right = FloorTile(PlayerX + PlayerWidth - 3 * SubpixelsPerPixel);
            for (var tileX = left; tileX <= right; tileX++)
            {
                var tile = GetTile(tileX, tileY);
                if (!IsSolid(tile) && !IsHiddenBlock(tile))
                    continue;
                PlayerY = (tileY + 1) * TileSubpixels;
                PlayerVelocityY = 0;
                HitBlock(tileX, tileY);
                break;
            }
        }
    }

    private void HitBlock(int x, int y)
    {
        var tile = GetTile(x, y);
        var cell = GetCell(x, y);
        var breaksBrick =
            tile == SmbTileKind.Brick &&
            cell.Contents == SmbBlockContents.Empty &&
            Power != SmbPlayerPower.Small;
        if (!breaksBrick)
            Emit(SmbEventKind.BlockBumped, x * TileSubpixels, y * TileSubpixels);
        switch (tile)
        {
            case SmbTileKind.Brick
                when cell.Contents != SmbBlockContents.Empty:
                ActivateBlockContents(x, y, cell);
                break;
            case SmbTileKind.Brick
                when Power != SmbPlayerPower.Small:
                tiles[x, y] = SmbTileKind.Empty;
                AddScore(50);
                Emit(SmbEventKind.BrickBroken, x * TileSubpixels, y * TileSubpixels);
                break;
            case SmbTileKind.QuestionCoin:
                tiles[x, y] = SmbTileKind.UsedBlock;
                CollectCoin(x * TileSubpixels, y * TileSubpixels);
                break;
            case SmbTileKind.QuestionPower:
                tiles[x, y] = SmbTileKind.UsedBlock;
                var itemKind = Power == SmbPlayerPower.Small
                    ? SmbItemKind.Mushroom
                    : SmbItemKind.FireFlower;
                items.Add(new SmbItem
                {
                    Kind = itemKind,
                    X = x * TileSubpixels,
                    Y = (y - 1) * TileSubpixels,
                    VelocityX = itemKind == SmbItemKind.Mushroom
                        ? EnemyWalkSpeed
                        : 0,
                    Active = true
                });
                Emit(SmbEventKind.PowerUpSpawned, x * TileSubpixels, y * TileSubpixels);
                break;
            case SmbTileKind.HiddenCoin:
                tiles[x, y] = SmbTileKind.UsedBlock;
                CollectCoin(x * TileSubpixels, y * TileSubpixels);
                break;
            case SmbTileKind.HiddenOneUp:
                tiles[x, y] = SmbTileKind.UsedBlock;
                SpawnBlockItem(x, y, SmbItemKind.OneUp);
                break;
        }
    }

    private void ActivateBlockContents(
        int x,
        int y,
        SmbTileCell cell)
    {
        switch (cell.Contents)
        {
            case SmbBlockContents.Coin:
                tiles[x, y] = SmbTileKind.UsedBlock;
                CollectCoin(x * TileSubpixels, y * TileSubpixels);
                break;
            case SmbBlockContents.MultiCoin:
                CollectCoin(x * TileSubpixels, y * TileSubpixels);
                if (cell.UsesRemaining > 1)
                {
                    tiles[x, y] = cell with
                    {
                        UsesRemaining = cell.UsesRemaining - 1
                    };
                }
                else
                {
                    tiles[x, y] = SmbTileKind.UsedBlock;
                }
                break;
            case SmbBlockContents.PowerUp:
                tiles[x, y] = SmbTileKind.UsedBlock;
                SpawnBlockItem(
                    x,
                    y,
                    Power == SmbPlayerPower.Small
                        ? SmbItemKind.Mushroom
                        : SmbItemKind.FireFlower);
                break;
            case SmbBlockContents.Star:
                tiles[x, y] = SmbTileKind.UsedBlock;
                SpawnBlockItem(x, y, SmbItemKind.Star);
                break;
            case SmbBlockContents.OneUp:
                tiles[x, y] = SmbTileKind.UsedBlock;
                SpawnBlockItem(x, y, SmbItemKind.OneUp);
                break;
            case SmbBlockContents.Vine:
                // Vine traversal is not part of the current WORLD 1-1 runtime.
                // Consume the block without substituting unrelated artwork.
                tiles[x, y] = SmbTileKind.UsedBlock;
                break;
        }
    }

    private void SpawnBlockItem(
        int x,
        int y,
        SmbItemKind itemKind)
    {
        items.Add(new SmbItem
        {
            Kind = itemKind,
            X = x * TileSubpixels,
            Y = (y - 1) * TileSubpixels,
            VelocityX = itemKind is
                SmbItemKind.FireFlower or SmbItemKind.Coin
                    ? 0
                    : EnemyWalkSpeed,
            VelocityY = itemKind == SmbItemKind.Star ? -480 : 0,
            Active = true
        });
        Emit(
            SmbEventKind.PowerUpSpawned,
            x * TileSubpixels,
            y * TileSubpixels,
            (int)itemKind);
    }

    private void StepEnemies()
    {
        foreach (var enemy in enemies)
        {
            if (!enemy.Active)
                continue;
            if (enemy.X >
                cameraX +
                (ViewportWidthPixels + 2 * TilePixels) * SubpixelsPerPixel)
            {
                continue;
            }
            if (enemy.SquashedFrames > 0)
            {
                enemy.SquashedFrames--;
                if (enemy.SquashedFrames == 0)
                    enemy.Active = false;
                continue;
            }

            enemy.VelocityY = Math.Min(TerminalVelocity, enemy.VelocityY + FallingGravity);
            MoveBodyHorizontal(
                enemy,
                14 * SubpixelsPerPixel,
                14 * SubpixelsPerPixel,
                reverseOnCollision: true);
            MoveBodyVertical(
                enemy,
                14 * SubpixelsPerPixel,
                14 * SubpixelsPerPixel,
                bounceOnGround: false);

            if (enemy.Y > level.Height * TileSubpixels + TileSubpixels)
                enemy.Active = false;
            if (enemy.X < cameraX - 2 * TileSubpixels)
                enemy.Active = false;
        }
    }

    private void StepItems()
    {
        foreach (var item in items)
        {
            if (!item.Active)
                continue;
            if (item.Kind == SmbItemKind.FireFlower ||
                item.Kind == SmbItemKind.Coin)
            {
                continue;
            }

            item.VelocityY = Math.Min(TerminalVelocity, item.VelocityY + FallingGravity);
            MoveBodyHorizontal(
                item,
                14 * SubpixelsPerPixel,
                14 * SubpixelsPerPixel,
                reverseOnCollision: true);
            MoveBodyVertical(
                item,
                14 * SubpixelsPerPixel,
                14 * SubpixelsPerPixel,
                bounceOnGround: item.Kind == SmbItemKind.Star);
            if (item.Y > level.Height * TileSubpixels + TileSubpixels)
                item.Active = false;
        }
    }

    private void StepProjectiles()
    {
        foreach (var projectile in projectiles)
        {
            if (!projectile.Active)
                continue;

            projectile.VelocityY = Math.Min(768, projectile.VelocityY + 72);
            MoveBodyHorizontal(
                projectile,
                8 * SubpixelsPerPixel,
                8 * SubpixelsPerPixel,
                reverseOnCollision: false);
            if (!projectile.Active)
                continue;
            MoveBodyVertical(
                projectile,
                8 * SubpixelsPerPixel,
                8 * SubpixelsPerPixel,
                bounceOnGround: true);

            foreach (var enemy in enemies)
            {
                if (!enemy.Active || enemy.SquashedFrames > 0)
                    continue;
                if (!Intersects(
                        projectile.X,
                        projectile.Y,
                        8 * SubpixelsPerPixel,
                        8 * SubpixelsPerPixel,
                        enemy.X,
                        enemy.Y,
                        14 * SubpixelsPerPixel,
                        14 * SubpixelsPerPixel))
                {
                    continue;
                }

                projectile.Active = false;
                enemy.Active = false;
                AddScore(200);
                Emit(SmbEventKind.EnemyDefeated, enemy.X, enemy.Y, 200);
                break;
            }

            var leftBound = cameraX - TileSubpixels;
            var rightBound = cameraX +
                (ViewportWidthPixels + TilePixels) * SubpixelsPerPixel;
            if (projectile.X < leftBound || projectile.X > rightBound)
                projectile.Active = false;
        }
        projectiles.RemoveAll(projectile => !projectile.Active);
    }

    private void ResolvePlayerEnemyCollisions()
    {
        var playerHeight = GetPlayerHeight();
        foreach (var enemy in enemies)
        {
            if (!enemy.Active || enemy.SquashedFrames > 0)
                continue;
            if (!Intersects(
                    PlayerX,
                    PlayerY,
                    PlayerWidth,
                    playerHeight,
                    enemy.X,
                    enemy.Y,
                    14 * SubpixelsPerPixel,
                    14 * SubpixelsPerPixel))
            {
                continue;
            }

            if (starFrames > 0)
            {
                enemy.Active = false;
                AddScore(200);
                Emit(SmbEventKind.EnemyDefeated, enemy.X, enemy.Y, 200);
                continue;
            }

            var playerBottomBeforeMove =
                PlayerY + playerHeight - Math.Max(PlayerVelocityY, 0);
            if (PlayerVelocityY > 0 &&
                playerBottomBeforeMove <= enemy.Y + 4 * SubpixelsPerPixel)
            {
                enemy.SquashedFrames = 30;
                PlayerVelocityY = -720;
                AddScore(100);
                Emit(SmbEventKind.Stomp, enemy.X, enemy.Y, 100);
                continue;
            }

            HurtPlayer();
            if (State != SmbGameState.Running)
                return;
        }
    }

    private void ResolvePlayerItemCollisions()
    {
        var playerHeight = GetPlayerHeight();
        foreach (var item in items)
        {
            if (!item.Active ||
                !Intersects(
                    PlayerX,
                    PlayerY,
                    PlayerWidth,
                    playerHeight,
                    item.X,
                    item.Y,
                    14 * SubpixelsPerPixel,
                    14 * SubpixelsPerPixel))
            {
                continue;
            }

            item.Active = false;
            switch (item.Kind)
            {
                case SmbItemKind.Coin:
                    CollectCoin(item.X, item.Y);
                    break;
                case SmbItemKind.Mushroom:
                    GrowPlayer(SmbPlayerPower.Large);
                    AddScore(1000);
                    break;
                case SmbItemKind.FireFlower:
                    GrowPlayer(SmbPlayerPower.Fire);
                    AddScore(1000);
                    break;
                case SmbItemKind.Star:
                    starFrames = 12 * FramesPerSecond;
                    AddScore(1000);
                    break;
                case SmbItemKind.OneUp:
                    Lives = Math.Min(99, Lives + 1);
                    Emit(SmbEventKind.OneUp, item.X, item.Y);
                    break;
            }
            Emit(SmbEventKind.PowerUpCollected, item.X, item.Y, (int)item.Kind);
        }
        items.RemoveAll(item => !item.Active);
    }

    private void GrowPlayer(SmbPlayerPower targetPower)
    {
        if (targetPower <= Power)
            return;
        var oldHeight = GetPlayerHeight();
        Power = targetPower;
        var newHeight = GetPlayerHeight();
        PlayerY -= newHeight - oldHeight;
    }

    private void HurtPlayer()
    {
        if (invulnerabilityFrames > 0)
            return;

        if (Power == SmbPlayerPower.Fire)
        {
            Emit(SmbEventKind.PlayerHurt, PlayerX, PlayerY);
            Power = SmbPlayerPower.Large;
            invulnerabilityFrames = 120;
            return;
        }
        if (Power == SmbPlayerPower.Large)
        {
            Emit(SmbEventKind.PlayerHurt, PlayerX, PlayerY);
            var oldHeight = GetPlayerHeight();
            Power = SmbPlayerPower.Small;
            PlayerY += oldHeight - GetPlayerHeight();
            invulnerabilityFrames = 120;
            return;
        }
        BeginDeath();
    }

    private void BeginDeath()
    {
        if (State != SmbGameState.Running)
            return;
        State = SmbGameState.PlayerDying;
        stateFramesRemaining = 90;
        PlayerVelocityX = 0;
        PlayerVelocityY = -960;
        Emit(SmbEventKind.PlayerDied, PlayerX, PlayerY);
    }

    private void StepPlayerDying()
    {
        PlayerVelocityY = Math.Min(TerminalVelocity, PlayerVelocityY + FallingGravity);
        PlayerY += PlayerVelocityY;
        stateFramesRemaining--;
        if (stateFramesRemaining > 0)
            return;

        Lives--;
        if (Lives <= 0)
        {
            Lives = 0;
            State = SmbGameState.GameOver;
            Emit(SmbEventKind.GameOver, PlayerX, PlayerY);
            return;
        }

        LoadLevel(levelIndex, preserveScore: true);
        State = SmbGameState.Ready;
    }

    private void BeginCourseClear()
    {
        State = SmbGameState.LevelComplete;
        courseClearPhase = SmbCourseClearPhase.FlagSlide;
        courseClearPhaseFramesRemaining = 0;
        courseClearPlayerVisible = true;
        PlayerVelocityX = 0;
        PlayerVelocityY = 0;
        PlayerFacesRight = true;
        PlayerGrounded = false;
        PlayerX = level.GoalX - PlayerWidth;
        PlayerY = Math.Clamp(
            PlayerY,
            2 * TileSubpixels,
            GetCourseClearPlayerBottomY());

        courseClearFlagY = CourseClearFlagStartY;
        courseClearScoreY = CourseClearFlagBottomY;
        courseClearFlagpoleScore = ResolveFlagpoleScore(PlayerY);
        courseClearTimeAtGoal = TimeSeconds;
        courseClearTimeBonusScore = courseClearTimeAtGoal * 50;
        courseClearCastleFlagY = CourseClearCastleFlagBottomY;
        courseClearFireworksRemaining =
            ResolveCourseClearFireworkCount(courseClearTimeAtGoal);
        courseClearFireworkOrdinal = 0;
        courseClearFireworkFramesRemaining = 0;

        AddScore(courseClearFlagpoleScore);
        Emit(
            SmbEventKind.LevelCompleted,
            PlayerX,
            PlayerY,
            courseClearFlagpoleScore);
    }

    private void StepLevelComplete()
    {
        switch (courseClearPhase)
        {
            case SmbCourseClearPhase.FlagSlide:
                StepCourseClearFlagSlide();
                break;
            case SmbCourseClearPhase.Turn:
                StepCourseClearTurn();
                break;
            case SmbCourseClearPhase.CastleWalk:
                StepCourseClearCastleWalk();
                break;
            case SmbCourseClearPhase.TimeBonus:
                StepCourseClearTimeBonus();
                break;
            case SmbCourseClearPhase.CastleFlag:
                StepCourseClearCastleFlag();
                break;
            case SmbCourseClearPhase.Fireworks:
                StepCourseClearFireworks();
                break;
            case SmbCourseClearPhase.OutroDelay:
                StepCourseClearOutroDelay();
                break;
            case SmbCourseClearPhase.Summary:
                StepCourseClearSummary();
                break;
        }
    }

    private void StepCourseClearFlagSlide()
    {
        var playerBottomY = GetCourseClearPlayerBottomY();
        PlayerY = Math.Min(
            playerBottomY,
            PlayerY + CourseClearSlideSpeed);
        courseClearFlagY = Math.Min(
            CourseClearFlagBottomY,
            courseClearFlagY + CourseClearSlideSpeed);
        courseClearScoreY = Math.Max(
            4 * TileSubpixels,
            courseClearScoreY - CourseClearSlideSpeed);
        if (PlayerY < playerBottomY ||
            courseClearFlagY < CourseClearFlagBottomY)
        {
            return;
        }

        PlayerGrounded = true;
        PlayerX = level.GoalX + 4 * SubpixelsPerPixel;
        courseClearPhase = SmbCourseClearPhase.Turn;
        courseClearPhaseFramesRemaining = CourseClearTurnFrames;
    }

    private void StepCourseClearTurn()
    {
        courseClearPhaseFramesRemaining--;
        if (courseClearPhaseFramesRemaining > 0)
            return;

        courseClearPhase = SmbCourseClearPhase.CastleWalk;
        PlayerX = level.GoalX + TileSubpixels;
        PlayerY = GetCourseClearPlayerBottomY();
        PlayerVelocityX = CourseClearWalkSpeed;
        PlayerFacesRight = true;
        PlayerGrounded = true;
    }

    private void StepCourseClearCastleWalk()
    {
        PlayerVelocityX = CourseClearWalkSpeed;
        PlayerX += PlayerVelocityX;
        UpdateCourseClearCamera();

        var hideX =
            level.GoalX +
            CourseClearCastleOffsetTiles * TileSubpixels;
        if (PlayerX < hideX)
            return;

        PlayerX = hideX;
        PlayerVelocityX = 0;
        courseClearPlayerVisible = false;
        courseClearPhase = SmbCourseClearPhase.TimeBonus;
        TimeFramesRemaining = TimeSeconds * FramesPerSecond;
    }

    private void StepCourseClearTimeBonus()
    {
        if (TimeFramesRemaining > 0)
        {
            TimeFramesRemaining = Math.Max(
                0,
                TimeFramesRemaining - FramesPerSecond);
            AddScore(50);
            Emit(SmbEventKind.TimeBonusTick, PlayerX, PlayerY);
        }
        if (TimeFramesRemaining > 0)
            return;

        courseClearPhase = SmbCourseClearPhase.CastleFlag;
        courseClearPhaseFramesRemaining =
            CourseClearCastleFlagDelayFrames;
    }

    private void StepCourseClearCastleFlag()
    {
        if (courseClearPhaseFramesRemaining > 0)
        {
            courseClearPhaseFramesRemaining--;
            return;
        }

        courseClearCastleFlagY = Math.Max(
            CourseClearCastleFlagTopY,
            courseClearCastleFlagY - CourseClearSlideSpeed);
        if (courseClearCastleFlagY > CourseClearCastleFlagTopY)
            return;

        if (courseClearFireworksRemaining > 0)
        {
            courseClearPhase = SmbCourseClearPhase.Fireworks;
            BeginCourseClearFirework();
            return;
        }

        BeginCourseClearOutroDelay();
    }

    private void StepCourseClearFireworks()
    {
        courseClearFireworkFramesRemaining--;
        if (courseClearFireworkFramesRemaining > 0)
            return;

        courseClearFireworksRemaining--;
        if (courseClearFireworksRemaining > 0)
        {
            courseClearFireworkOrdinal++;
            BeginCourseClearFirework();
            return;
        }

        BeginCourseClearOutroDelay();
    }

    private void BeginCourseClearFirework()
    {
        courseClearFireworkFramesRemaining = CourseClearFireworkFrames;
        var (fireworkX, fireworkY) = ResolveFireworkPosition(
            courseClearFireworkOrdinal);
        Emit(SmbEventKind.Firework, fireworkX, fireworkY);
    }

    private void BeginCourseClearOutroDelay()
    {
        courseClearPhase = SmbCourseClearPhase.OutroDelay;
        courseClearPhaseFramesRemaining = CourseClearOutroDelayFrames;
    }

    private void StepCourseClearOutroDelay()
    {
        courseClearPhaseFramesRemaining--;
        if (courseClearPhaseFramesRemaining > 0)
            return;

        courseClearPhase = SmbCourseClearPhase.Summary;
        courseClearPhaseFramesRemaining =
            CourseClearNextLevelSummaryFrames;
    }

    private void StepCourseClearSummary()
    {
        var nextLevel = levelIndex + 1;
        if (nextLevel >= campaign.Levels.Count)
            return;

        courseClearPhaseFramesRemaining--;
        if (courseClearPhaseFramesRemaining > 0)
            return;

        LoadLevel(nextLevel, preserveScore: true);
        State = SmbGameState.Ready;
    }

    private int GetCourseClearPlayerBottomY() =>
        13 * TileSubpixels - GetPlayerHeight();

    private static int ResolveFlagpoleScore(int playerY)
    {
        var heightFromTop =
            playerY / SubpixelsPerPixel -
            2 * TilePixels;
        return heightFromTop switch
        {
            <= 16 => 5000,
            <= 48 => 2000,
            <= 80 => 800,
            <= 112 => 400,
            _ => 100
        };
    }

    private static int ResolveCourseClearFireworkCount(int timeAtGoal) =>
        (timeAtGoal % 10) switch
        {
            1 => 1,
            3 => 3,
            6 => 6,
            _ => 0
        };

    private void UpdateCourseClearCamera()
    {
        var targetCamera = Math.Max(
            cameraX,
            PlayerX - 6 * TileSubpixels);
        var maximumCamera = Math.Max(
            0,
            level.Width * TileSubpixels -
            ViewportWidthPixels * SubpixelsPerPixel);
        cameraX = Math.Clamp(targetCamera, 0, maximumCamera);
    }

    private void LoadLevel(int index, bool preserveScore)
    {
        levelIndex = Math.Clamp(index, 0, campaign.Levels.Count - 1);
        level = campaign.Levels[levelIndex];
        tiles = (SmbTileCell[,])level.Tiles.Clone();
        enemies.Clear();
        enemies.AddRange(level.EnemySpawns.Select(spawn => new SmbEnemy
        {
            Kind = spawn.Kind,
            X = spawn.X,
            Y = spawn.Y,
            VelocityX = -EnemyWalkSpeed,
            Active = true
        }));
        items.Clear();
        projectiles.Clear();
        events.Clear();
        PlayerX = level.SpawnX;
        PlayerY = level.SpawnY;
        PlayerVelocityX = 0;
        PlayerVelocityY = 0;
        PlayerGrounded = false;
        PlayerFacesRight = true;
        Power = SmbPlayerPower.Small;
        TimeFramesRemaining = level.TimeLimitSeconds * FramesPerSecond;
        cameraX = 0;
        invulnerabilityFrames = 0;
        starFrames = 0;
        fireCooldownFrames = 0;
        stateFramesRemaining = 0;
        courseClearPhase = SmbCourseClearPhase.None;
        courseClearPhaseFramesRemaining = 0;
        courseClearFlagY = CourseClearFlagStartY;
        courseClearScoreY = CourseClearFlagBottomY;
        courseClearFlagpoleScore = 0;
        courseClearTimeBonusScore = 0;
        courseClearTimeAtGoal = 0;
        courseClearPlayerVisible = false;
        courseClearCastleFlagY = CourseClearCastleFlagBottomY;
        courseClearFireworksRemaining = 0;
        courseClearFireworkOrdinal = 0;
        courseClearFireworkFramesRemaining = 0;
        previousInput = default;
        if (!preserveScore)
        {
            Score = 0;
            Coins = 0;
            Lives = Math.Max(Lives, 3);
        }
    }

    private void CollectCoin(int x, int y)
    {
        Coins++;
        AddScore(200);
        if (Coins >= 100)
        {
            Coins -= 100;
            Lives = Math.Min(99, Lives + 1);
            Emit(SmbEventKind.OneUp, x, y);
        }
        Emit(SmbEventKind.CoinCollected, x, y, 200);
    }

    private void AddScore(int value)
    {
        Score = Math.Min(9_999_999, Score + value);
    }

    private void Emit(SmbEventKind kind, int x, int y, int value = 0)
    {
        events.Add(new SmbEvent(kind, x, y, value));
    }

    private int GetPlayerHeight() =>
        Power == SmbPlayerPower.Small
            ? SmallPlayerHeight
            : LargePlayerHeight;

    private SmbSpriteKey ResolvePlayerSprite()
    {
        if (State == SmbGameState.PlayerDying)
            return SmbSpriteKey.PlayerDeath;
        if (State == SmbGameState.LevelComplete)
            return ResolveCourseClearPlayerSprite();

        var jumping = !PlayerGrounded;
        var moving = Math.Abs(PlayerVelocityX) > 24;
        var runFrame = (Frame / 5) % 3;
        return (Power, jumping, moving, PlayerFacesRight, runFrame) switch
        {
            (SmbPlayerPower.Small, true, _, true, _) =>
                SmbSpriteKey.PlayerSmallJumpRight,
            (SmbPlayerPower.Small, true, _, false, _) =>
                SmbSpriteKey.PlayerSmallJumpLeft,
            (SmbPlayerPower.Small, false, false, true, _) =>
                SmbSpriteKey.PlayerSmallIdleRight,
            (SmbPlayerPower.Small, false, false, false, _) =>
                SmbSpriteKey.PlayerSmallIdleLeft,
            (SmbPlayerPower.Small, false, true, true, 0) =>
                SmbSpriteKey.PlayerSmallRun1Right,
            (SmbPlayerPower.Small, false, true, true, 1) =>
                SmbSpriteKey.PlayerSmallRun2Right,
            (SmbPlayerPower.Small, false, true, true, _) =>
                SmbSpriteKey.PlayerSmallRun3Right,
            (SmbPlayerPower.Small, false, true, false, 0) =>
                SmbSpriteKey.PlayerSmallRun1Left,
            (SmbPlayerPower.Small, false, true, false, 1) =>
                SmbSpriteKey.PlayerSmallRun2Left,
            (SmbPlayerPower.Small, false, true, false, _) =>
                SmbSpriteKey.PlayerSmallRun3Left,

            (SmbPlayerPower.Large, true, _, true, _) =>
                SmbSpriteKey.PlayerLargeJumpRight,
            (SmbPlayerPower.Large, true, _, false, _) =>
                SmbSpriteKey.PlayerLargeJumpLeft,
            (SmbPlayerPower.Large, false, false, true, _) =>
                SmbSpriteKey.PlayerLargeIdleRight,
            (SmbPlayerPower.Large, false, false, false, _) =>
                SmbSpriteKey.PlayerLargeIdleLeft,
            (SmbPlayerPower.Large, false, true, true, 0) =>
                SmbSpriteKey.PlayerLargeRun1Right,
            (SmbPlayerPower.Large, false, true, true, 1) =>
                SmbSpriteKey.PlayerLargeRun2Right,
            (SmbPlayerPower.Large, false, true, true, _) =>
                SmbSpriteKey.PlayerLargeRun3Right,
            (SmbPlayerPower.Large, false, true, false, 0) =>
                SmbSpriteKey.PlayerLargeRun1Left,
            (SmbPlayerPower.Large, false, true, false, 1) =>
                SmbSpriteKey.PlayerLargeRun2Left,
            (SmbPlayerPower.Large, false, true, false, _) =>
                SmbSpriteKey.PlayerLargeRun3Left,

            (SmbPlayerPower.Fire, true, _, true, _) =>
                SmbSpriteKey.PlayerFireJumpRight,
            (SmbPlayerPower.Fire, true, _, false, _) =>
                SmbSpriteKey.PlayerFireJumpLeft,
            (SmbPlayerPower.Fire, false, false, true, _) =>
                SmbSpriteKey.PlayerFireIdleRight,
            (SmbPlayerPower.Fire, false, false, false, _) =>
                SmbSpriteKey.PlayerFireIdleLeft,
            (SmbPlayerPower.Fire, false, true, true, 0) =>
                SmbSpriteKey.PlayerFireRun1Right,
            (SmbPlayerPower.Fire, false, true, true, 1) =>
                SmbSpriteKey.PlayerFireRun2Right,
            (SmbPlayerPower.Fire, false, true, true, _) =>
                SmbSpriteKey.PlayerFireRun3Right,
            (SmbPlayerPower.Fire, false, true, false, 0) =>
                SmbSpriteKey.PlayerFireRun1Left,
            (SmbPlayerPower.Fire, false, true, false, 1) =>
                SmbSpriteKey.PlayerFireRun2Left,
            _ => SmbSpriteKey.PlayerFireRun3Left
        };
    }

    private SmbSpriteKey ResolveCourseClearPlayerSprite()
    {
        if (courseClearPhase == SmbCourseClearPhase.Turn)
        {
            return Power switch
            {
                SmbPlayerPower.Small =>
                    SmbSpriteKey.PlayerSmallFlagpoleTurn,
                SmbPlayerPower.Large =>
                    SmbSpriteKey.PlayerLargeFlagpoleTurn,
                _ => SmbSpriteKey.PlayerFireFlagpoleTurn
            };
        }

        if (courseClearPhase == SmbCourseClearPhase.FlagSlide)
        {
            var secondFrame = (Frame / 8) % 2 != 0;
            return (Power, secondFrame) switch
            {
                (SmbPlayerPower.Small, false) =>
                    SmbSpriteKey.PlayerSmallFlagpole1,
                (SmbPlayerPower.Small, true) =>
                    SmbSpriteKey.PlayerSmallFlagpole2,
                (SmbPlayerPower.Large, false) =>
                    SmbSpriteKey.PlayerLargeFlagpole1,
                (SmbPlayerPower.Large, true) =>
                    SmbSpriteKey.PlayerLargeFlagpole2,
                (SmbPlayerPower.Fire, false) =>
                    SmbSpriteKey.PlayerFireFlagpole1,
                _ => SmbSpriteKey.PlayerFireFlagpole2
            };
        }

        var runFrame = (Frame / 5) % 3;
        return (Power, runFrame) switch
        {
            (SmbPlayerPower.Small, 0) =>
                SmbSpriteKey.PlayerSmallRun1Right,
            (SmbPlayerPower.Small, 1) =>
                SmbSpriteKey.PlayerSmallRun2Right,
            (SmbPlayerPower.Small, _) =>
                SmbSpriteKey.PlayerSmallRun3Right,
            (SmbPlayerPower.Large, 0) =>
                SmbSpriteKey.PlayerLargeRun1Right,
            (SmbPlayerPower.Large, 1) =>
                SmbSpriteKey.PlayerLargeRun2Right,
            (SmbPlayerPower.Large, _) =>
                SmbSpriteKey.PlayerLargeRun3Right,
            (SmbPlayerPower.Fire, 0) =>
                SmbSpriteKey.PlayerFireRun1Right,
            (SmbPlayerPower.Fire, 1) =>
                SmbSpriteKey.PlayerFireRun2Right,
            _ => SmbSpriteKey.PlayerFireRun3Right
        };
    }

    private SmbSpriteKey ResolveEnemySprite(SmbEnemy enemy)
    {
        if (enemy.SquashedFrames > 0)
        {
            return enemy.Kind == SmbEnemyKind.Goomba
                ? SmbSpriteKey.GoombaSquashed
                : SmbSpriteKey.KoopaShell;
        }
        if (enemy.Kind == SmbEnemyKind.Goomba)
        {
            return (Frame / 8) % 2 == 0
                ? SmbSpriteKey.GoombaWalk1
                : SmbSpriteKey.GoombaWalk2;
        }
        var facesRight = enemy.VelocityX > 0;
        return ((Frame / 8) % 2, facesRight) switch
        {
            (0, true) => SmbSpriteKey.KoopaWalk1Right,
            (1, true) => SmbSpriteKey.KoopaWalk2Right,
            (0, false) => SmbSpriteKey.KoopaWalk1Left,
            _ => SmbSpriteKey.KoopaWalk2Left
        };
    }

    private SmbSpriteKey ResolveItemSprite(SmbItem item)
    {
        return item.Kind switch
        {
            SmbItemKind.Coin => ((Frame / 4) % 3) switch
            {
                0 => SmbSpriteKey.Coin1,
                1 => SmbSpriteKey.Coin2,
                _ => SmbSpriteKey.Coin3
            },
            SmbItemKind.Mushroom => SmbSpriteKey.Mushroom,
            SmbItemKind.FireFlower => (Frame / 8) % 2 == 0
                ? SmbSpriteKey.FireFlower1
                : SmbSpriteKey.FireFlower2,
            SmbItemKind.Star => (Frame / 4) % 2 == 0
                ? SmbSpriteKey.Star1
                : SmbSpriteKey.Star2,
            SmbItemKind.OneUp => SmbSpriteKey.OneUp,
            _ => SmbSpriteKey.None
        };
    }

    private void MoveBodyHorizontal(
        SmbBody body,
        int width,
        int height,
        bool reverseOnCollision)
    {
        body.X += body.VelocityX;
        if (body.VelocityX > 0)
        {
            var tileX = FloorTile(body.X + width - 1);
            var top = FloorTile(body.Y + 1);
            var bottom = FloorTile(body.Y + height - 1);
            for (var tileY = top; tileY <= bottom; tileY++)
            {
                if (!IsSolid(GetTile(tileX, tileY)))
                    continue;
                body.X = tileX * TileSubpixels - width;
                if (reverseOnCollision)
                    body.VelocityX = -Math.Abs(body.VelocityX);
                else
                    body.Active = false;
                return;
            }
        }
        else if (body.VelocityX < 0)
        {
            var tileX = FloorTile(body.X);
            var top = FloorTile(body.Y + 1);
            var bottom = FloorTile(body.Y + height - 1);
            for (var tileY = top; tileY <= bottom; tileY++)
            {
                if (!IsSolid(GetTile(tileX, tileY)))
                    continue;
                body.X = (tileX + 1) * TileSubpixels;
                if (reverseOnCollision)
                    body.VelocityX = Math.Abs(body.VelocityX);
                else
                    body.Active = false;
                return;
            }
        }
    }

    private void MoveBodyVertical(
        SmbBody body,
        int width,
        int height,
        bool bounceOnGround)
    {
        body.Y += body.VelocityY;
        if (body.VelocityY > 0)
        {
            var tileY = FloorTile(body.Y + height - 1);
            var left = FloorTile(body.X + 1);
            var right = FloorTile(body.X + width - 2);
            for (var tileX = left; tileX <= right; tileX++)
            {
                if (!IsSolid(GetTile(tileX, tileY)))
                    continue;
                body.Y = tileY * TileSubpixels - height;
                body.VelocityY = bounceOnGround ? -576 : 0;
                return;
            }
        }
        else if (body.VelocityY < 0)
        {
            var tileY = FloorTile(body.Y);
            var left = FloorTile(body.X + 1);
            var right = FloorTile(body.X + width - 2);
            for (var tileX = left; tileX <= right; tileX++)
            {
                if (!IsSolid(GetTile(tileX, tileY)))
                    continue;
                body.Y = (tileY + 1) * TileSubpixels;
                body.VelocityY = 0;
                return;
            }
        }
    }

    private static bool IsSolid(SmbTileKind tile)
    {
        return tile is
            SmbTileKind.Ground or
            SmbTileKind.Brick or
            SmbTileKind.QuestionCoin or
            SmbTileKind.QuestionPower or
            SmbTileKind.UsedBlock or
            SmbTileKind.HardBlock or
            SmbTileKind.Pipe;
    }

    private static bool IsHiddenBlock(SmbTileKind tile) =>
        tile is SmbTileKind.HiddenCoin or SmbTileKind.HiddenOneUp;

    private static bool Intersects(
        int ax,
        int ay,
        int aw,
        int ah,
        int bx,
        int by,
        int bw,
        int bh)
    {
        return ax < bx + bw &&
            ax + aw > bx &&
            ay < by + bh &&
            ay + ah > by;
    }

    private static int FloorTile(int subpixel)
    {
        if (subpixel >= 0)
            return subpixel / TileSubpixels;
        return ((subpixel + 1) / TileSubpixels) - 1;
    }

    private static int Approach(int value, int target, int amount)
    {
        return value < target
            ? Math.Min(value + amount, target)
            : Math.Max(value - amount, target);
    }

    private abstract class SmbBody
    {
        public int X { get; set; }
        public int Y { get; set; }
        public int VelocityX { get; set; }
        public int VelocityY { get; set; }
        public bool Active { get; set; }
    }

    private sealed class SmbEnemy : SmbBody
    {
        public SmbEnemyKind Kind { get; init; }
        public int SquashedFrames { get; set; }
    }

    private sealed class SmbItem : SmbBody
    {
        public SmbItemKind Kind { get; init; }
    }

    private sealed class SmbProjectile : SmbBody;
}
