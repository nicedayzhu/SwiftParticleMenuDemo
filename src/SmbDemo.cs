using System.Text.Json;
using Microsoft.Extensions.Logging;
using SwiftlyS2.Shared;
using SwiftlyS2.Shared.Commands;
using SwiftlyS2.Shared.EntitySystem;
using SwiftlyS2.Shared.Events;
using SwiftlyS2.Shared.Misc;
using SwiftlyS2.Shared.Natives;
using SwiftlyS2.Shared.Players;
using SwiftlyS2.Shared.ProtobufDefinitions;
using SwiftlyS2.Shared.SchemaDefinitions;
using SwiftlyS2.Shared.Sounds;
using SwiftParticleMenuDemo.Smb;

namespace SwiftParticleMenuDemo;

public sealed partial class SwiftParticleMenuDemoPlugin
{
    private const string SmbCampaignFileName = "smb_campaign.json";
    private const string SmbLocalCampaignFileName =
        "smb_campaign.local.json";
    private const string SmbAssetManifestFileName = "smb_asset_manifest.json";
    private const string SmbLocalAssetManifestFileName =
        "smb_asset_manifest.local.json";
    private const string SmbMusicSoundEventResource =
        "soundevents/soundevents_swift_particle_menu_smb.vsndevts";
    // One off-screen buffer column enters from the right during pixel scrolling.
    private const int SmbTileColumns = 17;
    private const int SmbTileRows = 15;
    private const int SmbFirstParticleTileRow = 2;
    private const int SmbTileGroupsPerRow = 2;
    private const int SmbTilesPerGroup =
        (SmbTileColumns + SmbTileGroupsPerRow - 1) /
        SmbTileGroupsPerRow;
    private const int SmbActorSlots = 48;
    private const int SmbActorsPerGroup = 4;
    private const int SmbActorGroups =
        SmbActorSlots / SmbActorsPerGroup;
    private const double SmbFixedFrameMilliseconds =
        1000.0 / SmbGame.FramesPerSecond;
    // The simulation remains 60 Hz. A 15 ms threshold lets the networked
    // particle presentation follow each frame of a 64-tick server; lazy roots
    // and value-change caching keep the per-tick control-point work bounded.
    private const long SmbRenderSyncIntervalMs = 15;
    private const int SmbMaximumCatchUpFrames = 6;

    private readonly Dictionary<int, SmbSession> smbSessions = [];
    private readonly Dictionary<int, long> smbChatToggleAtMs = [];
    private readonly List<KeyValuePair<int, SmbSession>> smbTickSnapshot = [];
    private SmbCampaign smbCampaign =
        SmbCampaign.CreateDevelopmentCampaign();
    private SmbAssetManifest smbAssets =
        SmbAssetManifest.Missing("not initialized");

    [Command(
        "smb",
        registerRaw: true,
        helpText: "Open the private Super Mario Bros. particle game.")]
    public void SmbCommand(ICommandContext context)
    {
        ToggleSmbFromCommand(context);
    }

    [Command(
        "smb_core_test",
        registerRaw: true,
        helpText: "Run renderer-independent deterministic SMB checks.")]
    public void SmbCoreTestCommand(ICommandContext context)
    {
        try
        {
            var first = new SmbGame(smbCampaign);
            var second = new SmbGame(smbCampaign);
            for (var frame = 0; frame < 600; frame++)
            {
                var input = new SmbInput(
                    Left: frame % 240 >= 180,
                    Right: frame % 240 < 180,
                    Jump: frame % 90 is >= 10 and < 30,
                    Run: frame % 120 < 80,
                    Fire: frame % 50 == 0);
                first.Step(input);
                second.Step(input);
            }

            var deterministic =
                first.PlayerX == second.PlayerX &&
                first.PlayerY == second.PlayerY &&
                first.Score == second.Score &&
                first.State == second.State;
            var snapshot = first.BuildRenderSnapshot(
                SmbTileColumns,
                SmbTileRows);
            if (!deterministic ||
                snapshot.Tiles.GetLength(0) != SmbTileColumns ||
                snapshot.Tiles.GetLength(1) != SmbTileRows)
            {
                throw new InvalidOperationException(
                    "Deterministic simulation or render contract check failed.");
            }

            var level = smbCampaign.Levels[0];
            if (level.Id == "1-1" &&
                level.EnemySpawns.Count > 0 &&
                level.EnemySpawns[0].X - level.SpawnX <
                16 * SmbGame.TileSubpixels)
            {
                throw new InvalidOperationException(
                    "WORLD 1-1 first enemy is missing the initial NES screen offset.");
            }

            var inputCheck = new SmbGame(smbCampaign);
            var initialX = inputCheck.PlayerX;
            for (var frame = 0; frame < 30; frame++)
                inputCheck.Step(new SmbInput(Right: true, Run: true));
            if (inputCheck.PlayerX <= initialX ||
                inputCheck.State != SmbGameState.Running)
            {
                throw new InvalidOperationException(
                    "Movement input or initial survival check failed.");
            }

            context.Reply(
                $"[SMB] Core test passed: 600 frames, " +
                $"level={first.LevelId}, inputX={inputCheck.PlayerX}, " +
                $"particleRoots={1 + (SmbTileRows - SmbFirstParticleTileRow) * SmbTileGroupsPerRow + SmbActorGroups + 1}.");
        }
        catch (Exception ex)
        {
            Logger.LogError(ex, "SMB core self-test failed.");
            context.Reply($"[SMB] Core test failed: {ex.Message}");
        }
    }

    private void InitializeSmbRuntime()
    {
        smbCampaign = LoadSmbCampaign();
        smbAssets = LoadSmbAssetManifest();
        Logger.LogInformation(
            "SMB runtime initialized: levels={LevelCount}, assetsReady={AssetsReady}, " +
            "assetPack={AssetPack}, reason={Reason}.",
            smbCampaign.Levels.Count,
            smbAssets.IsReady,
            string.IsNullOrWhiteSpace(smbAssets.AssetPackId)
                ? "none"
                : smbAssets.AssetPackId,
            smbAssets.ReadinessReason);
    }

    private SmbCampaign LoadSmbCampaign()
    {
        var localPath = Path.Combine(
            Core.PluginPath,
            SmbLocalCampaignFileName);
        var path = File.Exists(localPath)
            ? localPath
            : Path.Combine(Core.PluginPath, SmbCampaignFileName);
        if (!File.Exists(path))
        {
            Logger.LogWarning(
                "SMB campaign not found at {Path}; using the built-in development course.",
                path);
            return SmbCampaign.CreateDevelopmentCampaign();
        }

        try
        {
            return SmbCampaign.LoadJson(File.ReadAllText(path));
        }
        catch (Exception ex)
        {
            Logger.LogWarning(
                ex,
                "SMB campaign at {Path} is invalid; using the built-in development course.",
                path);
            return SmbCampaign.CreateDevelopmentCampaign();
        }
    }

    private SmbAssetManifest LoadSmbAssetManifest()
    {
        var localPath = Path.Combine(
            Core.PluginPath,
            SmbLocalAssetManifestFileName);
        var path = File.Exists(localPath)
            ? localPath
            : Path.Combine(Core.PluginPath, SmbAssetManifestFileName);
        if (!File.Exists(path))
            return SmbAssetManifest.Missing($"manifest not found: {path}");

        try
        {
            var manifest = JsonSerializer.Deserialize<SmbAssetManifest>(
                File.ReadAllText(path),
                new JsonSerializerOptions
                {
                    PropertyNameCaseInsensitive = true,
                    ReadCommentHandling = JsonCommentHandling.Skip,
                    AllowTrailingCommas = true
                });
            return SmbAssetManifest.Normalize(manifest);
        }
        catch (Exception ex)
        {
            Logger.LogWarning(ex, "Failed to load SMB asset manifest at {Path}.", path);
            return SmbAssetManifest.Missing(ex.Message);
        }
    }

