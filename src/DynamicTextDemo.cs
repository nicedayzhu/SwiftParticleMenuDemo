using Microsoft.Extensions.Logging;
using System.Globalization;
using System.Text.Json;
using SwiftlyS2.Shared;
using SwiftlyS2.Shared.Commands;
using SwiftlyS2.Shared.EntitySystem;
using SwiftlyS2.Shared.Events;
using SwiftlyS2.Shared.Misc;
using SwiftlyS2.Shared.Natives;
using SwiftlyS2.Shared.Players;
using SwiftlyS2.Shared.SchemaDefinitions;

namespace SwiftParticleMenuDemo;

public sealed partial class SwiftParticleMenuDemoPlugin
{
    private const string DynamicTextDemoRootParticle =
        "particles/swift_particle_menu/dynamic_text_demo_root.vpcf";
    private const string DynamicTextDemoConfigFileName = "dynamic_text_demo.json";
    private const long DynamicTextDemoTransmitRefreshIntervalMs = 1000;

    private readonly Dictionary<int, DynamicTextDemoSession> dynamicTextDemoSessions = [];
    private readonly Dictionary<int, long> dynamicTextDemoChatToggleAtMs = [];
    private volatile DynamicTextDemoConfig dynamicTextDemoConfig =
        DynamicTextDemoConfig.Normalize(null);

    private DynamicTextDemoConfig DynamicTextDemoRuntimeConfig =>
        dynamicTextDemoConfig;

    [Command(
        "swift_particle_dynamic_text_demo",
        registerRaw: true,
        helpText: "Toggle the standalone live-speed dynamic-text demo.")]
    public void ToggleDynamicTextDemoCommand(ICommandContext context)
    {
        ToggleDynamicTextDemoFromCommand(context);
    }

    [Command(
        "pspeed",
        registerRaw: true,
        helpText: "Toggle the standalone live-speed dynamic-text demo.")]
    public void ToggleDynamicTextDemoAlias(ICommandContext context)
    {
        ToggleDynamicTextDemoFromCommand(context);
    }

    [Command(
        "pspeed_layout",
        registerRaw: true,
        helpText: "Inspect or live-tune the speed panel: pspeed_layout [x y scale|reload].")]
    public void ConfigureDynamicTextDemoLayout(ICommandContext context)
    {
        var player = context.Sender;
        if (player?.IsValid != true)
        {
            context.Reply("[DynamicInfo] This command must be run by an in-game player.");
            return;
        }

        if (context.Args.Length == 1 &&
            context.Args[0].Equals("reload", StringComparison.OrdinalIgnoreCase))
        {
            InitializeDynamicTextDemoConfiguration();
            ApplyDynamicTextDemoRuntimeLayout(player.Slot);
            ReplyDynamicTextDemoLayout(context, DynamicTextDemoRuntimeConfig, "reloaded");
            return;
        }

        if (context.Args.Length == 0)
        {
            var current = dynamicTextDemoSessions.TryGetValue(player.Slot, out var currentSession)
                ? currentSession.Settings
                : DynamicTextDemoRuntimeConfig;
            ReplyDynamicTextDemoLayout(context, current, "current");
            return;
        }

        if (context.Args.Length != 3 ||
            !TryParseInvariantFloat(context.Args[0], out var x) ||
            !TryParseInvariantFloat(context.Args[1], out var y) ||
            !TryParseInvariantFloat(context.Args[2], out var scale) ||
            scale <= 0f)
        {
            context.Reply("[DynamicInfo] Usage: pspeed_layout <x> <y> <scale> | pspeed_layout reload");
            return;
        }

        var existing = DynamicTextDemoRuntimeConfig;
        dynamicTextDemoConfig = DynamicTextDemoConfig.Normalize(new DynamicTextDemoConfig
        {
            X = x,
            Y = y,
            Scale = scale,
            UpdateIntervalMs = existing.UpdateIntervalMs,
            MaximumDisplayValue = existing.MaximumDisplayValue
        });
        ApplyDynamicTextDemoRuntimeLayout(player.Slot);
        ReplyDynamicTextDemoLayout(
            context,
            DynamicTextDemoRuntimeConfig,
            "applied for this runtime; edit dynamic_text_demo.json to persist");
    }

