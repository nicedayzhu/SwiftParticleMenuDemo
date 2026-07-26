using System.Text.Json;
using Microsoft.Extensions.Logging;
using SwiftlyS2.Shared.Commands;
using SwiftlyS2.Shared.EntitySystem;
using SwiftlyS2.Shared.Events;
using SwiftlyS2.Shared.Misc;
using SwiftlyS2.Shared.Natives;
using SwiftlyS2.Shared.Players;
using SwiftlyS2.Shared.SchemaDefinitions;
using SwiftlyS2.Shared.Trace;

namespace SwiftParticleMenuDemo;

public sealed partial class SwiftParticleMenuDemoPlugin
{
    private const string BoxModel = "models/props/crates/csgo_drop_crate_breakout.vmdl";
    private const string BoxSoundConfigFileName = "box_sounds.json";
    private const string BoxSoundHudRootParticle = "particles/swift_particle_menu/box_sound_hud_root.vpcf";
    private const string BoxSoundShellParticle = "particles/swift_particle_menu/box_sound_shell.vpcf";
    private const float BoxSoundPanelScale = 0.62f;
    private const float BoxSoundCursorSensitivity = 0.035f;
    private const float BoxSoundCursorXLimit = 0.703125f;
    private const float BoxSoundCursorYLimit = 0.65625f;
    private static readonly bool EnableBoxEntityDrop = false;
    private static readonly bool EnableBoxUseKeyInteraction = false;
    private const float BoxAimRadius = 34f;
    private const float BoxGravity = 800f;
    private const float BoxMaximumSimulationStepSeconds = 0.05f;
    private const float BoxGroundTraceDistance = 4096f;
    private const MaskTrace BoxWorldTraceMask =
        MaskTrace.Solid | MaskTrace.WorldGeometry | MaskTrace.StaticLevel | MaskTrace.PlayerClip;

    private static readonly Vector BoxTraceMins = new(-18f, -14f, -8f);
    private static readonly Vector BoxTraceMaxs = new(18f, 14f, 8f);

    // The generator uses a 1024x1024 canvas. RenderSprites center offsets use
    // half-canvas units, so these are exact conversions from the generated
    // tile centers: X=(312|712), Y=(336|688).
    private static readonly (float X, float Y)[] BoxSoundTileCenters =
    [
        (-0.390625f, 0.34375f),
        (0.390625f, 0.34375f),
        (-0.390625f, -0.34375f),
        (0.390625f, -0.34375f)
    ];

    private static readonly BoxSoundItem[] DefaultBoxSoundItems =
    [
        new("big_dog_bark", "大狗叫", "particles/swift_particle_menu/box_sound_big_dog_bark.vpcf", "sounds/dagou/dagoujiao.vsnd"),
        new("hakimi", "哈基米", "particles/swift_particle_menu/box_sound_hakimi.vpcf", "sounds/dagou/hajimi.vsnd"),
        new("genshin_start", "原神启动", "particles/swift_particle_menu/box_sound_genshin_start.vpcf", "sounds/dagou/yaunshen.vsnd"),
        new("spike", "爆能器", "particles/swift_particle_menu/box_sound_spike.vpcf", "sounds/dagou/baonengqi.vsnd")
    ];

    private static readonly string[] BoxSoundParticleResources =
    [
        BoxSoundHudRootParticle,
        BoxSoundShellParticle,
        ..DefaultBoxSoundItems.Select(item => item.ParticlePath),
        "particles/swift_particle_menu/box_sound_highlight_1.vpcf",
        "particles/swift_particle_menu/box_sound_highlight_2.vpcf",
        "particles/swift_particle_menu/box_sound_highlight_3.vpcf",
        "particles/swift_particle_menu/box_sound_highlight_4.vpcf"
    ];

    private readonly Dictionary<uint, BoxDrop> boxDrops = [];
    private readonly Dictionary<int, uint> ownedBoxIndexes = [];
    private readonly Dictionary<int, BoxSoundMenuSession> boxSoundSessions = [];
    private readonly Dictionary<int, long> boxSoundChatOpenAtMs = [];
    private readonly List<KeyValuePair<uint, BoxDrop>> boxDropTickSnapshot = [];
    private readonly List<KeyValuePair<int, BoxSoundMenuSession>> boxSoundSessionTickSnapshot = [];
    private BoxSoundRuntimeConfiguration boxSoundConfig = BoxSoundRuntimeConfiguration.CreateDefault();

    private void InitializeBoxSoundFeature()
    {
        boxSoundConfig = LoadBoxSoundConfiguration();
        Logger.LogInformation(
            "Box sound feature loaded: interaction distance={Distance:F0}, lifetime={Lifetime:F0}s, broadcast={Broadcast}.",
            boxSoundConfig.InteractionDistance,
            boxSoundConfig.DropLifetimeSeconds,
            boxSoundConfig.BroadcastToAllPlayers);
    }