    private void AddSmbPrecacheResources(
        IOnPrecacheResourceEvent @event,
        ref int resourceCount)
    {
        if (!smbAssets.IsReady)
            return;

        foreach (var resource in smbAssets.EnumerateParticleResources())
        {
            @event.AddItem(resource);
            resourceCount++;
        }
        foreach (var sound in smbAssets.EventSounds.Values.Distinct())
        {
            if (string.IsNullOrWhiteSpace(sound))
                continue;
            @event.AddItem(sound);
            resourceCount++;
        }
        foreach (var sound in smbAssets.MusicTracks.Values
            .Select(track => track.Path)
            .Distinct())
        {
            if (string.IsNullOrWhiteSpace(sound))
                continue;
            @event.AddItem(sound);
            resourceCount++;
        }
        @event.AddItem(SmbMusicSoundEventResource);
        resourceCount++;
    }

    private static bool IsSmbChatAlias(string command)
    {
        return command.Equals("smb", StringComparison.OrdinalIgnoreCase) ||
            command.Equals("!smb", StringComparison.OrdinalIgnoreCase) ||
            command.Equals(".smb", StringComparison.OrdinalIgnoreCase);
    }

    private HookResult ToggleSmbFromChat(
        int playerId,
        string text,
        bool teamOnly)
    {
        var player = Core.PlayerManager.GetPlayer(playerId);
        if (player?.IsValid != true)
            return HookResult.Handled;

        Logger.LogInformation(
            "SMB chat alias received from slot {Slot}: {Text} teamOnly={TeamOnly}.",
            playerId,
            text,
            teamOnly);
        ToggleSmb(player, message => player.SendChat(message), "chat");
        smbChatToggleAtMs[player.Slot] = Environment.TickCount64;
        return HookResult.Stop;
    }

    private void ToggleSmbFromCommand(ICommandContext context)
    {
        var player = context.Sender;
        if (player?.IsValid != true)
        {
            context.Reply("[SMB] This command can only be used by an in-game player.");
            return;
        }

        if (smbChatToggleAtMs.TryGetValue(player.Slot, out var lastChatToggleAt) &&
            Environment.TickCount64 - lastChatToggleAt < 750)
        {
            return;
        }

        ToggleSmb(player, context.Reply, "command");
    }

    private void ToggleSmb(
        IPlayer player,
        Action<string> reply,
        string source)
    {
        if (smbSessions.ContainsKey(player.Slot))
        {
            CloseSmb(player.Slot, notify: false, reason: $"toggle:{source}");
            reply("[SMB] Closed.");
            return;
        }

        if (!smbAssets.IsReady)
        {
            reply(
                "[SMB] The game core is ready, but the local asset pack is not installed. " +
                "Run smb_core_test now; add the supplied atlas later. " +
                $"Manifest: {smbAssets.ReadinessReason}");
            return;
        }
        if (!player.IsAlive || player.PlayerPawn?.IsValid != true)
        {
            reply("[SMB] You must be alive to open the game.");
            return;
        }
        if (!TryGetViewPose(player, out var eye, out var viewAngles))
        {
            reply("[SMB] Could not read the player view pose.");
            return;
        }

        CloseSession(player.Slot, notify: false, reason: "open-smb");
        CloseBoxSoundMenu(player.Slot, notify: false, reason: "open-smb");
        CloseBlackjack(player.Slot, notify: false, reason: "open-smb");
        CloseSmb(player.Slot, notify: false, reason: "replace");

        var session = new SmbSession(
            player.Slot,
            new SmbGame(smbCampaign),
            viewAngles,
            eye)
        {
            LastSimulationAtMs = Environment.TickCount64
        };

        try
        {
            session.Background = session.Track(
                Core.EntitySystem.GetRefEHandle(SpawnSmbParticle(
                    player.Slot,
                    smbAssets.Resources.Background,
                    eye,
                    particle => ApplySmbBackgroundState(
                        particle,
                        session.Game.LevelTheme))));

            CreateSmbTileParticles(
                session,
                smbAssets.ResolveTileSet(session.Game.LevelId));

            // Actor roots are created lazily by SyncSmbRenderState.  Most
            // scenes use only one to four groups; pre-spawning all twelve
            // keeps 48 child particle collections alive for no benefit.
            session.Hud = session.Track(
                Core.EntitySystem.GetRefEHandle(SpawnSmbParticle(
                    player.Slot,
                    smbAssets.Resources.Hud,
                    eye,
                    particle => ApplySmbHudState(
                        particle,
                        session.Game))));
            session.WorldHud = session.Track(
                Core.EntitySystem.GetRefEHandle(SpawnSmbParticle(
                    player.Slot,
                    smbAssets.Resources.WorldHud,
                    eye,
                    particle => ApplySmbWorldHudState(
                        particle,
                        session.Game.LevelId))));
            session.Settlement = session.Track(
                Core.EntitySystem.GetRefEHandle(SpawnSmbParticle(
                    player.Slot,
                    smbAssets.Resources.Settlement,
                    eye,
                    particle => ApplySmbSettlementState(
                        particle,
                        session.Game))));

            smbSessions[player.Slot] = session;
            FreezePlayerForSmb(player, session);
            SyncSmbRenderState(session, force: true);
            ApplySmbTransmit(session);
            PlayMenuSound(player, OpenSound);
            SyncSmbMusic(player, session, force: true);
            reply(
                "[SMB] Opened. A/D move, S enter pipe, W/Space jump, Shift run, " +
                "E fire, Tab pause, R restart, F close.");

            Logger.LogInformation(
                "SMB_OPEN slot={Slot} source={Source} level={Level} particles={ParticleCount}.",
                player.Slot,
                source,
                session.Game.LevelId,
                session.Particles.Count);
        }
        catch (Exception ex)
        {
            Logger.LogError(ex, "Failed to open SMB for slot {Slot}.", player.Slot);
            session.Closing = true;
            RemoveSmbParticles(session, "open-error");
            reply(
                "[SMB] Failed to create the particle scene. " +
                "Verify the generated asset pack and compiled VPCF resources.");
        }
    }

    private CParticleSystem SpawnSmbParticle(
        int playerSlot,
        string effectName,
        Vector position,
        Action<CParticleSystem> configure)
    {
        CParticleSystem? particle = null;
        try
        {
            using var kv = new CEntityKeyValues();
            kv.SetString("effect_name", effectName);
            kv.SetBool("start_active", false);
            kv.SetInt32("flag_as_weather", 0);
            kv.SetVector("origin", position);

            particle = Core.EntitySystem.CreateEntityByDesignerName<CParticleSystem>(
                "info_particle_system")
                ?? throw new InvalidOperationException(
                    "CreateEntityByDesignerName(info_particle_system) returned null.");
            particle.DispatchSpawn(kv);
            particle.NoSave = true;
            particle.NoFreeze = true;
            particle.NoRamp = true;
            particle.Active = false;
            particle.NoSaveUpdated();
            particle.NoFreezeUpdated();
            particle.NoRampUpdated();
            particle.ActiveUpdated();

            foreach (var player in Core.PlayerManager.GetAllPlayers())
            {
                if (player?.IsValid == true)
                    particle.SetTransmitState(player.Slot == playerSlot, player.Slot);
            }

            configure(particle);
            StartParticleSystem(particle);
            return particle;
        }
        catch
        {
            BeginParticleRemoval(
                particle,
                "smb-particle-open-error",
                requireKillControlPoint: false);
            throw;
        }
    }

    private void CreateSmbTileParticles(
        SmbSession session,
        string tileSet)
    {
        // Tile roots are also lazy. Entirely transparent row groups are common
        // in the sky and should not create nine child collections apiece.
        session.ActiveTileSet = tileSet;
    }

    private CParticleSystem? EnsureSmbTileGroup(
        SmbSession session,
        string tileSet,
        int row,
        int group,
        IReadOnlyList<int> sequences,
        float cameraSubTileOffset)
    {
        var existing = session.TileGroups[row, group]?.Particle;
        if (existing?.IsValidEntity == true)
            return existing;

        var rowIndex = row;
        var groupIndex = group;
        var reference = session.Track(
            Core.EntitySystem.GetRefEHandle(SpawnSmbParticle(
                session.Slot,
                smbAssets.FormatTileGroupResource(tileSet, row, group),
                session.AnchorPosition,
                particle => ApplySmbTileGroupState(
                    particle,
                    rowIndex,
                    groupIndex,
                    sequences,
                    cameraSubTileOffset,
                    assignControlPoints: true))));
        session.TileGroups[row, group] = reference;
        return reference.Particle;
    }

