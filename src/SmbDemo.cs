using System.Text.Json;
using Microsoft.Extensions.Logging;
using SwiftlyS2.Shared;
using SwiftlyS2.Shared.Commands;
using SwiftlyS2.Shared.EntitySystem;
using SwiftlyS2.Shared.Events;
using SwiftlyS2.Shared.Misc;
using SwiftlyS2.Shared.Natives;
using SwiftlyS2.Shared.Players;
using SwiftlyS2.Shared.SchemaDefinitions;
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
    // One off-screen buffer column enters from the right during pixel scrolling.
    private const int SmbTileColumns = 17;
    private const int SmbTileRows = 15;
    private const int SmbFirstParticleTileRow = 2;
    private const int SmbTileGroupsPerRow = 2;
    private const int SmbTilesPerGroup =
        (SmbTileColumns + SmbTileGroupsPerRow - 1) /
        SmbTileGroupsPerRow;
    private const int SmbActorSlots = 12;
    private const int SmbActorsPerGroup = 4;
    private const int SmbActorGroups =
        SmbActorSlots / SmbActorsPerGroup;
    private const double SmbFixedFrameMilliseconds =
        1000.0 / SmbGame.FramesPerSecond;
    // A 15 ms threshold updates on every 64-tick CS2 server frame instead of
    // accidentally falling to roughly 21 Hz through integer tick scheduling.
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
            viewAngles)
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
                    static _ => { })));

            for (var row = SmbFirstParticleTileRow;
                row < SmbTileRows;
                row++)
            {
                var rowIndex = row;
                for (var group = 0; group < SmbTileGroupsPerRow; group++)
                {
                    var groupIndex = group;
                    session.TileGroups[row, group] = session.Track(
                        Core.EntitySystem.GetRefEHandle(SpawnSmbParticle(
                            player.Slot,
                            smbAssets.FormatTileGroupResource(row, group),
                            eye,
                            particle => ApplySmbTileGroupState(
                                particle,
                                rowIndex,
                                groupIndex,
                                new int[SmbTileColumns],
                                0f))));
                }
            }

            for (var group = 0; group < SmbActorGroups; group++)
            {
                var groupIndex = group;
                session.ActorGroups[group] = session.Track(
                    Core.EntitySystem.GetRefEHandle(SpawnSmbParticle(
                        player.Slot,
                        smbAssets.FormatActorGroupResource(group),
                        eye,
                        particle => ApplySmbActorGroupState(
                            particle,
                            groupIndex,
                            []))));
            }
            session.Hud = session.Track(
                Core.EntitySystem.GetRefEHandle(SpawnSmbParticle(
                    player.Slot,
                    smbAssets.Resources.Hud,
                    eye,
                    particle => ApplySmbHudState(
                        particle,
                        session.Game))));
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
            reply(
                "[SMB] Opened. A/D move, W/Space jump, Shift run, " +
                "E/Mouse1 fire, Tab pause, R restart, Esc close.");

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

    private static void ApplySmbTileGroupState(
        CParticleSystem? particle,
        int row,
        int tileGroup,
        IReadOnlyList<int> sequences,
        float cameraSubTileOffset)
    {
        if (particle?.IsValidEntity != true)
            return;

        var firstColumn = tileGroup * SmbTilesPerGroup;
        for (var sequenceGroup = 0; sequenceGroup < 3; sequenceGroup++)
        {
            var source = firstColumn + sequenceGroup * 3;
            particle.ServerControlPointAssignments[sequenceGroup] =
                (byte)(sequenceGroup + 1);
            particle.ServerControlPoints[sequenceGroup] = new Vector(
                GetSmbSequence(sequences, source),
                GetSmbSequence(sequences, source + 1),
                GetSmbSequence(sequences, source + 2));
        }
        particle.ServerControlPointAssignments[3] = 33;
        particle.ServerControlPoints[3] =
            new Vector(-cameraSubTileOffset, row, 0f);
        particle.ServerControlPointAssignmentsUpdated();
        particle.ServerControlPointsUpdated();
    }

    private static void ApplySmbActorGroupState(
        CParticleSystem? particle,
        int actorGroup,
        IReadOnlyList<SmbActorFrame> actors)
    {
        if (particle?.IsValidEntity != true)
            return;

        for (var localIndex = 0; localIndex < SmbActorsPerGroup; localIndex++)
        {
            var actorIndex = actorGroup * SmbActorsPerGroup + localIndex;
            var frame = actorIndex < actors.Count
                ? actors[actorIndex]
                : SmbActorFrame.Hidden;
            particle.ServerControlPointAssignments[localIndex] =
                (byte)(localIndex + 1);
            particle.ServerControlPoints[localIndex] = new Vector(
                frame.X,
                frame.Y,
                frame.Sequence);
        }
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
                    ? visible ? 1f : 0f
                    : visible
                        ? GetSmbSequence(sequences, sequenceIndex + 2) + 1
                        : 0);
        }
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
            case KeyKind.W:
            case KeyKind.Space:
                session.Jump = @event.Pressed;
                break;
            case KeyKind.Shift:
                session.Run = @event.Pressed;
                break;
            case KeyKind.E:
            case KeyKind.Mouse1:
                session.Fire = @event.Pressed;
                break;
            case KeyKind.Tab when @event.Pressed:
                session.PauseQueued = true;
                break;
            case KeyKind.R when @event.Pressed:
                session.RestartQueued = true;
                break;
            case KeyKind.Esc when @event.Pressed:
                CloseSmb(
                    @event.PlayerId,
                    notify: true,
                    reason: "key:Esc");
                break;
            default:
                return false;
        }

        Logger.LogInformation(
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
            DispatchSmbEvents(player, session.Game.Events);
        }

        if (simulatedFrames == SmbMaximumCatchUpFrames &&
            session.SimulationAccumulatorMs >= SmbFixedFrameMilliseconds)
        {
            session.SimulationAccumulatorMs = 0;
            Logger.LogDebug(
                "SMB catch-up budget exhausted for slot {Slot}; dropped accumulated time.",
                slot);
        }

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

            session.SentTileRows[row] = sequences;
            for (var group = 0; group < SmbTileGroupsPerRow; group++)
            {
                ApplySmbTileGroupState(
                    session.TileGroups[row, group]?.Particle,
                    row,
                    group,
                    sequences,
                    rendererSubTileOffset);
            }
        }

        var actors = snapshot.Actors
            .Where(actor =>
                actor.Visible &&
                actor.X > -32f &&
                actor.X < SmbGame.ViewportWidthPixels + 32f &&
                actor.Y > -32f &&
                actor.Y < SmbGame.ViewportHeightPixels + 32f)
            .Take(SmbActorSlots)
            .Select(actor => new SmbActorFrame(
                MathF.Floor(actor.X),
                MathF.Floor(actor.Y),
                smbAssets.ResolveSpriteSequence(actor.Sprite)))
            .ToArray();
        for (var group = 0; group < SmbActorGroups; group++)
        {
            ApplySmbActorGroupState(
                session.ActorGroups[group]?.Particle,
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
        IReadOnlyList<SmbEvent> events)
    {
        foreach (var gameEvent in events)
        {
            PlaySmbSound(player, gameEvent);
            if (gameEvent.Kind is
                SmbEventKind.PlayerDied or
                SmbEventKind.GameOver or
                SmbEventKind.LevelCompleted)
            {
                Logger.LogInformation(
                    "SMB_EVENT slot={Slot} kind={Kind} frame={Frame} x={X} y={Y}.",
                    player.Slot,
                    gameEvent.Kind,
                    smbSessions.TryGetValue(player.Slot, out var session)
                        ? session.Game.Frame
                        : -1,
                    gameEvent.X,
                    gameEvent.Y);
            }
            if (gameEvent.Kind == SmbEventKind.GameOver)
                player.SendChat("[SMB] GAME OVER — press R to restart.");
            else if (gameEvent.Kind == SmbEventKind.LevelCompleted)
                player.SendChat("[SMB] Course clear!");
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
        QAngle viewAngles)
    {
        public int Slot { get; } = slot;
        public SmbGame Game { get; } = game;
        public QAngle LastViewAngles { get; set; } = viewAngles;
        public List<SmbParticleRef> Particles { get; } = [];
        public SmbParticleRef? Background { get; set; }
        public SmbParticleRef?[,] TileGroups { get; } =
            new SmbParticleRef?[SmbTileRows, SmbTileGroupsPerRow];
        public SmbParticleRef?[] ActorGroups { get; } =
            new SmbParticleRef?[SmbActorGroups];
        public SmbParticleRef? Hud { get; set; }
        public SmbParticleRef? Settlement { get; set; }
        public int[][] SentTileRows { get; } =
            Enumerable.Range(0, SmbTileRows)
                .Select(_ => new int[SmbTileColumns])
                .ToArray();
        public SmbHudKey? SentHud { get; set; }
        public SmbSettlementKey? SentSettlement { get; set; }
        public int SentCameraTile { get; set; } = int.MinValue;
        public float SentCameraSubTileOffset { get; set; } = float.NaN;
        public bool Left { get; set; }
        public bool Right { get; set; }
        public bool Jump { get; set; }
        public bool Run { get; set; }
        public bool Fire { get; set; }
        public bool PauseQueued { get; set; }
        public bool RestartQueued { get; set; }
        public double SimulationAccumulatorMs { get; set; }
        public long LastSimulationAtMs { get; set; }
        public long LastRenderSyncAtMs { get; set; }
        public long LastTransmitRefreshAtMs { get; set; }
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
        public Dictionary<string, int> TileSequences { get; init; } =
            new(StringComparer.OrdinalIgnoreCase);
        public Dictionary<string, int> TileFrameSequences { get; init; } =
            new(StringComparer.OrdinalIgnoreCase);
        public Dictionary<string, int> SpriteSequences { get; init; } =
            new(StringComparer.OrdinalIgnoreCase);
        public Dictionary<string, string> EventSounds { get; init; } =
            new(StringComparer.OrdinalIgnoreCase);
        public SmbTileEdgeClipManifest TileEdgeClip { get; init; } = new();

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
            if (source.SchemaVersion != 1)
                return source.WithReadiness(
                    false,
                    $"unsupported schema {source.SchemaVersion}");
            if (!source.Installed)
                return source.WithReadiness(false, "installed=false");
            if (!source.Resources.IsComplete)
                return source.WithReadiness(false, "particle resource paths are incomplete");
            if (!source.TileEdgeClip.IsComplete)
            {
                return source.WithReadiness(
                    false,
                    "tile edge-clipping atlas contract is incomplete");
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
            if (source.TileSequences.Values
                    .Concat(source.TileFrameSequences.Values)
                    .Any(sequence =>
                        sequence < 0 ||
                        sequence >= source.TileEdgeClip.BaseSequenceCount))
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

            return source.WithReadiness(true, "ready");
        }

        private static bool IsSafeSmbSoundPath(string? soundPath)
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
            for (var row = SmbFirstParticleTileRow;
                row < SmbTileRows;
                row++)
            {
                for (var group = 0; group < SmbTileGroupsPerRow; group++)
                    yield return FormatTileGroupResource(row, group);
            }
            for (var group = 0; group < SmbActorGroups; group++)
                yield return FormatActorGroupResource(group);
            yield return Resources.Hud;
            yield return Resources.Settlement;
        }

        public string FormatTileGroupResource(int row, int group) =>
            string.Format(
                System.Globalization.CultureInfo.InvariantCulture,
                Resources.TileGroups,
                row,
                group);

        public string FormatActorGroupResource(int group) =>
            string.Format(
                System.Globalization.CultureInfo.InvariantCulture,
                Resources.ActorGroups,
                group);

        public int ResolveTileSequence(
            SmbTileCell tile,
            int viewportColumn,
            int cameraSubTileOffset)
        {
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
                    : TileEdgeClip.TransparentSequence;
            return SmbTileEdgeClip.ResolveSequence(
                baseSequence,
                TileEdgeClip.BaseSequenceCount,
                viewportColumn,
                cameraSubTileOffset,
                TileEdgeClip.TransparentSequence,
                TileEdgeClip.LeftSequences,
                TileEdgeClip.RightSequences);
        }

        public int ResolveSpriteSequence(SmbSpriteKey sprite) =>
            SpriteSequences.TryGetValue(sprite.ToString(), out var sequence)
                ? sequence
                : 0;

        private SmbAssetManifest WithReadiness(bool ready, string reason)
        {
            IsReady = ready;
            ReadinessReason = reason;
            return this;
        }
    }

    private sealed class SmbTileEdgeClipManifest
    {
        public int BaseSequenceCount { get; init; }
        public int MaxSubTileOffset { get; init; }
        public int TransparentSequence { get; init; }
        public int AtlasSequenceCount { get; init; }
        public int[] LeftSequences { get; init; } = [];
        public int[] RightSequences { get; init; } = [];

        [System.Text.Json.Serialization.JsonIgnore]
        public bool IsComplete =>
            BaseSequenceCount > 0 &&
            MaxSubTileOffset == SmbGame.TilePixels - 1 &&
            TransparentSequence >= 0 &&
            TransparentSequence < BaseSequenceCount &&
            AtlasSequenceCount > BaseSequenceCount &&
            AtlasSequenceCount <= 1024 &&
            LeftSequences.Length ==
                BaseSequenceCount * SmbGame.TilePixels &&
            RightSequences.Length ==
                BaseSequenceCount * SmbGame.TilePixels &&
            LeftSequences.Concat(RightSequences).All(sequence =>
                sequence >= 0 &&
                sequence < AtlasSequenceCount);
    }

    private sealed class SmbResourceManifest
    {
        public string Background { get; init; } = string.Empty;
        public string TileGroups { get; init; } = string.Empty;
        public string ActorGroups { get; init; } = string.Empty;
        public string Hud { get; init; } = string.Empty;
        public string Settlement { get; init; } = string.Empty;

        [System.Text.Json.Serialization.JsonIgnore]
        public bool IsComplete =>
            !string.IsNullOrWhiteSpace(Background) &&
            !string.IsNullOrWhiteSpace(TileGroups) &&
            TileGroups.Contains("{0", StringComparison.Ordinal) &&
            TileGroups.Contains("{1", StringComparison.Ordinal) &&
            !string.IsNullOrWhiteSpace(ActorGroups) &&
            ActorGroups.Contains("{0", StringComparison.Ordinal) &&
            !string.IsNullOrWhiteSpace(Hud) &&
            !string.IsNullOrWhiteSpace(Settlement);
    }
}