    private void ShutdownBoxSoundFeature()
    {
        foreach (var slot in boxSoundSessions.Keys.ToArray())
        {
            CloseBoxSoundMenu(slot, notify: false, reason: "unload");
        }

        foreach (var entityIndex in boxDrops.Keys.ToArray())
        {
            RemoveBoxDrop(entityIndex, "unload");
        }
    }

    private void AddBoxSoundPrecacheResources(
        IOnPrecacheResourceEvent @event,
        ref int resourceCount)
    {
        if (EnableBoxEntityDrop)
        {
            @event.AddItem(BoxModel);
            resourceCount++;
        }

        foreach (var resource in BoxSoundParticleResources)
        {
            @event.AddItem(resource);
            resourceCount++;
        }

        foreach (var item in boxSoundConfig.Items)
        {
            if (IsSafeSoundPath(item.SoundPath))
            {
                @event.AddItem(item.SoundPath);
                resourceCount++;
            }
        }
    }

    [Command("box", registerRaw: true, helpText: "Open the sound menu directly.")]
    public void SpawnBoxCommand(ICommandContext context)
    {
        var player = context.Sender;
        if (player?.IsValid != true)
        {
            context.Reply("[Box] This command must be run by an in-game player.");
            return;
        }

        if (boxSoundChatOpenAtMs.TryGetValue(player.Slot, out var lastChatOpenAt) &&
            Environment.TickCount64 - lastChatOpenAt < 750)
        {
            return;
        }

        OpenBoxSoundEntry(player, context.Reply, "command");
    }

    private static bool IsBoxSoundChatAlias(string command)
    {
        return command.Equals("box", StringComparison.OrdinalIgnoreCase) ||
            command.Equals("!box", StringComparison.OrdinalIgnoreCase) ||
            command.Equals(".box", StringComparison.OrdinalIgnoreCase);
    }

    private HookResult OpenBoxSoundMenuFromChat(
        int playerId,
        string text,
        bool teamOnly)
    {
        var player = Core.PlayerManager.GetPlayer(playerId);
        if (player?.IsValid != true)
            return HookResult.Handled;

        Logger.LogInformation(
            "Box sound chat alias received from slot {Slot}: {Text} teamOnly={TeamOnly}.",
            playerId,
            text,
            teamOnly);
        OpenBoxSoundEntry(player, message => player.SendChat(message), "chat");
        boxSoundChatOpenAtMs[player.Slot] = Environment.TickCount64;
        return HookResult.Stop;
    }

    private void OpenBoxSoundEntry(
        IPlayer player,
        Action<string> reply,
        string source)
    {
        if (EnableBoxEntityDrop)
        {
            SpawnBoxForPlayer(player, reply, source);
            return;
        }

        if (!player.IsAlive || player.PlayerPawn?.IsValid != true)
        {
            reply("[Box] 你必须存活才能打开音效菜单。");
            return;
        }

        OpenBoxSoundMenu(player, $"{source}-direct");
    }