    private CParticleSystem? EnsureSmbActorGroup(
        SmbSession session,
        int group)
    {
        var existing = session.ActorGroups[group]?.Particle;
        if (existing?.IsValidEntity == true)
            return existing;

        var groupIndex = group;
        var reference = session.Track(
            Core.EntitySystem.GetRefEHandle(SpawnSmbParticle(
                session.Slot,
                smbAssets.FormatActorGroupResource(group),
                session.AnchorPosition,
                particle => ApplySmbActorGroupState(
                    particle,
                    groupIndex,
                    [],
                    assignControlPoints: true))));
        session.ActorGroups[group] = reference;
        return reference.Particle;
    }

    private void ReplaceSmbTileParticles(
        SmbSession session,
        string tileSet)
    {
        if (string.Equals(
                session.ActiveTileSet,
                tileSet,
                StringComparison.OrdinalIgnoreCase))
        {
            return;
        }

        for (var row = SmbFirstParticleTileRow;
            row < SmbTileRows;
            row++)
        {
            for (var group = 0; group < SmbTileGroupsPerRow; group++)
            {
                var reference = session.TileGroups[row, group];
                session.TileGroups[row, group] = null;
                if (reference is null)
                    continue;
                session.Particles.Remove(reference);
                BeginParticleRemoval(
                    reference.Particle,
                    $"smb-tile-set:{session.ActiveTileSet}:{tileSet}",
                    requireKillControlPoint: false);
            }
            Array.Fill(session.SentTileRows[row], int.MinValue);
        }
        session.SentCameraTile = int.MinValue;
        session.SentCameraSubTileOffset = float.NaN;
        CreateSmbTileParticles(session, tileSet);
        ApplySmbTransmit(session);
    }

    private void ApplySmbBackgroundState(
        CParticleSystem? particle,
        SmbLevelTheme theme)
    {
        if (particle?.IsValidEntity != true)
            return;
        particle.ServerControlPointAssignments[0] = 1;
        particle.ServerControlPoints[0] = new Vector(
            smbAssets.ResolveBackgroundSequence(theme),
            0f,
            0f);
        particle.ServerControlPointAssignmentsUpdated();
        particle.ServerControlPointsUpdated();
    }

    private static void ApplySmbTileGroupState(
        CParticleSystem? particle,
        int row,
        int tileGroup,
        IReadOnlyList<int> sequences,
        float cameraSubTileOffset,
        bool assignControlPoints = false)
    {
        if (particle?.IsValidEntity != true)
            return;

        var firstColumn = tileGroup * SmbTilesPerGroup;
        for (var sequenceGroup = 0; sequenceGroup < 3; sequenceGroup++)
        {
            var source = firstColumn + sequenceGroup * 3;
            if (assignControlPoints)
            {
                particle.ServerControlPointAssignments[sequenceGroup] =
                    (byte)(sequenceGroup + 1);
            }
            particle.ServerControlPoints[sequenceGroup] = new Vector(
                GetSmbSequence(sequences, source),
                GetSmbSequence(sequences, source + 1),
                GetSmbSequence(sequences, source + 2));
        }
        if (assignControlPoints)
            particle.ServerControlPointAssignments[3] = 33;
        particle.ServerControlPoints[3] =
            new Vector(-cameraSubTileOffset, row, 0f);
        if (assignControlPoints)
            particle.ServerControlPointAssignmentsUpdated();
        particle.ServerControlPointsUpdated();
    }

    private static void ApplySmbActorGroupState(
        CParticleSystem? particle,
        int actorGroup,
        IReadOnlyList<SmbActorFrame> actors,
        bool assignControlPoints = false)
    {
        if (particle?.IsValidEntity != true)
            return;

        for (var localIndex = 0; localIndex < SmbActorsPerGroup; localIndex++)
        {
            var actorIndex = actorGroup * SmbActorsPerGroup + localIndex;
            var frame = actorIndex < actors.Count
                ? actors[actorIndex]
                : SmbActorFrame.Hidden;
            if (assignControlPoints)
            {
                particle.ServerControlPointAssignments[localIndex] =
                    (byte)(localIndex + 1);
            }
            particle.ServerControlPoints[localIndex] = new Vector(
                frame.X,
                frame.Y,
                frame.Sequence);
        }
        if (assignControlPoints)
            particle.ServerControlPointAssignmentsUpdated();
        particle.ServerControlPointsUpdated();
    }

    private static void ApplySmbHudState(
        CParticleSystem? particle,
        SmbGame game)
    {
        if (particle?.IsValidEntity != true)
            return;

        var score = Math.Clamp(game.Score, 0, 999999);
        var coins = Math.Clamp(game.Coins, 0, 99);
        var time = Math.Clamp(game.TimeSeconds, 0, 999);
        var digits = new[]
        {
            score / 100000,
            score / 10000 % 10,
            score / 1000 % 10,
            score / 100 % 10,
            score / 10 % 10,
            score % 10,
            coins / 10,
            coins % 10,
            time / 100,
            time / 10 % 10,
            time % 10
        };
        for (var controlIndex = 0; controlIndex < 4; controlIndex++)
        {
            var digitIndex = controlIndex * 3;
            particle.ServerControlPointAssignments[controlIndex] =
                (byte)(controlIndex + 1);
            particle.ServerControlPoints[controlIndex] = new Vector(
                GetSmbSequence(digits, digitIndex),
                GetSmbSequence(digits, digitIndex + 1),
                GetSmbSequence(digits, digitIndex + 2));
        }
        particle.ServerControlPointAssignmentsUpdated();
        particle.ServerControlPointsUpdated();
    }

    private static void ApplySmbSettlementState(
        CParticleSystem? particle,
        SmbGame game)
    {
        if (particle?.IsValidEntity != true)
            return;

        var visible = game.CourseClearSummaryVisible;
        var settlementFrame = game.IsFinalLevel
            ? 3
            : game.GoalKind == SmbGoalKind.CastleAxe
                ? 2
                : 1;
        var timeBonus = Math.Clamp(
            game.CourseClearTimeBonusScore,
            0,
            99999);
        var score = Math.Clamp(game.Score, 0, 999999);
        var sequences = new[]
        {
            timeBonus / 10000,
            timeBonus / 1000 % 10,
            timeBonus / 100 % 10,
            timeBonus / 10 % 10,
            timeBonus % 10,
            score / 100000,
            score / 10000 % 10,
            score / 1000 % 10,
            score / 100 % 10,
            score / 10 % 10,
            score % 10,
            0
        };
        for (var controlIndex = 0; controlIndex < 4; controlIndex++)
        {
            var sequenceIndex = controlIndex * 3;
            particle.ServerControlPointAssignments[controlIndex] =
                (byte)(controlIndex + 1);
            particle.ServerControlPoints[controlIndex] = new Vector(
                visible
                    ? GetSmbSequence(sequences, sequenceIndex) + 1
                    : 0,
                visible
                    ? GetSmbSequence(sequences, sequenceIndex + 1) + 1
                    : 0,
                sequenceIndex + 2 == 11
                    ? visible ? settlementFrame : 0f
                    : visible
                        ? GetSmbSequence(sequences, sequenceIndex + 2) + 1
                        : 0);
        }
        particle.ServerControlPointAssignmentsUpdated();
        particle.ServerControlPointsUpdated();
    }