    private void InitializeDynamicTextDemoConfiguration()
    {
        var configPath = Path.Combine(
            Core.PluginPath,
            DynamicTextDemoConfigFileName);
        try
        {
            if (!File.Exists(configPath))
            {
                dynamicTextDemoConfig = DynamicTextDemoConfig.Normalize(null);
                Logger.LogWarning(
                    "Dynamic info config not found at {Path}; using defaults.",
                    configPath);
                return;
            }

            var options = new JsonSerializerOptions
            {
                AllowTrailingCommas = true,
                PropertyNameCaseInsensitive = true,
                ReadCommentHandling = JsonCommentHandling.Skip
            };
            var configured = JsonSerializer.Deserialize<DynamicTextDemoConfig>(
                File.ReadAllText(configPath),
                options);
            dynamicTextDemoConfig = DynamicTextDemoConfig.Normalize(configured);
            Logger.LogInformation(
                "Dynamic info config loaded from {Path}: x={X:F3}, y={Y:F3}, scale={Scale:F3}, interval={Interval}ms.",
                configPath,
                dynamicTextDemoConfig.X,
                dynamicTextDemoConfig.Y,
                dynamicTextDemoConfig.Scale,
                dynamicTextDemoConfig.UpdateIntervalMs);
        }
        catch (Exception ex)
        {
            dynamicTextDemoConfig = DynamicTextDemoConfig.Normalize(null);
            Logger.LogWarning(
                ex,
                "Failed to load dynamic info config from {Path}; using defaults.",
                configPath);
        }
    }

    private void ApplyDynamicTextDemoRuntimeLayout(int playerSlot)
    {
        if (!dynamicTextDemoSessions.TryGetValue(playerSlot, out var session) ||
            !session.Particle.IsValidEntity)
        {
            return;
        }

        session.Settings = DynamicTextDemoRuntimeConfig.Copy();
        ApplyDynamicTextDemoPlacement(
            session.Particle,
            CreateDynamicTextDemoLayout(
                session.Settings,
                session.LastDisplayedValue));
    }

    private static void ReplyDynamicTextDemoLayout(
        ICommandContext context,
        DynamicTextDemoConfig settings,
        string state)
    {
        context.Reply(
            FormattableString.Invariant(
                $"[DynamicInfo] Layout {state}: x={settings.X:F3}, y={settings.Y:F3}, scale={settings.Scale:F3}, interval={settings.UpdateIntervalMs}ms."));
    }

    private static bool TryParseInvariantFloat(string value, out float result)
    {
        return float.TryParse(
            value,
            NumberStyles.Float,
            CultureInfo.InvariantCulture,
            out result) && float.IsFinite(result);
    }

    private void ToggleDynamicTextDemoFromCommand(ICommandContext context)
    {
        var player = context.Sender;
        if (player?.IsValid != true)
        {
            context.Reply("[DynamicInfo] This command must be run by an in-game player.");
            return;
        }

        if (dynamicTextDemoChatToggleAtMs.TryGetValue(player.Slot, out var lastChatToggleAt) &&
            Environment.TickCount64 - lastChatToggleAt < 750)
        {
            return;
        }

        ToggleDynamicTextDemo(player, message => context.Reply(message), "command");
    }

    private static bool IsDynamicTextDemoChatAlias(string command)
    {
        return command is "!pspeed" or ".pspeed" or "pspeed" or
            "!swift_particle_dynamic_text_demo" or ".swift_particle_dynamic_text_demo";
    }

    private HookResult ToggleDynamicTextDemoFromChat(
        int playerId,
        string text,
        bool teamOnly)
    {
        var player = Core.PlayerManager.GetPlayer(playerId);
        if (player?.IsValid != true)
            return HookResult.Handled;

        Logger.LogInformation(
            "Dynamic-text demo chat alias received from slot {Slot}: {Text} teamOnly={TeamOnly}",
            playerId,
            text,
            teamOnly);

        ToggleDynamicTextDemo(player, message => player.SendChat(message), "chat");
        dynamicTextDemoChatToggleAtMs[player.Slot] = Environment.TickCount64;
        return HookResult.Stop;
    }