    private void SpawnBoxForPlayer(IPlayer player, Action<string> reply, string source)
    {
        if (!player.IsAlive || player.PlayerPawn?.IsValid != true)
        {
            reply("[Box] 你必须存活才能投放武器箱。");
            return;
        }

        if (!TryGetViewPose(player, out var eye, out var viewAngles))
        {
            reply("[Box] 无法读取玩家视角。");
            return;
        }

        if (ownedBoxIndexes.TryGetValue(player.Slot, out var previousIndex))
        {
            RemoveBoxDrop(previousIndex, "owner-replaced");
        }

        try
        {
            viewAngles.ToDirectionVectors(out var forward, out _, out _);
            forward = NormalizeOr(forward, new Vector(1f, 0f, 0f));
            var horizontalForward = NormalizeOr(
                new Vector(forward.X, forward.Y, 0f),
                new Vector(1f, 0f, 0f));
            var pawnOrigin = player.PlayerPawn.AbsOrigin ?? (eye - new Vector(0f, 0f, 64f));
            var playerRelativePosition = pawnOrigin + (horizontalForward * 72f);
            var dropPosition = playerRelativePosition + new Vector(0f, 0f, 96f);
            var initialVelocity = new Vector(0f, 0f, -25f);
            var hasTracedLanding = TryFindBoxLandingPosition(dropPosition, out var landingPosition);
            if (!hasTracedLanding)
            {
                landingPosition = new Vector(
                    playerRelativePosition.X,
                    playerRelativePosition.Y,
                    MathF.Min(pawnOrigin.Z + 8f, dropPosition.Z - 8f));
                Logger.LogWarning(
                    "BOX_GROUND_FALLBACK slot={Slot} start={Start} fallback={Fallback}.",
                    player.Slot,
                    dropPosition,
                    landingPosition);
            }

            // The Breakout case is a display model and has no VPhysics mesh.
            // prop_physics therefore logs "Cannot create physics" and never
            // becomes a usable falling prop. Render it as a dynamic override
            // and simulate its short drop with a hull trace instead.
            var prop = Core.EntitySystem.CreateEntityByDesignerName<CDynamicProp>("prop_dynamic_override");
            if (prop?.IsValid != true)
            {
                reply("[Box] 武器箱实体创建失败。");
                return;
            }

            using CEntityKeyValues keyValues = new();
            keyValues.Set<string>("model", BoxModel);
            keyValues.Set<float>("modelscale", 1f);
            keyValues.Set<int>("solid", 0);
            prop.DispatchSpawn(keyValues);
            var dropAngles = new QAngle(0f, viewAngles.Yaw + 90f, 0f);
            prop.Teleport(dropPosition, dropAngles, Vector.Zero);

            var drop = new BoxDrop(
                Core.EntitySystem.GetRefEHandle(prop),
                player.Slot,
                initialVelocity,
                dropAngles,
                landingPosition);
            boxDrops[prop.Index] = drop;
            ownedBoxIndexes[player.Slot] = prop.Index;

            var entityIndex = prop.Index;
            Core.Scheduler.DelayBySeconds(boxSoundConfig.DropLifetimeSeconds, () =>
            {
                if (boxDrops.TryGetValue(entityIndex, out var current) && ReferenceEquals(current, drop))
                {
                    RemoveBoxDrop(entityIndex, "timeout");
                }
            });

            Logger.LogInformation(
                "BOX_DROP slot={Slot} entity={EntityIndex} source={Source} playerOrigin={PlayerOrigin} position={Position} landing={Landing} groundTrace={GroundTrace} model={Model} movement=kinematic.",
                player.Slot,
                prop.Index,
                source,
                pawnOrigin,
                dropPosition,
                landingPosition,
                hasTracedLanding,
                BoxModel);
            reply("[Box] 武器箱已投放，测试菜单将自动打开。");
            OpenBoxSoundMenu(player, $"{source}-auto-open");
        }
        catch (Exception ex)
        {
            Logger.LogError(ex, "Failed to spawn a box for slot {Slot}.", player.Slot);
            reply("[Box] 武器箱生成失败，请查看服务端日志。");
        }
    }

    private bool TryHandleBoxSoundKeyEvent(IOnClientKeyStateChangedEvent @event)
    {
        if (!@event.Pressed)
            return false;

        if (boxSoundSessions.TryGetValue(@event.PlayerId, out var session) && !session.Closing)
        {
            if (@event.Key == KeyKind.E || @event.Key == KeyKind.Mouse1)
            {
                if (Environment.TickCount64 - session.OpenedAtMs >= 250)
                {
                    SelectBoxSoundItem(session, $"key:{@event.Key}");
                    session.LastButtons |= @event.Key == KeyKind.E
                        ? GameButtonFlags.E
                        : GameButtonFlags.Mouse1;
                }
                return true;
            }

            if (@event.Key == KeyKind.R || @event.Key == KeyKind.Esc)
            {
                CloseBoxSoundMenu(@event.PlayerId, notify: true, reason: $"key:{@event.Key}");
                return true;
            }

            return false;
        }

        // Disabled during the direct-open testing phase. Set the switch back to
        // true when aiming at the dropped box and pressing E should open it.
        if (EnableBoxUseKeyInteraction &&
            @event.Key == KeyKind.E &&
            !sessions.ContainsKey(@event.PlayerId))
        {
            var player = Core.PlayerManager.GetPlayer(@event.PlayerId);
            if (player?.IsValid == true && TryGetAimedBox(player, out var drop))
            {
                OpenBoxSoundMenu(player, "use-key");
                return true;
            }
        }

        return false;
    }

    private void TickBoxSoundFeature()
    {
        if (EnableBoxEntityDrop && boxDrops.Count > 0)
        {
            SimulateBoxDrops();
            CleanupInvalidBoxDrops();
        }

        if (boxSoundSessions.Count == 0)
            return;

        boxSoundSessionTickSnapshot.Clear();
        foreach (var entry in boxSoundSessions)
        {
            boxSoundSessionTickSnapshot.Add(entry);
        }

        foreach (var (slot, session) in boxSoundSessionTickSnapshot)
        {
            if (!boxSoundSessions.TryGetValue(slot, out var currentSession) || !ReferenceEquals(currentSession, session))
                continue;

            try
            {
                TickBoxSoundMenu(slot, session);
            }
            catch (Exception ex)
            {
                Logger.LogWarning(ex, "Box sound menu tick failed for slot {Slot}; closing session.", slot);
                CloseBoxSoundMenu(slot, notify: false, reason: "tick-error");
            }
        }
    }