    private static void ApplySmbWorldHudState(
        CParticleSystem? particle,
        string levelId)
    {
        if (particle?.IsValidEntity != true)
            return;

        var parts = levelId.Split('-', 2);
        var world = parts.Length > 0 &&
                    int.TryParse(parts[0], out var parsedWorld)
            ? Math.Clamp(parsedWorld, 0, 9)
            : 0;
        var stage = parts.Length > 1 &&
                    int.TryParse(parts[1], out var parsedStage)
            ? Math.Clamp(parsedStage, 0, 9)
            : 0;
        particle.ServerControlPointAssignments[0] = 1;
        particle.ServerControlPoints[0] =
            new Vector(world, stage, 0);
        particle.ServerControlPointAssignmentsUpdated();
        particle.ServerControlPointsUpdated();
    }

    private bool TryHandleSmbKeyEvent(IOnClientKeyStateChangedEvent @event)
    {
        if (!smbSessions.TryGetValue(@event.PlayerId, out var session) ||
            session.Closing)
        {
            return false;
        }

        switch (@event.Key)
        {
            case KeyKind.A:
                session.Left = @event.Pressed;
                break;
            case KeyKind.D:
                session.Right = @event.Pressed;
                break;
            case KeyKind.S:
                session.Down = @event.Pressed;
                break;
            case KeyKind.W:
            case KeyKind.Space:
                session.Jump = @event.Pressed;
                break;
            case KeyKind.Shift:
                session.Run = @event.Pressed;
                break;
            case KeyKind.E:
                session.Fire = @event.Pressed;
                break;
            case KeyKind.Tab when @event.Pressed:
                session.PauseQueued = true;
                break;
            case KeyKind.R when @event.Pressed:
                session.RestartQueued = true;
                break;
            case KeyKind.F when @event.Pressed:
                CloseSmb(
                    @event.PlayerId,
                    notify: true,
                    reason: "key:F");
                break;
            default:
                return false;
        }

        Logger.LogDebug(
            "SMB_INPUT slot={Slot} key={Key} pressed={Pressed} frame={Frame}.",
            @event.PlayerId,
            @event.Key,
            @event.Pressed,
            session.Game.Frame);
        return true;
    }

    private void TickSmbDemos()
    {
        if (smbSessions.Count == 0)
            return;

        smbTickSnapshot.Clear();
        foreach (var entry in smbSessions)
            smbTickSnapshot.Add(entry);

        foreach (var (slot, session) in smbTickSnapshot)
        {
            if (!smbSessions.TryGetValue(slot, out var currentSession) ||
                !ReferenceEquals(currentSession, session))
            {
                continue;
            }

            try
            {
                TickSmb(slot, session);
            }
            catch (Exception ex)
            {
                Logger.LogWarning(
                    ex,
                    "SMB tick failed for slot {Slot}; closing session.",
                    slot);
                CloseSmb(slot, notify: false, reason: "tick-error");
            }
        }
    }

    private void TickSmb(int slot, SmbSession session)
    {
        var player = Core.PlayerManager.GetPlayer(slot);
        if (player?.IsValid != true ||
            !player.IsAlive ||
            player.PlayerPawn?.IsValid != true)
        {
            CloseSmb(slot, notify: false, reason: "invalid-player");
            return;
        }
        if (session.Particles.Any(reference => reference.Particle?.IsValidEntity != true))
        {
            CloseSmb(slot, notify: false, reason: "invalid-particle");
            return;
        }

        var now = Environment.TickCount64;
        var elapsed = Math.Clamp(now - session.LastSimulationAtMs, 0, 100);
        session.LastSimulationAtMs = now;
        session.SimulationAccumulatorMs += elapsed;

        var simulatedFrames = 0;
        while (session.SimulationAccumulatorMs >= SmbFixedFrameMilliseconds &&
            simulatedFrames < SmbMaximumCatchUpFrames)
        {
            var input = new SmbInput(
                Left: session.Left,
                Right: session.Right,
                Down: session.Down,
                Jump: session.Jump,
                Run: session.Run,
                Fire: session.Fire,
                Pause: session.PauseQueued,
                Restart: session.RestartQueued);
            session.Game.Step(input);
            session.PauseQueued = false;
            session.RestartQueued = false;
            session.SimulationAccumulatorMs -= SmbFixedFrameMilliseconds;
            simulatedFrames++;
            DispatchSmbEvents(player, session, session.Game.Events);
        }

        if (simulatedFrames == SmbMaximumCatchUpFrames &&
            session.SimulationAccumulatorMs >= SmbFixedFrameMilliseconds)
        {
            session.SimulationAccumulatorMs = 0;
            Logger.LogDebug(
                "SMB catch-up budget exhausted for slot {Slot}; dropped accumulated time.",
                slot);
        }

        SyncSmbMusic(player, session, force: false);

        if (now - session.LastRenderSyncAtMs >= SmbRenderSyncIntervalMs)
            SyncSmbRenderState(session, force: false);

        if (now - session.LastTransmitRefreshAtMs >=
            RuntimeConfig.Network.TransmitRefreshIntervalMs)
        {
            ApplySmbTransmit(session);
        }
    }

    private void SyncSmbRenderState(
        SmbSession session,
        bool force)
    {
        var snapshot = session.Game.BuildRenderSnapshot(
            SmbTileColumns,
            SmbTileRows);
        var cameraTile = (int)MathF.Floor(
            snapshot.CameraX / SmbGame.TilePixels);
        // NES rendering is pixel-stepped. Quantizing only to one source pixel
        // keeps the image crisp while avoiding the former 16-pixel camera jumps.
        var rendererSubTileOffset = MathF.Floor(
            snapshot.CameraSubTileOffset);
        var tileSet = smbAssets.ResolveTileSet(snapshot.AreaId);
        if (!string.Equals(
                session.ActiveTileSet,
                tileSet,
                StringComparison.OrdinalIgnoreCase))
        {
            ReplaceSmbTileParticles(session, tileSet);
            force = true;
        }
        if (force || session.SentTheme != session.Game.LevelTheme)
        {
            ApplySmbBackgroundState(
                session.Background?.Particle,
                session.Game.LevelTheme);
            session.SentTheme = session.Game.LevelTheme;
        }

        var transparentTileSequence =
            smbAssets.ResolveTransparentTileSequence(tileSet);

        for (var row = SmbFirstParticleTileRow;
            row < SmbTileRows;
            row++)
        {
            var sequences = new int[SmbTileColumns];
            for (var column = 0; column < SmbTileColumns; column++)
            {
                sequences[column] =
                    smbAssets.ResolveTileSequence(
                        snapshot.Tiles[column, row],
                        tileSet,
                        column,
                        (int)rendererSubTileOffset);
            }

            if (!force &&
                session.SentCameraTile == cameraTile &&
                MathF.Abs(
                    session.SentCameraSubTileOffset -
                    rendererSubTileOffset) < 0.5f &&
                session.SentTileRows[row].AsSpan().SequenceEqual(sequences))
            {
                continue;
            }

            for (var group = 0; group < SmbTileGroupsPerRow; group++)
            {
                var firstColumn = group * SmbTilesPerGroup;
                var lastColumn = Math.Min(
                    firstColumn + SmbTilesPerGroup,
                    SmbTileColumns);
                var hasVisibleTile = false;
                for (var column = firstColumn;
                    column < lastColumn;
                    column++)
                {
                    if (sequences[column] == transparentTileSequence)
                        continue;
                    hasVisibleTile = true;
                    break;
                }

                var particle = session.TileGroups[row, group]?.Particle;
                if (particle?.IsValidEntity != true)
                {
                    if (!hasVisibleTile)
                        continue;
                    particle = EnsureSmbTileGroup(
                        session,
                        tileSet,
                        row,
                        group,
                        sequences,
                        rendererSubTileOffset);
                    continue;
                }
                ApplySmbTileGroupState(
                    particle,
                    row,
                    group,
                    sequences,
                    rendererSubTileOffset);
            }
            session.SentTileRows[row] = sequences;
        }

        var actors = snapshot.Actors
            .Select(actor =>
            {
                var visibleBounds =
                    smbAssets.ResolveSpriteVisibleBounds(actor.Sprite);
                var viewportActor =
                    actor.ClampVisiblePixelsHorizontally(
                        SmbGame.ViewportWidthPixels,
                        SmbGame.ActorCarrierPixels,
                        visibleBounds);
                return (
                    Actor: viewportActor,
                    VisibleBounds: visibleBounds);
            })
            .Where(candidate =>
                candidate.Actor.HasVisiblePixelsInsideViewport(
                    SmbGame.ViewportWidthPixels,
                    SmbGame.ViewportHeightPixels,
                    SmbGame.ActorCarrierPixels,
                    candidate.VisibleBounds))
            .Take(SmbActorSlots)
            .Select(candidate => new SmbActorFrame(
                MathF.Floor(candidate.Actor.X),
                MathF.Floor(candidate.Actor.Y),
                smbAssets.ResolveSpriteSequence(
                    candidate.Actor.Sprite)))
            .ToArray();
        var requiredActorGroups = Math.Min(
            SmbActorGroups,
            (actors.Length + SmbActorsPerGroup - 1) /
            SmbActorsPerGroup);
        for (var group = 0; group < SmbActorGroups; group++)
        {
            var particle = session.ActorGroups[group]?.Particle;
            if (group < requiredActorGroups &&
                particle?.IsValidEntity != true)
            {
                particle = EnsureSmbActorGroup(session, group);
            }

            var sentFrames = session.SentActorGroups[group];
            var changed = force;
            for (var localIndex = 0;
                localIndex < SmbActorsPerGroup;
                localIndex++)
            {
                var actorIndex = group * SmbActorsPerGroup + localIndex;
                var frame = actorIndex < actors.Length
                    ? actors[actorIndex]
                    : SmbActorFrame.Hidden;
                if (sentFrames[localIndex] == frame)
                    continue;
                sentFrames[localIndex] = frame;
                changed = true;
            }

            if (!changed || particle?.IsValidEntity != true)
                continue;
            ApplySmbActorGroupState(
                particle,
                group,
                actors);
        }

        var hudKey = new SmbHudKey(
            snapshot.Score,
            snapshot.Coins,
            snapshot.Lives,
            snapshot.TimeSeconds,
            snapshot.State,
            snapshot.Power);
        if (force || session.SentHud != hudKey)
        {
            ApplySmbHudState(
                session.Hud?.Particle,
                session.Game);
            session.SentHud = hudKey;
        }

        if (force ||
            !string.Equals(
                session.SentLevelId,
                snapshot.LevelId,
                StringComparison.Ordinal))
        {
            ApplySmbWorldHudState(
                session.WorldHud?.Particle,
                snapshot.LevelId);
            session.SentLevelId = snapshot.LevelId;
        }

        var settlementKey = new SmbSettlementKey(
            snapshot.CourseClear.SummaryVisible,
            snapshot.CourseClear.TimeBonusScore,
            snapshot.Score);
        if (force || session.SentSettlement != settlementKey)
        {
            ApplySmbSettlementState(
                session.Settlement?.Particle,
                session.Game);
            session.SentSettlement = settlementKey;
        }

        session.SentCameraTile = cameraTile;
        session.SentCameraSubTileOffset = rendererSubTileOffset;
        session.LastRenderSyncAtMs = Environment.TickCount64;
    }