    private void ToggleDynamicTextDemo(
        IPlayer player,
        Action<string> reply,
        string source)
    {
        if (dynamicTextDemoSessions.ContainsKey(player.Slot))
        {
            CloseDynamicTextDemo(player.Slot, notify: false, reason: $"toggle:{source}");
            reply("[DynamicInfo] Closed.");
            return;
        }

        if (!player.IsAlive || player.PlayerPawn is null)
        {
            reply("[DynamicInfo] You must be alive to open the panel.");
            return;
        }

        if (!TryGetViewPose(player, out var eye, out _))
        {
            reply("[DynamicInfo] Could not read player view pose.");
            return;
        }

        CParticleSystem? createdParticle = null;
        try
        {
            var settings = DynamicTextDemoRuntimeConfig.Copy();
            var initialValue = ReadDynamicTextDemoSpeed(
                player,
                settings.MaximumDisplayValue);
            createdParticle = SpawnDynamicTextDemoParticle(
                player.Slot,
                eye,
                CreateDynamicTextDemoLayout(settings, initialValue));
            var session = new DynamicTextDemoSession(
                player.Slot,
                createdParticle,
                settings)
            {
                LastDisplayedValue = initialValue,
                LastSampleAtMs = Environment.TickCount64,
                LastButtons = player.PressedButtons
            };
            dynamicTextDemoSessions[player.Slot] = session;
            ApplyDynamicTextDemoTransmit(session);

            Logger.LogInformation(
                "DYNAMIC_TEXT_DEMO_OPEN slot={Slot} source={Source} initialSpeed={Speed}",
                player.Slot,
                source,
                initialValue);
            reply("[DynamicInfo] Live speed opened. Use !pspeed again, R, or Esc to close.");
        }
        catch (Exception ex)
        {
            Logger.LogError(
                ex,
                "Failed to open dynamic-text demo for slot {Slot}.",
                player.Slot);
            if (!dynamicTextDemoSessions.ContainsKey(player.Slot))
            {
                BeginParticleRemoval(
                    createdParticle,
                    "dynamic-text-demo-open-error");
            }
            CloseDynamicTextDemo(player.Slot, notify: false, reason: "open-error");
            reply("[DynamicInfo] Failed to create the information panel.");
        }
    }

    private void PrecacheDynamicTextDemo(
        IOnPrecacheResourceEvent @event,
        ref int resourceCount)
    {
        @event.AddItem(DynamicTextDemoRootParticle);
        resourceCount++;

        for (var slot = 1; slot <= 4; slot++)
        {
            for (var digit = 0; digit <= 9; digit++)
            {
                @event.AddItem(
                    $"particles/swift_particle_menu/dynamic_text_demo_slot_{slot}_digit_{digit}.vpcf");
                resourceCount++;
            }
        }
    }

    private CParticleSystem SpawnDynamicTextDemoParticle(
        int playerSlot,
        Vector position,
        DynamicTextDemoLayout layout)
    {
        using var kv = new CEntityKeyValues();
        kv.SetString("effect_name", DynamicTextDemoRootParticle);
        kv.SetBool("start_active", false);
        kv.SetInt32("flag_as_weather", 0);
        kv.SetVector("origin", position);

        var particle = Core.EntitySystem.CreateEntityByDesignerName<CParticleSystem>(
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
            {
                particle.SetTransmitState(player.Slot == playerSlot, player.Slot);
            }
        }

        ApplyDynamicTextDemoLayout(particle, layout);
        StartParticleSystem(particle);

        Logger.LogInformation(
            "Spawned standalone dynamic-text particle {Index} for slot {Slot} at {Position}.",
            particle.Index,
            playerSlot,
            position);
        return particle;
    }