    private void OnBoxSoundClientConnected(IOnClientConnectedEvent @event)
    {
        foreach (var session in boxSoundSessions.Values)
        {
            if (session.Root?.IsValidEntity == true)
            {
                session.Root.SetTransmitState(
                    @event.PlayerId == session.Slot,
                    @event.PlayerId);
            }
        }
    }

    private void OnBoxSoundClientDisconnected(IOnClientDisconnectedEvent @event)
    {
        boxSoundChatOpenAtMs.Remove(@event.PlayerId);
        CloseBoxSoundMenu(
            @event.PlayerId,
            notify: false,
            reason: "disconnect");

        if (ownedBoxIndexes.TryGetValue(@event.PlayerId, out var entityIndex))
        {
            RemoveBoxDrop(entityIndex, "owner-disconnect");
        }
    }

    private void CaptureBoxDropTickSnapshot()
    {
        boxDropTickSnapshot.Clear();
        foreach (var entry in boxDrops)
        {
            boxDropTickSnapshot.Add(entry);
        }
    }

    private void SimulateBoxDrops()
    {
        var now = Environment.TickCount64;
        CaptureBoxDropTickSnapshot();
        foreach (var (entityIndex, drop) in boxDropTickSnapshot)
        {
            if (!boxDrops.TryGetValue(entityIndex, out var currentDrop) || !ReferenceEquals(currentDrop, drop))
                continue;

            try
            {
                var entity = drop.Entity;
                if (!drop.IsFalling || entity?.IsValid != true || entity.AbsOrigin is not { } origin)
                    continue;

                var elapsedMs = now - drop.LastSimulatedAtMs;
                drop.LastSimulatedAtMs = now;
                if (elapsedMs <= 0)
                    continue;

                var deltaSeconds = Math.Clamp(
                    elapsedMs / 1000f,
                    0f,
                    BoxMaximumSimulationStepSeconds);
                drop.Velocity += new Vector(0f, 0f, -BoxGravity * deltaSeconds);
                var nextPosition = origin + (drop.Velocity * deltaSeconds);

                if (nextPosition.Z <= drop.LandingPosition.Z)
                {
                    entity.Teleport(drop.LandingPosition, drop.Angles, Vector.Zero);
                    drop.Velocity = Vector.Zero;
                    drop.IsFalling = false;
                    Logger.LogInformation(
                        "BOX_LANDED entity={EntityIndex} position={Position}.",
                        entityIndex,
                        drop.LandingPosition);
                    continue;
                }

                entity.Teleport(nextPosition, drop.Angles, Vector.Zero);
            }
            catch (Exception ex)
            {
                Logger.LogWarning(
                    ex,
                    "Box drop simulation failed for entity {EntityIndex}; removing it.",
                    entityIndex);
                RemoveBoxDrop(entityIndex, "simulation-error");
            }
        }
    }

    private bool TryFindBoxLandingPosition(Vector start, out Vector landingPosition)
    {
        landingPosition = default;
        try
        {
            var end = start + new Vector(0f, 0f, -BoxGroundTraceDistance);
            var traceOptions = TraceParams.Builder()
                .WithHullRay(BoxTraceMins, BoxTraceMaxs)
                .WithIterateEntities(true)
                .WithObjectQuery(RnQueryObjectSet.All)
                .WithInteraction(BoxWorldTraceMask, MaskTrace.Empty, MaskTrace.Solid)
                .WithCollisionGroup(CollisionGroup.PlayerMovement)
                .HitSolid()
                .Build();
            var trace = Core.Trace.TraceShapeLine(start, end, traceOptions);
            if (!trace.DidHit || trace.StartInSolid)
                return false;

            var traveledFraction = Math.Clamp(trace.Fraction, 0f, 1f);
            landingPosition = start + ((end - start) * traveledFraction) + (trace.HitNormal * 0.25f);
            return true;
        }
        catch (Exception ex)
        {
            Logger.LogWarning(ex, "Box ground trace failed at {Start}.", start);
            return false;
        }
    }