    private void DispatchSmbEvents(
        IPlayer player,
        SmbSession session,
        IReadOnlyList<SmbEvent> events)
    {
        if (events.Any(gameEvent =>
                gameEvent.Kind == SmbEventKind.LevelCompleted))
        {
            StopSmbMusic(player, session);
            session.MusicHoldUntilMs =
                Environment.TickCount64 + 1_100;
        }
        foreach (var gameEvent in events)
        {
            if (gameEvent.Kind == SmbEventKind.TimeWarning)
            {
                StopSmbMusic(player, session);
                session.MusicHoldUntilMs =
                    Environment.TickCount64 + 2_900;
            }
            if (gameEvent.Kind != SmbEventKind.LevelCompleted ||
                session.Game.GoalKind == SmbGoalKind.Flagpole)
            {
                PlaySmbSound(player, gameEvent);
            }
            if (gameEvent.Kind is
                SmbEventKind.PlayerDied or
                SmbEventKind.GameOver or
                SmbEventKind.LevelCompleted)
            {
                Logger.LogInformation(
                    "SMB_EVENT slot={Slot} kind={Kind} frame={Frame} x={X} y={Y}.",
                    player.Slot,
                    gameEvent.Kind,
                    smbSessions.TryGetValue(player.Slot, out var activeSession)
                        ? activeSession.Game.Frame
                        : -1,
                    gameEvent.X,
                    gameEvent.Y);
            }
            if (gameEvent.Kind == SmbEventKind.GameOver)
                player.SendChat("[SMB] GAME OVER — press R to restart.");
            else if (gameEvent.Kind == SmbEventKind.LevelCompleted)
                player.SendChat(
                    session.Game.GoalKind == SmbGoalKind.CastleAxe
                        ? "[SMB] World clear!"
                        : "[SMB] Course clear!");
        }
    }

    private void PlaySmbSound(
        IPlayer player,
        SmbEvent gameEvent,
        string? fallback = null)
    {
        var soundKey =
            gameEvent.Kind == SmbEventKind.Jump &&
            gameEvent.Value == (int)SmbPlayerPower.Small
                ? "JumpSmall"
                : gameEvent.Kind.ToString();
        if (smbAssets.EventSounds.TryGetValue(
                soundKey,
                out var sound) &&
            !string.IsNullOrWhiteSpace(sound))
        {
            PlayMenuSound(player, sound);
            return;
        }
        if (!string.IsNullOrWhiteSpace(fallback))
            PlayMenuSound(player, fallback);
    }

    private void SyncSmbMusic(
        IPlayer player,
        SmbSession session,
        bool force)
    {
        var now = Environment.TickCount64;
        if (now < session.MusicHoldUntilMs)
            return;
        session.MusicHoldUntilMs = 0;

        var desiredKey = ResolveSmbMusicKey(session.Game);
        if (string.IsNullOrWhiteSpace(desiredKey) ||
            !smbAssets.MusicTracks.TryGetValue(
                desiredKey,
                out var desiredTrack))
        {
            if (force || session.CurrentMusicKey is not null)
                StopSmbMusic(player, session);
            return;
        }

        if (!force &&
            string.Equals(
                session.CurrentMusicKey,
                desiredKey,
                StringComparison.OrdinalIgnoreCase))
        {
            if (desiredTrack.Loop &&
                now - session.MusicStartedAtMs >=
                Math.Max(
                    250,
                    (long)(desiredTrack.DurationSeconds * 1000) - 25))
            {
                StopSmbMusic(player, session);
                if (!StartSmbMusic(
                        player,
                        session,
                        desiredKey,
                        desiredTrack,
                        now))
                {
                    session.MusicHoldUntilMs = now + 1000;
                }
            }
            return;
        }

        StopSmbMusic(player, session);
        if (!StartSmbMusic(
                player,
                session,
                desiredKey,
                desiredTrack,
                now))
        {
            session.MusicHoldUntilMs = now + 1000;
        }
    }

    private static string? ResolveSmbMusicKey(SmbGame game)
    {
        if (game.State == SmbGameState.Paused)
            return null;
        if (game.State == SmbGameState.PlayerDying)
            return "PlayerDown";
        if (game.State == SmbGameState.GameOver)
            return "GameOver";
        if (game.State == SmbGameState.GameComplete)
            return "Ending";
        if (game.State == SmbGameState.LevelComplete)
        {
            return game.GoalKind == SmbGoalKind.CastleAxe
                ? "WorldClear"
                : "CourseClear";
        }
        if (game.StarActive)
            return game.HurryActive ? "InvincibleHurry" : "Invincible";

        var key = game.LevelTheme switch
        {
            SmbLevelTheme.Underground => "Underground",
            SmbLevelTheme.Water => "Underwater",
            SmbLevelTheme.Castle => "Castle",
            _ => "Overworld"
        };
        return game.HurryActive ? key + "Hurry" : key;
    }