    private static void ApplyDynamicTextDemoLayout(
        CParticleSystem particle,
        DynamicTextDemoLayout layout)
    {
        if (!particle.IsValidEntity)
            return;

        // CP16.xyz select thousands/hundreds/tens. CP33.z selects ones while
        // CP33.xy remain the independent demo overlay origin. A leading blank
        // is encoded as 10, which intentionally matches no 0..9 child.
        particle.ServerControlPointAssignments[0] = 16;
        particle.ServerControlPoints[0] = new Vector(
            layout.Thousands,
            layout.Hundreds,
            layout.Tens);

        particle.ServerControlPointAssignments[1] = 17;
        particle.ServerControlPoints[1] = new Vector(1000000000f, 1f, 0f);

        particle.ServerControlPointAssignments[2] = 33;
        particle.ServerControlPoints[2] = new Vector(layout.X, layout.Y, layout.Ones);

        particle.ServerControlPointAssignments[3] = 34;
        particle.ServerControlPoints[3] = new Vector(layout.Scale, 0f, 0f);

        particle.ServerControlPointAssignmentsUpdated();
        particle.ServerControlPointsUpdated();
    }

    private static void ApplyDynamicTextDemoValue(
        CParticleSystem particle,
        DynamicTextDemoLayout layout)
    {
        if (!particle.IsValidEntity)
            return;

        particle.ServerControlPoints[0] = new Vector(
            layout.Thousands,
            layout.Hundreds,
            layout.Tens);
        particle.ServerControlPoints[2] = new Vector(
            layout.X,
            layout.Y,
            layout.Ones);
        particle.ServerControlPointsUpdated();
    }

    private static void ApplyDynamicTextDemoPlacement(
        CParticleSystem particle,
        DynamicTextDemoLayout layout)
    {
        if (!particle.IsValidEntity)
            return;

        particle.ServerControlPoints[2] = new Vector(
            layout.X,
            layout.Y,
            layout.Ones);
        particle.ServerControlPoints[3] = new Vector(
            layout.Scale,
            0f,
            0f);
        particle.ServerControlPointsUpdated();
    }

    private void TickDynamicTextDemos()
    {
        if (dynamicTextDemoSessions.Count == 0)
            return;

        foreach (var (slot, session) in dynamicTextDemoSessions.ToArray())
        {
            try
            {
                TickDynamicTextDemo(slot, session);
            }
            catch (Exception ex)
            {
                Logger.LogWarning(
                    ex,
                    "Dynamic-text demo tick failed for slot {Slot}; closing session.",
                    slot);
                CloseDynamicTextDemo(slot, notify: false, reason: "tick-error");
            }
        }
    }

    private void TickDynamicTextDemo(int slot, DynamicTextDemoSession session)
    {
        var player = Core.PlayerManager.GetPlayer(slot);
        if (player?.IsValid != true ||
            !player.IsAlive ||
            player.PlayerPawn is null ||
            !session.Particle.IsValidEntity)
        {
            CloseDynamicTextDemo(slot, notify: false, reason: "invalid-player-or-particle");
            return;
        }

        var now = Environment.TickCount64;
        if (now - session.LastSampleAtMs >= session.Settings.UpdateIntervalMs)
        {
            session.LastSampleAtMs = now;
            var nextValue = ReadDynamicTextDemoSpeed(
                player,
                session.Settings.MaximumDisplayValue);
            if (nextValue != session.LastDisplayedValue)
            {
                ApplyDynamicTextDemoValue(
                    session.Particle,
                    CreateDynamicTextDemoLayout(session.Settings, nextValue));
                session.LastDisplayedValue = nextValue;
            }
        }

        if (now - session.LastTransmitRefreshAtMs >= DynamicTextDemoTransmitRefreshIntervalMs)
        {
            ApplyDynamicTextDemoTransmit(session);
        }

        var buttons = player.PressedButtons;
        var pressed = buttons & ~session.LastButtons;
        session.LastButtons = buttons;
        if (HasButton(pressed, GameButtonFlags.R) ||
            HasButton(pressed, GameButtonFlags.Esc))
        {
            CloseDynamicTextDemo(slot, notify: true, reason: "button");
        }
    }