    private void TickBoxSoundMenu(int slot, BoxSoundMenuSession session)
    {
        var player = Core.PlayerManager.GetPlayer(slot);
        if (player?.IsValid != true || !player.IsAlive || player.PlayerPawn?.IsValid != true)
        {
            CloseBoxSoundMenu(slot, notify: false, reason: "invalid-player");
            return;
        }

        if (session.Root?.IsValidEntity != true)
        {
            CloseBoxSoundMenu(slot, notify: false, reason: "invalid-particle");
            return;
        }

        UpdateBoxSoundCursor(session, player);

        var now = Environment.TickCount64;
        if (now - session.LastTransmitRefreshAtMs >= RuntimeConfig.Network.TransmitRefreshIntervalMs)
        {
            ApplyBoxSoundTransmit(session);
        }

        var buttons = player.PressedButtons;
        var pressed = buttons & ~session.LastButtons;
        session.LastButtons = buttons;

        if (now - session.OpenedAtMs >= 250 &&
            (HasButton(pressed, GameButtonFlags.Mouse1) || HasButton(pressed, GameButtonFlags.E)))
        {
            SelectBoxSoundItem(session, "button");
            return;
        }

        if (HasButton(pressed, GameButtonFlags.R))
        {
            CloseBoxSoundMenu(slot, notify: true, reason: "button");
        }
    }

    private bool TryGetAimedBox(IPlayer player, out BoxDrop drop)
    {
        drop = null!;
        if (boxDrops.Count == 0 || !TryGetViewPose(player, out var eye, out var viewAngles))
            return false;

        viewAngles.ToDirectionVectors(out var forward, out _, out _);
        forward = NormalizeOr(forward, new Vector(1f, 0f, 0f));

        BoxDrop? best = null;
        var bestPerpendicularSquared = float.MaxValue;
        var bestProjection = float.MaxValue;
        var maxDistance = boxSoundConfig.InteractionDistance;

        foreach (var candidate in boxDrops.Values)
        {
            var entity = candidate.Entity;
            if (entity?.IsValid != true || entity.AbsOrigin is not { } origin)
                continue;

            var toBox = origin - eye;
            var projection = Vector.Dot(toBox, forward);
            if (projection <= 0f || projection > maxDistance)
                continue;

            var perpendicular = toBox - (forward * projection);
            var perpendicularSquared = perpendicular.LengthSquared();
            if (perpendicularSquared > BoxAimRadius * BoxAimRadius)
                continue;

            if (perpendicularSquared < bestPerpendicularSquared ||
                (MathF.Abs(perpendicularSquared - bestPerpendicularSquared) < 0.01f && projection < bestProjection))
            {
                best = candidate;
                bestPerpendicularSquared = perpendicularSquared;
                bestProjection = projection;
            }
        }

        if (best is null)
            return false;

        var bestEntity = best.Entity;
        if (bestEntity?.IsValid != true || bestEntity.AbsOrigin is not { } bestOrigin ||
            !HasLineOfSightToBox(player, eye, bestOrigin, bestEntity))
        {
            return false;
        }

        drop = best;
        return true;
    }

    private bool HasLineOfSightToBox(IPlayer player, Vector eye, Vector boxOrigin, CDynamicProp box)
    {
        try
        {
            var traceOptions = TraceParams.Builder()
                .WithLineRay()
                .WithIterateEntities(true)
                .WithObjectQuery(RnQueryObjectSet.All)
                .WithInteraction(
                    BoxWorldTraceMask | MaskTrace.Player | MaskTrace.Hitbox | MaskTrace.Npc,
                    MaskTrace.Empty,
                    MaskTrace.Solid)
                .WithCollisionGroup(CollisionGroup.PlayerMovement)
                .HitSolid()
                .IgnoreEntity(player.RequiredPlayerPawn)
                .Build();

            var trace = Core.Trace.TraceShapeLine(eye, boxOrigin, traceOptions);
            return !trace.DidHit || trace.Entity?.Index == box.Index;
        }
        catch (Exception ex)
        {
            Logger.LogDebug(ex, "Box line-of-sight trace failed for entity {EntityIndex}.", box.Index);
            return true;
        }
    }

    private void OpenBoxSoundMenu(IPlayer player, string source)
    {
        if (!TryGetViewPose(player, out var eye, out var viewAngles))
            return;

        CloseSession(player.Slot, notify: false, reason: "open-box-sound-menu");
        CloseBoxSoundMenu(player.Slot, notify: false, reason: "replace");

        try
        {
            var session = new BoxSoundMenuSession(player.Slot, viewAngles)
            {
                LastButtons = player.PressedButtons,
                CursorX = BoxSoundTileCenters[0].X,
                CursorY = BoxSoundTileCenters[0].Y,
                HoverIndex = 0
            };

            // Match the existing menu_hud_root protocol: one root entity owns
            // full-canvas child layers and the already-generated menu cursor.
            // Every child inherits this single panel scale and CP state.
            session.Root = SpawnMenuParticle(
                player.Slot,
                BoxSoundHudRootParticle,
                eye,
                viewAngles,
                startActive: true,
                new HudParticleLayout(
                    0f,
                    0f,
                    BoxSoundPanelScale,
                    new Vector(255f, 255f, 255f),
                    Frame: 1,
                    CursorX: session.CursorX,
                    CursorY: session.CursorY));

            // SpawnMenuParticle applied the static CP assignments and initial
            // layout. Future cursor updates only need CP33/CP34 deltas.
            session.SentCursorX = session.CursorX;
            session.SentCursorY = session.CursorY;
            session.SentHoverIndex = session.HoverIndex;

            boxSoundSessions[player.Slot] = session;
            ApplyBoxSoundTransmit(session);
            PlayMenuSound(player, OpenSound);
            player.SendChat("[Box] 移动鼠标选择图片，按 E / 左键播放，R / Esc 关闭。");

            Logger.LogInformation(
                "BOX_MENU_OPEN slot={Slot} source={Source}.",
                player.Slot,
                source);
        }
        catch (Exception ex)
        {
            Logger.LogError(ex, "Failed to open box sound menu for slot {Slot}.", player.Slot);
            CloseBoxSoundMenu(player.Slot, notify: false, reason: "open-error");
            player.SendChat("[Box] 四宫格菜单创建失败，请检查自定义资源是否已编译并安装到客户端。");
        }
    }