    private void StopSmbMusic(IPlayer player, SmbSession session)
    {
        var stoppedGuid = session.CurrentMusicGuid;
        var stoppedKey = session.CurrentMusicKey;
        try
        {
            if (stoppedGuid != 0)
            {
                Core.NetMessage.Send<CMsgSosStopSoundEvent>(message =>
                {
                    message.SoundeventGuid =
                        unchecked((int)stoppedGuid);
                    message.Recipients.AddRecipient(player.Slot);
                });
                Logger.LogInformation(
                    "SMB_MUSIC_STOP slot={Slot} key={Key} guid={Guid}.",
                    player.Slot,
                    stoppedKey,
                    stoppedGuid);
            }
        }
        catch (Exception ex)
        {
            Logger.LogDebug(
                ex,
                "Failed to stop SMB music for slot {Slot}.",
                player.Slot);
        }
        finally
        {
            session.CurrentMusicGuid = 0;
            session.CurrentMusicKey = null;
            session.MusicStartedAtMs = 0;
        }
    }

    private bool StartSmbMusic(
        IPlayer player,
        SmbSession session,
        string key,
        SmbMusicTrackManifest track,
        long now)
    {
        try
        {
            using var soundEvent = new SoundEvent(
                track.Event,
                volume: 1.0f,
                pitch: 1.0f)
            {
                SourceEntityIndex = -1
            };
            soundEvent.Recipients.AddRecipient(player.Slot);
            var guid = soundEvent.Emit();
            if (guid == 0)
            {
                Logger.LogWarning(
                    "SMB music event returned no GUID; slot={Slot} event={Event}.",
                    player.Slot,
                    track.Event);
                return false;
            }

            session.CurrentMusicGuid = guid;
            session.CurrentMusicKey = key;
            session.MusicStartedAtMs = now;
            Logger.LogInformation(
                "SMB_MUSIC_START slot={Slot} key={Key} event={Event} guid={Guid}.",
                player.Slot,
                key,
                track.Event,
                guid);
            return true;
        }
        catch (Exception ex)
        {
            Logger.LogWarning(
                ex,
                "Failed to emit SMB music event; slot={Slot} event={Event}.",
                player.Slot,
                track.Event);
            return false;
        }
    }

    private void ApplySmbTransmit(SmbSession session)
    {
        foreach (var player in Core.PlayerManager.GetAllPlayers())
        {
            if (player?.IsValid != true)
                continue;
            var visible = player.Slot == session.Slot;
            foreach (var reference in session.Particles)
            {
                var particle = reference.Particle;
                if (particle?.IsValidEntity == true)
                    particle.SetTransmitState(visible, player.Slot);
            }
        }
        session.LastTransmitRefreshAtMs = Environment.TickCount64;
    }

    private void OnSmbClientConnected(IOnClientConnectedEvent @event)
    {
        foreach (var session in smbSessions.Values)
        {
            var visible = @event.PlayerId == session.Slot;
            foreach (var reference in session.Particles)
            {
                var particle = reference.Particle;
                if (particle?.IsValidEntity == true)
                    particle.SetTransmitState(visible, @event.PlayerId);
            }
        }
    }

    private void OnSmbClientDisconnected(IOnClientDisconnectedEvent @event)
    {
        CloseSmb(@event.PlayerId, notify: false, reason: "disconnect");
        smbChatToggleAtMs.Remove(@event.PlayerId);
    }

    private void FreezePlayerForSmb(
        IPlayer player,
        SmbSession session)
    {
        if (session.MoveFrozen || player.PlayerPawn?.IsValid != true)
            return;

        try
        {
            session.OriginalMoveType = player.PlayerPawn.MoveType;
            session.OriginalActualMoveType = player.PlayerPawn.ActualMoveType;
            session.MoveFrozen = true;
            Core.Scheduler.NextTick(() =>
            {
                if (!smbSessions.TryGetValue(session.Slot, out var activeSession) ||
                    !ReferenceEquals(activeSession, session) ||
                    !session.MoveFrozen ||
                    player.PlayerPawn?.IsValid != true)
                {
                    return;
                }

                player.PlayerPawn.MoveType = MoveType_t.MOVETYPE_NONE;
                player.PlayerPawn.ActualMoveType = MoveType_t.MOVETYPE_NONE;
                player.PlayerPawn.MoveTypeUpdated();
            });
        }
        catch (Exception ex)
        {
            session.MoveFrozen = false;
            Logger.LogWarning(
                ex,
                "Failed to freeze the CS2 pawn for smb; slot={Slot}.",
                session.Slot);
        }
    }

    private void RestorePlayerAfterSmb(
        IPlayer player,
        SmbSession session)
    {
        if (!session.MoveFrozen || player.PlayerPawn?.IsValid != true)
            return;

        try
        {
            var moveType = session.OriginalMoveType ?? MoveType_t.MOVETYPE_WALK;
            var actualMoveType = session.OriginalActualMoveType ?? moveType;
            player.PlayerPawn.MoveType = moveType;
            player.PlayerPawn.ActualMoveType = actualMoveType;
            player.PlayerPawn.MoveTypeUpdated();
        }
        catch (Exception ex)
        {
            Logger.LogWarning(
                ex,
                "Failed to restore the CS2 pawn after smb; slot={Slot}.",
                session.Slot);
        }
        finally
        {
            session.MoveFrozen = false;
        }
    }

    private void CloseSmb(int slot, bool notify, string reason)
    {
        if (!smbSessions.Remove(slot, out var session))
            return;

        session.Closing = true;
        var player = Core.PlayerManager.GetPlayer(slot);
        if (player?.IsValid == true)
        {
            RestorePlayerAfterSmb(player, session);
            StopSmbMusic(player, session);
            PlayMenuSound(player, CloseSound);
            if (notify)
                player.SendChat("[SMB] Closed.");
        }
        RemoveSmbParticles(session, reason);
        Logger.LogInformation(
            "SMB_CLOSE slot={Slot} reason={Reason} level={Level} frame={Frame}.",
            slot,
            reason,
            session.Game.LevelId,
            session.Game.Frame);
    }

    private void CloseAllSmbDemos(string reason)
    {
        foreach (var slot in smbSessions.Keys.ToArray())
            CloseSmb(slot, notify: false, reason: reason);
    }

    private void RemoveSmbParticles(
        SmbSession session,
        string reason)
    {
        foreach (var reference in session.Particles)
        {
            BeginParticleRemoval(
                reference.Particle,
                $"smb-close:{reason}",
                requireKillControlPoint: false);
        }
    }

    private static int GetSmbSequence(
        IReadOnlyList<int> sequences,
        int index)
    {
        return index >= 0 && index < sequences.Count
            ? sequences[index]
            : 0;
    }

    private sealed class SmbSession(
        int slot,
        SmbGame game,
        QAngle viewAngles,
        Vector anchorPosition)
    {
        public int Slot { get; } = slot;
        public SmbGame Game { get; } = game;
        public QAngle LastViewAngles { get; set; } = viewAngles;
        public Vector AnchorPosition { get; } = anchorPosition;
        public List<SmbParticleRef> Particles { get; } = [];
        public SmbParticleRef? Background { get; set; }
        public SmbParticleRef?[,] TileGroups { get; } =
            new SmbParticleRef?[SmbTileRows, SmbTileGroupsPerRow];
        public SmbParticleRef?[] ActorGroups { get; } =
            new SmbParticleRef?[SmbActorGroups];
        public SmbActorFrame[][] SentActorGroups { get; } =
            Enumerable.Range(0, SmbActorGroups)
                .Select(_ => Enumerable.Repeat(
                    SmbActorFrame.Hidden,
                    SmbActorsPerGroup).ToArray())
                .ToArray();
        public SmbParticleRef? Hud { get; set; }
        public SmbParticleRef? WorldHud { get; set; }
        public SmbParticleRef? Settlement { get; set; }
        public int[][] SentTileRows { get; } =
            Enumerable.Range(0, SmbTileRows)
                .Select(_ => new int[SmbTileColumns])
                .ToArray();
        public SmbHudKey? SentHud { get; set; }
        public string? SentLevelId { get; set; }
        public SmbSettlementKey? SentSettlement { get; set; }
        public SmbLevelTheme? SentTheme { get; set; }
        public string ActiveTileSet { get; set; } = string.Empty;
        public int SentCameraTile { get; set; } = int.MinValue;
        public float SentCameraSubTileOffset { get; set; } = float.NaN;
        public bool Left { get; set; }
        public bool Right { get; set; }
        public bool Down { get; set; }
        public bool Jump { get; set; }
        public bool Run { get; set; }
        public bool Fire { get; set; }
        public bool PauseQueued { get; set; }
        public bool RestartQueued { get; set; }
        public double SimulationAccumulatorMs { get; set; }
        public long LastSimulationAtMs { get; set; }
        public long LastRenderSyncAtMs { get; set; }
        public long LastTransmitRefreshAtMs { get; set; }
        public string? CurrentMusicKey { get; set; }
        public uint CurrentMusicGuid { get; set; }
        public long MusicStartedAtMs { get; set; }
        public long MusicHoldUntilMs { get; set; }
        public bool MoveFrozen { get; set; }
        public MoveType_t? OriginalMoveType { get; set; }
        public MoveType_t? OriginalActualMoveType { get; set; }
        public bool Closing { get; set; }

        public SmbParticleRef Track(CHandle<CParticleSystem> handle)
        {
            var reference = new SmbParticleRef(handle);
            Particles.Add(reference);
            return reference;
        }
    }