    private bool HandleDynamicTextDemoKey(IOnClientKeyStateChangedEvent @event)
    {
        if (!@event.Pressed ||
            !dynamicTextDemoSessions.ContainsKey(@event.PlayerId) ||
            (@event.Key != KeyKind.R && @event.Key != KeyKind.Esc))
        {
            return false;
        }

        CloseDynamicTextDemo(
            @event.PlayerId,
            notify: true,
            reason: $"key:{@event.Key}");
        return true;
    }

    private void ApplyDynamicTextDemoTransmit(DynamicTextDemoSession session)
    {
        foreach (var player in Core.PlayerManager.GetAllPlayers())
        {
            if (player?.IsValid != true)
                continue;

            session.Particle.SetTransmitState(
                player.Slot == session.Slot,
                player.Slot);
        }

        session.LastTransmitRefreshAtMs = Environment.TickCount64;
    }

    private void CloseAllDynamicTextDemos(string reason)
    {
        foreach (var slot in dynamicTextDemoSessions.Keys.ToArray())
        {
            CloseDynamicTextDemo(slot, notify: false, reason);
        }
    }

    private void CloseDynamicTextDemo(int slot, bool notify, string reason)
    {
        if (!dynamicTextDemoSessions.Remove(slot, out var session))
            return;

        dynamicTextDemoChatToggleAtMs.Remove(slot);
        Logger.LogInformation(
            "DYNAMIC_TEXT_DEMO_CLOSE slot={Slot} reason={Reason}; sending CP17 kill before entity cleanup.",
            slot,
            reason);
        BeginParticleRemoval(
            session.Particle,
            $"dynamic-text-demo-close:{reason}");

        if (!notify)
            return;

        var player = Core.PlayerManager.GetPlayer(slot);
        if (player?.IsValid == true)
        {
            player.SendChat($"[DynamicInfo] Closed ({reason}).");
        }
    }

    private static int ReadDynamicTextDemoSpeed(
        IPlayer player,
        int maximumDisplayValue)
    {
        var pawn = player.PlayerPawn;
        if (pawn?.IsValid != true)
            return 0;

        var velocity = pawn.AbsVelocity;
        if (!float.IsFinite(velocity.X) ||
            !float.IsFinite(velocity.Y))
        {
            return 0;
        }

        var horizontalSpeed = MathF.Sqrt(
            (velocity.X * velocity.X) +
            (velocity.Y * velocity.Y));
        if (!float.IsFinite(horizontalSpeed))
            return 0;

        return Math.Clamp(
            (int)MathF.Round(horizontalSpeed, MidpointRounding.AwayFromZero),
            0,
            maximumDisplayValue);
    }

    private static DynamicTextDemoLayout CreateDynamicTextDemoLayout(
        DynamicTextDemoConfig settings,
        int value)
    {
        value = Math.Clamp(value, 0, settings.MaximumDisplayValue);
        return new DynamicTextDemoLayout(
            settings.X,
            settings.Y,
            settings.Scale,
            value >= 1000 ? value / 1000 : 10,
            value >= 100 ? (value / 100) % 10 : 10,
            value >= 10 ? (value / 10) % 10 : 10,
            value % 10);
    }

    private sealed class DynamicTextDemoSession(
        int slot,
        CParticleSystem particle,
        DynamicTextDemoConfig settings)
    {
        public int Slot { get; } = slot;
        public CParticleSystem Particle { get; } = particle;
        public DynamicTextDemoConfig Settings { get; set; } = settings;
        public int LastDisplayedValue { get; set; } = -1;
        public long LastSampleAtMs { get; set; }
        public long LastTransmitRefreshAtMs { get; set; }
        public GameButtonFlags LastButtons { get; set; }
    }

    private sealed record DynamicTextDemoLayout(
        float X,
        float Y,
        float Scale,
        int Thousands,
        int Hundreds,
        int Tens,
        int Ones);
}