    private void UpdateBoxSoundCursor(BoxSoundMenuSession session, IPlayer player)
    {
        if (!TryGetViewPose(player, out _, out var viewAngles))
            return;

        var yawDelta = NormalizeAngleDelta(viewAngles.Yaw - session.LastViewAngles.Yaw);
        var pitchDelta = NormalizeAngleDelta(viewAngles.Pitch - session.LastViewAngles.Pitch);
        session.LastViewAngles = viewAngles;

        // Ignore view-angle discontinuities caused by teleports, reconnects,
        // or another plugin changing the player's view.
        yawDelta = Math.Clamp(yawDelta, -12f, 12f);
        pitchDelta = Math.Clamp(pitchDelta, -12f, 12f);

        // HUD CP33.X grows toward the opposite screen direction from the
        // player's yaw, so horizontal input must use the inverse yaw delta.
        var nextX = Math.Clamp(
            session.CursorX - (yawDelta * BoxSoundCursorSensitivity),
            -BoxSoundCursorXLimit,
            BoxSoundCursorXLimit);
        var nextY = Math.Clamp(
            session.CursorY - (pitchDelta * BoxSoundCursorSensitivity),
            -BoxSoundCursorYLimit,
            BoxSoundCursorYLimit);

        if (MathF.Abs(nextX - session.CursorX) < 0.001f && MathF.Abs(nextY - session.CursorY) < 0.001f)
            return;

        session.CursorX = nextX;
        session.CursorY = nextY;
        var hover = ComputeBoxSoundHover(session.CursorX, session.CursorY);
        if (hover != session.HoverIndex)
        {
            session.HoverIndex = hover;
            PlayMenuSound(player, OpenSound);
        }

        ApplyBoxSoundHudState(session);
    }

    private static int ComputeBoxSoundHover(float cursorX, float cursorY)
    {
        var column = cursorX < 0f ? 0 : 1;
        var row = cursorY >= 0f ? 0 : 1;
        return (row * 2) + column;
    }

    private void ApplyBoxSoundHudState(BoxSoundMenuSession session)
    {
        var root = session.Root;
        if (root?.IsValidEntity != true)
            return;

        var cursorXChanged = session.CursorX != session.SentCursorX;
        var cursorYChanged = session.CursorY != session.SentCursorY;
        var hoverChanged = session.HoverIndex != session.SentHoverIndex;

        if (!cursorXChanged && !cursorYChanged && !hoverChanged)
        {
            return;
        }

        if (cursorXChanged)
        {
            var controlPoint33 = root.ServerControlPoints[2];
            root.ServerControlPoints[2] = new Vector(controlPoint33.X, controlPoint33.Y, session.CursorX);
            session.SentCursorX = session.CursorX;
        }

        if (cursorYChanged || hoverChanged)
        {
            var controlPoint34 = root.ServerControlPoints[3];
            root.ServerControlPoints[3] = new Vector(
                controlPoint34.X,
                session.HoverIndex + 1f,
                session.CursorY);
            session.SentCursorY = session.CursorY;
            session.SentHoverIndex = session.HoverIndex;
        }

        root.ServerControlPointsUpdated();
    }

    private void SelectBoxSoundItem(BoxSoundMenuSession session, string source)
    {
        if (session.Closing || session.HoverIndex < 0 || session.HoverIndex >= boxSoundConfig.Items.Length)
            return;

        var item = boxSoundConfig.Items[session.HoverIndex];
        var player = Core.PlayerManager.GetPlayer(session.Slot);
        if (player?.IsValid == true)
        {
            PlayMenuSound(player, SelectSound);
            PlayConfiguredBoxSound(player, item);
        }

        Logger.LogInformation(
            "BOX_SOUND_PLAY slot={Slot} item={ItemId} source={Source} configured={Configured}.",
            session.Slot,
            item.Id,
            source,
            !string.IsNullOrWhiteSpace(item.SoundPath));
    }