    private sealed class SmbParticleRef(CHandle<CParticleSystem> handle)
    {
        public CParticleSystem? Particle =>
            handle.IsValid ? handle.Value : null;
    }

    private readonly record struct SmbActorFrame(
        float X,
        float Y,
        int Sequence)
    {
        public static readonly SmbActorFrame Hidden =
            new(-1000f, -1000f, 0);
    }

    private readonly record struct SmbHudKey(
        int Score,
        int Coins,
        int Lives,
        int Time,
        SmbGameState State,
        SmbPlayerPower Power);

    private readonly record struct SmbSettlementKey(
        bool Visible,
        int TimeBonus,
        int Score);

    private sealed class SmbAssetManifest
    {
        public int SchemaVersion { get; init; }
        public bool Installed { get; init; }
        public string AssetPackId { get; init; } = string.Empty;
        public SmbResourceManifest Resources { get; init; } = new();
        public Dictionary<string, int> TileSequences { get; set; } =
            new(StringComparer.OrdinalIgnoreCase);
        public Dictionary<string, int> TileFrameSequences { get; set; } =
            new(StringComparer.OrdinalIgnoreCase);
        public Dictionary<string, int> SpriteSequences { get; set; } =
            new(StringComparer.OrdinalIgnoreCase);
        public Dictionary<string, SmbSpriteVisibleBounds> SpriteVisibleBounds
            { get; set; } =
            new(StringComparer.OrdinalIgnoreCase);
        public Dictionary<string, string> EventSounds { get; set; } =
            new(StringComparer.OrdinalIgnoreCase);
        public Dictionary<string, SmbMusicTrackManifest> MusicTracks { get; set; } =
            new(StringComparer.OrdinalIgnoreCase);
        public Dictionary<string, SmbTileEdgeClipManifest> TileEdgeClips { get; set; } =
            new(StringComparer.OrdinalIgnoreCase);
        public Dictionary<string, string> LevelTileSets { get; set; } =
            new(StringComparer.OrdinalIgnoreCase);
        public Dictionary<string, int> BackgroundSequences { get; set; } =
            new(StringComparer.OrdinalIgnoreCase);

        [System.Text.Json.Serialization.JsonIgnore]
        public bool IsReady { get; private set; }

        [System.Text.Json.Serialization.JsonIgnore]
        public string ReadinessReason { get; private set; } = "unknown";

        public static SmbAssetManifest Missing(string reason) =>
            new()
            {
                IsReady = false,
                ReadinessReason = reason
            };

        public static SmbAssetManifest Normalize(
            SmbAssetManifest? source)
        {
            if (source is null)
                return Missing("manifest JSON is empty");
            source.NormalizeDictionaryComparers();
            if (source.SchemaVersion != 1)
                return source.WithReadiness(
                    false,
                    $"unsupported schema {source.SchemaVersion}");
            if (!source.Installed)
                return source.WithReadiness(false, "installed=false");
            if (!source.Resources.IsComplete)
                return source.WithReadiness(false, "particle resource paths are incomplete");
            if (source.TileEdgeClips.Count == 0 ||
                source.TileEdgeClips.Values.Any(clip => !clip.IsComplete))
            {
                return source.WithReadiness(
                    false,
                    "one or more tile edge-clipping atlas contracts are incomplete");
            }
            if (source.LevelTileSets.Count == 0 ||
                source.LevelTileSets.Values.Any(
                    tileSet => !source.TileEdgeClips.ContainsKey(tileSet)))
            {
                return source.WithReadiness(
                    false,
                    "level-to-tile-set mapping is incomplete");
            }

            foreach (var tile in Enum.GetValues<SmbTileKind>())
            {
                if (!source.TileSequences.ContainsKey(tile.ToString()))
                {
                    return source.WithReadiness(
                        false,
                        $"tile sequence missing: {tile}");
                }
            }
            var baseSequenceCounts = source.TileEdgeClips.Values
                .Select(clip => clip.BaseSequenceCount)
                .Distinct()
                .ToArray();
            if (baseSequenceCounts.Length != 1)
            {
                return source.WithReadiness(
                    false,
                    "tile sets disagree on their base sequence count");
            }
            if (source.TileSequences.Values
                    .Concat(source.TileFrameSequences.Values)
                    .Any(sequence =>
                        sequence < 0 ||
                        sequence >= baseSequenceCounts[0]))
            {
                return source.WithReadiness(
                    false,
                    "base tile sequence exceeds the edge-clipping atlas contract");
            }
            foreach (var sprite in Enum.GetValues<SmbSpriteKey>())
            {
                if (sprite == SmbSpriteKey.None)
                    continue;
                if (!source.SpriteSequences.ContainsKey(sprite.ToString()))
                {
                    return source.WithReadiness(
                        false,
                        $"sprite sequence missing: {sprite}");
                }
                if (!source.SpriteVisibleBounds.TryGetValue(
                        sprite.ToString(),
                        out var visibleBounds) ||
                    !visibleBounds.IsValidForCarrier(
                        SmbGame.ActorCarrierPixels))
                {
                    return source.WithReadiness(
                        false,
                        $"sprite visible bounds missing or invalid: {sprite}");
                }
            }
            foreach (var eventSound in source.EventSounds)
            {
                if (!IsSafeSmbSoundPath(eventSound.Value))
                {
                    return source.WithReadiness(
                        false,
                        $"unsafe event sound path: {eventSound.Key}");
                }
            }
            var requiredMusic = new[]
            {
                "Overworld",
                "Underground",
                "Underwater",
                "Castle",
                "Invincible",
                "CourseClear",
                "WorldClear",
                "PlayerDown",
                "GameOver",
                "Ending",
                "OverworldHurry",
                "UndergroundHurry",
                "UnderwaterHurry",
                "CastleHurry",
                "InvincibleHurry",
                "SceneChange"
            };
            foreach (var musicKey in requiredMusic)
            {
                if (!source.MusicTracks.TryGetValue(
                        musicKey,
                        out var track) ||
                    !track.IsComplete)
                {
                    return source.WithReadiness(
                        false,
                        $"music track missing or invalid: {musicKey}");
                }
            }
            foreach (var theme in Enum.GetNames<SmbLevelTheme>())
            {
                if (!source.BackgroundSequences.ContainsKey(theme))
                {
                    return source.WithReadiness(
                        false,
                        $"background sequence missing: {theme}");
                }
            }

            return source.WithReadiness(true, "ready");
        }