    private void PlayConfiguredBoxSound(IPlayer selectingPlayer, BoxSoundItem item)
    {
        if (!IsSafeSoundPath(item.SoundPath))
        {
            selectingPlayer.SendChat($"[Box] 已选择“{item.Label}”，音频尚未配置；请填写 {BoxSoundConfigFileName}。");
            return;
        }

        IEnumerable<IPlayer> recipients = boxSoundConfig.BroadcastToAllPlayers
            ? Core.PlayerManager.GetAllPlayers()
            : [selectingPlayer];
        foreach (var recipient in recipients)
        {
            if (recipient?.IsValid != true)
                continue;

            try
            {
                recipient.ExecuteCommand($"play {item.SoundPath}");
            }
            catch (Exception ex)
            {
                Logger.LogDebug(
                    ex,
                    "Failed to play box sound {SoundPath} for slot {Slot}.",
                    item.SoundPath,
                    recipient.Slot);
            }
        }
    }

    private void ApplyBoxSoundTransmit(BoxSoundMenuSession session)
    {
        var root = session.Root;
        if (root?.IsValidEntity != true)
            return;

        foreach (var player in Core.PlayerManager.GetAllPlayers())
        {
            if (player?.IsValid != true)
                continue;

            var visible = player.Slot == session.Slot;
            root.SetTransmitState(visible, player.Slot);
        }

        session.LastTransmitRefreshAtMs = Environment.TickCount64;
    }

    private void CloseBoxSoundMenu(int slot, bool notify, string reason)
    {
        if (!boxSoundSessions.Remove(slot, out var session))
            return;

        session.Closing = true;
        BeginParticleRemoval(session.Root, $"box-menu-close:{reason}");

        var player = Core.PlayerManager.GetPlayer(slot);
        if (player?.IsValid == true && reason != "selected")
        {
            PlayMenuSound(player, CloseSound);
            if (notify)
            {
                // player.SendChat("[Box] 音效菜单已关闭。");
            }
        }

        Logger.LogInformation("BOX_MENU_CLOSE slot={Slot} reason={Reason}.", slot, reason);
    }

    private void RemoveBoxDrop(uint entityIndex, string reason)
    {
        if (!boxDrops.Remove(entityIndex, out var drop))
            return;

        if (ownedBoxIndexes.TryGetValue(drop.OwnerSlot, out var ownedIndex) && ownedIndex == entityIndex)
        {
            ownedBoxIndexes.Remove(drop.OwnerSlot);
        }

        try
        {
            var entity = drop.Entity;
            if (entity?.IsValid == true)
            {
                entity.Despawn();
            }
        }
        catch (Exception ex)
        {
            Logger.LogDebug(ex, "Failed to remove box entity {EntityIndex}; reason={Reason}.", entityIndex, reason);
        }

        Logger.LogInformation("BOX_REMOVE entity={EntityIndex} owner={OwnerSlot} reason={Reason}.", entityIndex, drop.OwnerSlot, reason);
    }

    private void CleanupInvalidBoxDrops()
    {
        CaptureBoxDropTickSnapshot();
        foreach (var (entityIndex, drop) in boxDropTickSnapshot)
        {
            if (!boxDrops.TryGetValue(entityIndex, out var currentDrop) || !ReferenceEquals(currentDrop, drop))
                continue;

            if (drop.Entity?.IsValid != true)
            {
                boxDrops.Remove(entityIndex);
                if (ownedBoxIndexes.TryGetValue(drop.OwnerSlot, out var ownedIndex) && ownedIndex == entityIndex)
                {
                    ownedBoxIndexes.Remove(drop.OwnerSlot);
                }
            }
        }
    }