        private void NormalizeDictionaryComparers()
        {
            TileSequences = CaseInsensitiveCopy(TileSequences);
            TileFrameSequences = CaseInsensitiveCopy(TileFrameSequences);
            SpriteSequences = CaseInsensitiveCopy(SpriteSequences);
            SpriteVisibleBounds = CaseInsensitiveCopy(SpriteVisibleBounds);
            EventSounds = CaseInsensitiveCopy(EventSounds);
            MusicTracks = CaseInsensitiveCopy(MusicTracks);
            TileEdgeClips = CaseInsensitiveCopy(TileEdgeClips);
            LevelTileSets = CaseInsensitiveCopy(LevelTileSets);
            BackgroundSequences = CaseInsensitiveCopy(BackgroundSequences);
        }

        private static Dictionary<string, TValue> CaseInsensitiveCopy<TValue>(
            Dictionary<string, TValue>? source) =>
            source is null
                ? new(StringComparer.OrdinalIgnoreCase)
                : new(source, StringComparer.OrdinalIgnoreCase);

        public static bool IsSafeSmbSoundPath(string? soundPath)
        {
            if (string.IsNullOrWhiteSpace(soundPath) ||
                !soundPath.StartsWith(
                    "sounds/dagou/smb_private/",
                    StringComparison.OrdinalIgnoreCase) ||
                !soundPath.EndsWith(".vsnd", StringComparison.OrdinalIgnoreCase))
            {
                return false;
            }

            return soundPath.All(character =>
                    char.IsAsciiLetterOrDigit(character) ||
                    character is '/' or '_' or '-' or '.') &&
                !soundPath.Contains("..", StringComparison.Ordinal);
        }

        public IEnumerable<string> EnumerateParticleResources()
        {
            yield return Resources.Background;
            foreach (var tileSet in LevelTileSets.Values.Distinct(
                StringComparer.OrdinalIgnoreCase))
            {
                for (var row = SmbFirstParticleTileRow;
                    row < SmbTileRows;
                    row++)
                {
                    for (var group = 0; group < SmbTileGroupsPerRow; group++)
                    {
                        yield return FormatTileGroupResource(
                            tileSet,
                            row,
                            group);
                    }
                }
            }
            for (var group = 0; group < SmbActorGroups; group++)
                yield return FormatActorGroupResource(group);
            yield return Resources.Hud;
            yield return Resources.WorldHud;
            yield return Resources.Settlement;
        }

        public string FormatTileGroupResource(
            string tileSet,
            int row,
            int group) =>
            string.Format(
                System.Globalization.CultureInfo.InvariantCulture,
                Resources.TileGroups,
                tileSet,
                row,
                group);

        public string FormatActorGroupResource(int group) =>
            string.Format(
                System.Globalization.CultureInfo.InvariantCulture,
                Resources.ActorGroups,
                group);

        public int ResolveTileSequence(
            SmbTileCell tile,
            string tileSet,
            int viewportColumn,
            int cameraSubTileOffset)
        {
            if (!TileEdgeClips.TryGetValue(tileSet, out var tileEdgeClip))
                throw new InvalidOperationException(
                    $"SMB tile set is not installed: {tileSet}");
            var baseSequence =
                tile.FrameKey is not null &&
                TileFrameSequences.TryGetValue(
                    tile.FrameKey,
                    out var frameSequence)
                    ? frameSequence
                    : TileSequences.TryGetValue(
                        tile.Kind.ToString(),
                        out var sequence)
                    ? sequence
                    : TileSequences.TryGetValue(
                        SmbTileKind.Empty.ToString(),
                        out var emptySequence)
                    ? emptySequence
                    : 0;
            return SmbTileEdgeClip.ResolveSequence(
                baseSequence,
                tileEdgeClip.BaseSequenceCount,
                viewportColumn,
                cameraSubTileOffset,
                tileEdgeClip.TransparentSequence,
                tileEdgeClip.BaseSequences,
                tileEdgeClip.LeftSequences,
                tileEdgeClip.RightSequences);
        }

        public int ResolveTransparentTileSequence(string tileSet) =>
            TileEdgeClips.TryGetValue(tileSet, out var tileEdgeClip)
                ? tileEdgeClip.TransparentSequence
                : 0;

        public string ResolveTileSet(string levelId) =>
            LevelTileSets.TryGetValue(levelId, out var tileSet)
                ? tileSet
                : throw new InvalidOperationException(
                    $"SMB level has no tile set: {levelId}");

        public int ResolveBackgroundSequence(SmbLevelTheme theme) =>
            BackgroundSequences.TryGetValue(
                theme.ToString(),
                out var sequence)
                ? sequence
                : 0;

        public int ResolveSpriteSequence(SmbSpriteKey sprite) =>
            SpriteSequences.TryGetValue(sprite.ToString(), out var sequence)
                ? sequence
                : 0;

        public SmbSpriteVisibleBounds ResolveSpriteVisibleBounds(
            SmbSpriteKey sprite) =>
            SpriteVisibleBounds.TryGetValue(
                sprite.ToString(),
                out var visibleBounds)
                ? visibleBounds
                : default;

        private SmbAssetManifest WithReadiness(bool ready, string reason)
        {
            IsReady = ready;
            ReadinessReason = reason;
            return this;
        }
    }

    private sealed class SmbMusicTrackManifest
    {
        public string Path { get; init; } = string.Empty;
        public string Event { get; init; } = string.Empty;
        public double DurationSeconds { get; init; }
        public bool Loop { get; init; }

        [System.Text.Json.Serialization.JsonIgnore]
        public bool IsComplete =>
            DurationSeconds > 0 &&
            SmbAssetManifest.IsSafeSmbSoundPath(Path) &&
            Event.StartsWith(
                "SwiftParticleMenu.SMB.Music.",
                StringComparison.Ordinal) &&
            Event.All(character =>
                char.IsAsciiLetterOrDigit(character) ||
                character == '.');
    }

    private sealed class SmbTileEdgeClipManifest
    {
        public int BaseSequenceCount { get; init; }
        public int[] BaseSequences { get; init; } = [];
        public int MaxSubTileOffset { get; init; }
        public int TransparentSequence { get; init; }
        public int AtlasSequenceCount { get; init; }
        public int[] LeftSequences { get; init; } = [];
        public int[] RightSequences { get; init; } = [];

        [System.Text.Json.Serialization.JsonIgnore]
        public bool IsComplete =>
            BaseSequenceCount > 0 &&
            BaseSequences.Length == BaseSequenceCount &&
            MaxSubTileOffset == SmbGame.TilePixels - 1 &&
            TransparentSequence >= 0 &&
            TransparentSequence < AtlasSequenceCount &&
            AtlasSequenceCount > 0 &&
            AtlasSequenceCount <= 1024 &&
            LeftSequences.Length ==
                BaseSequenceCount * SmbGame.TilePixels &&
            RightSequences.Length ==
                BaseSequenceCount * SmbGame.TilePixels &&
            BaseSequences
                .Concat(LeftSequences)
                .Concat(RightSequences)
                .All(sequence =>
                sequence >= 0 &&
                sequence < AtlasSequenceCount);
    }

    private sealed class SmbResourceManifest
    {
        public string Background { get; init; } = string.Empty;
        public string TileGroups { get; init; } = string.Empty;
        public string ActorGroups { get; init; } = string.Empty;
        public string Hud { get; init; } = string.Empty;
        public string WorldHud { get; init; } = string.Empty;
        public string Settlement { get; init; } = string.Empty;

        [System.Text.Json.Serialization.JsonIgnore]
        public bool IsComplete =>
            !string.IsNullOrWhiteSpace(Background) &&
            !string.IsNullOrWhiteSpace(TileGroups) &&
            TileGroups.Contains("{0", StringComparison.Ordinal) &&
            TileGroups.Contains("{1", StringComparison.Ordinal) &&
            TileGroups.Contains("{2", StringComparison.Ordinal) &&
            !string.IsNullOrWhiteSpace(ActorGroups) &&
            ActorGroups.Contains("{0", StringComparison.Ordinal) &&
            !string.IsNullOrWhiteSpace(Hud) &&
            !string.IsNullOrWhiteSpace(WorldHud) &&
            !string.IsNullOrWhiteSpace(Settlement);
    }
}