    private BoxSoundRuntimeConfiguration LoadBoxSoundConfiguration()
    {
        var defaults = BoxSoundRuntimeConfiguration.CreateDefault();
        var path = Path.Combine(Core.PluginPath, BoxSoundConfigFileName);
        if (!File.Exists(path))
        {
            Logger.LogInformation(
                "Box sound config not found at {Path}; using bundled defaults.",
                path);
            return defaults;
        }

        try
        {
            var file = JsonSerializer.Deserialize<BoxSoundConfigurationFile>(
                File.ReadAllText(path),
                new JsonSerializerOptions
                {
                    PropertyNameCaseInsensitive = true,
                    AllowTrailingCommas = true,
                    ReadCommentHandling = JsonCommentHandling.Skip
                });

            var configuredItems = file?.Items ?? [];
            var normalizedItems = new BoxSoundItem[DefaultBoxSoundItems.Length];
            for (var i = 0; i < DefaultBoxSoundItems.Length; i++)
            {
                var fallback = DefaultBoxSoundItems[i];
                var configured = configuredItems.FirstOrDefault(item =>
                    string.Equals(item.Id, fallback.Id, StringComparison.OrdinalIgnoreCase));
                var label = string.IsNullOrWhiteSpace(configured?.Label) ? fallback.Label : configured.Label.Trim();
                var soundPath = NormalizeSoundPath(configured?.Sound);
                normalizedItems[i] = fallback with { Label = label, SoundPath = soundPath };
            }

            return new BoxSoundRuntimeConfiguration(
                Math.Clamp(file?.InteractionDistance ?? defaults.InteractionDistance, 80f, 400f),
                Math.Clamp(file?.DropLifetimeSeconds ?? defaults.DropLifetimeSeconds, 30f, 900f),
                file?.BroadcastToAllPlayers ?? defaults.BroadcastToAllPlayers,
                normalizedItems);
        }
        catch (Exception ex)
        {
            Logger.LogWarning(
                ex,
                "Failed to load box sound config {Path}; using bundled defaults.",
                path);
            return defaults;
        }
    }

    private static string NormalizeSoundPath(string? soundPath)
    {
        var normalized = soundPath?.Trim().Replace('\\', '/') ?? string.Empty;
        return IsSafeSoundPath(normalized) ? normalized : string.Empty;
    }

    private static bool IsSafeSoundPath(string? soundPath)
    {
        if (string.IsNullOrWhiteSpace(soundPath) ||
            !soundPath.StartsWith("sounds/", StringComparison.OrdinalIgnoreCase) ||
            !soundPath.EndsWith(".vsnd", StringComparison.OrdinalIgnoreCase))
        {
            return false;
        }

        if (!soundPath.All(character =>
                char.IsAsciiLetterOrDigit(character) || character is '/' or '_' or '-' or '.'))
        {
            return false;
        }

        var segments = soundPath.Split('/');
        return segments.Length >= 2 &&
            segments.All(segment =>
                segment.Length > 0 &&
                !segment.Equals(".", StringComparison.Ordinal) &&
                !segment.Equals("..", StringComparison.Ordinal));
    }

    private sealed class BoxDrop(
        CHandle<CDynamicProp> entityHandle,
        int ownerSlot,
        Vector velocity,
        QAngle angles,
        Vector landingPosition)
    {
        public CHandle<CDynamicProp> EntityHandle { get; } = entityHandle;
        public CDynamicProp? Entity => EntityHandle.Value;
        public int OwnerSlot { get; } = ownerSlot;
        public Vector Velocity { get; set; } = velocity;
        public QAngle Angles { get; } = angles;
        public Vector LandingPosition { get; } = landingPosition;
        public long LastSimulatedAtMs { get; set; } = Environment.TickCount64;
        public bool IsFalling { get; set; } = true;
    }

    private sealed class BoxSoundMenuSession(int slot, QAngle viewAngles)
    {
        public int Slot { get; } = slot;
        public CParticleSystem? Root { get; set; }
        public int HoverIndex { get; set; }
        public float CursorX { get; set; }
        public float CursorY { get; set; }
        public QAngle LastViewAngles { get; set; } = viewAngles;
        public GameButtonFlags LastButtons { get; set; }
        public long OpenedAtMs { get; } = Environment.TickCount64;
        public float SentCursorX { get; set; }
        public float SentCursorY { get; set; }
        public int SentHoverIndex { get; set; } = -1;
        public long LastTransmitRefreshAtMs { get; set; }
        public bool Closing { get; set; }
    }

    private sealed record BoxSoundItem(string Id, string Label, string ParticlePath, string SoundPath);

    private sealed record BoxSoundRuntimeConfiguration(
        float InteractionDistance,
        float DropLifetimeSeconds,
        bool BroadcastToAllPlayers,
        BoxSoundItem[] Items)
    {
        public static BoxSoundRuntimeConfiguration CreateDefault()
        {
            return new BoxSoundRuntimeConfiguration(
                190f,
                180f,
                false,
                DefaultBoxSoundItems.Select(item => item with { }).ToArray());
        }
    }

    private sealed class BoxSoundConfigurationFile
    {
        public float InteractionDistance { get; init; } = 190f;
        public float DropLifetimeSeconds { get; init; } = 180f;
        public bool BroadcastToAllPlayers { get; init; }
        public BoxSoundConfigurationItem[] Items { get; init; } = [];
    }

    private sealed class BoxSoundConfigurationItem
    {
        public string Id { get; init; } = string.Empty;
        public string Label { get; init; } = string.Empty;
        public string Sound { get; init; } = string.Empty;
    }
}
