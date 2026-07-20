using System.Globalization;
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

namespace SwiftParticleMenuDemo;

public sealed partial class SwiftParticleMenuDemoPlugin
{
    private const string ParticleAtlasPocRootParticle =
        "particles/swift_particle_menu/particle_ui_atlas_poc_root.vpcf";
    private const string ParticleAtlasPocConfigFileName =
        "particle_atlas_poc.json";
    private const long ParticleAtlasPocStepIntervalMs = 750;
    private const long ParticleAtlasPocTransmitRefreshIntervalMs = 1000;
    private const int ParticleAtlasBlankSequence = 10;

    private readonly Dictionary<int, ParticleAtlasPocSession> particleAtlasPocSessions = [];
    private readonly Dictionary<int, long> particleAtlasPocChatToggleAtMs = [];
    private volatile ParticleAtlasPocConfig particleAtlasPocConfig =
        ParticleAtlasPocConfig.Normalize(null);

    private ParticleAtlasPocConfig ParticleAtlasPocRuntimeConfig =>
        particleAtlasPocConfig;

    [Command(
        "swift_particle_atlas_poc",
        registerRaw: true,
        helpText: "Toggle the runtime particle sequence-atlas proof of concept.")]
    public void ToggleParticleAtlasPocCommand(ICommandContext context)
    {
        ToggleParticleAtlasPocFromCommand(context);
    }

    [Command(
        "patlas",
        registerRaw: true,
        helpText: "Toggle the runtime particle sequence-atlas proof of concept.")]
    public void ToggleParticleAtlasPocAlias(ICommandContext context)
    {
        ToggleParticleAtlasPocFromCommand(context);
    }

    [Command(
        "patlas_layout",
        registerRaw: true,
        helpText: "Inspect or live-tune the atlas panel: patlas_layout [x y scale|reload].")]
    public void ConfigureParticleAtlasPocLayout(ICommandContext context)
    {
        var player = context.Sender;
        if (player?.IsValid != true)
        {
            context.Reply("[ParticleAtlasPoC] This command must be run by an in-game player.");
            return;
        }

        if (context.Args.Length == 1 &&
            context.Args[0].Equals("reload", StringComparison.OrdinalIgnoreCase))
        {
            InitializeParticleAtlasPocConfiguration();
            ApplyParticleAtlasPocRuntimeLayout(player.Slot);
            ReplyParticleAtlasPocLayout(
                context,
                ParticleAtlasPocRuntimeConfig,
                "reloaded");
            return;
        }

        if (context.Args.Length == 0)
        {
            var current = particleAtlasPocSessions.TryGetValue(
                player.Slot,
                out var currentSession)
                ? currentSession.Settings
                : ParticleAtlasPocRuntimeConfig;
            ReplyParticleAtlasPocLayout(context, current, "current");
            return;
        }

        if (context.Args.Length != 3 ||
            !TryParseParticleAtlasPocFloat(context.Args[0], out var x) ||
            !TryParseParticleAtlasPocFloat(context.Args[1], out var y) ||
            !TryParseParticleAtlasPocFloat(context.Args[2], out var scale) ||
            scale <= 0f)
        {
            context.Reply(
                "[ParticleAtlasPoC] Usage: patlas_layout <x> <y> <scale> | " +
                "patlas_layout reload");
            return;
        }

        particleAtlasPocConfig = ParticleAtlasPocConfig.Normalize(
            new ParticleAtlasPocConfig
            {
                X = x,
                Y = y,
                Scale = scale
            });
        ApplyParticleAtlasPocRuntimeLayout(player.Slot);
        ReplyParticleAtlasPocLayout(
            context,
            ParticleAtlasPocRuntimeConfig,
            "applied for this runtime; edit particle_atlas_poc.json to persist");
    }

    private void InitializeParticleAtlasPocConfiguration()
    {
        var configPath = Path.Combine(
            Core.PluginPath,
            ParticleAtlasPocConfigFileName);
        try
        {
            if (!File.Exists(configPath))
            {
                particleAtlasPocConfig = ParticleAtlasPocConfig.Normalize(null);
                Logger.LogWarning(
                    "Particle atlas PoC config not found at {Path}; using centered defaults.",
                    configPath);
                return;
            }

            var options = new JsonSerializerOptions
            {
                AllowTrailingCommas = true,
                PropertyNameCaseInsensitive = true,
                ReadCommentHandling = JsonCommentHandling.Skip
            };
            var configured = JsonSerializer.Deserialize<ParticleAtlasPocConfig>(
                File.ReadAllText(configPath),
                options);
            particleAtlasPocConfig = ParticleAtlasPocConfig.Normalize(configured);
            Logger.LogInformation(
                "Particle atlas PoC config loaded from {Path}: " +
                "x={X:F3}, y={Y:F3}, scale={Scale:F3}.",
                configPath,
                particleAtlasPocConfig.X,
                particleAtlasPocConfig.Y,
                particleAtlasPocConfig.Scale);
        }
        catch (Exception ex)
        {
            particleAtlasPocConfig = ParticleAtlasPocConfig.Normalize(null);
            Logger.LogWarning(
                ex,
                "Failed to load particle atlas PoC config from {Path}; " +
                "using centered defaults.",
                configPath);
        }
    }

    private void ApplyParticleAtlasPocRuntimeLayout(int playerSlot)
    {
        if (!particleAtlasPocSessions.TryGetValue(playerSlot, out var session) ||
            !session.Particle.IsValidEntity)
        {
            return;
        }

        session.Settings = ParticleAtlasPocRuntimeConfig.Copy();
        ApplyParticleAtlasPocLayout(
            session.Particle,
            CreateParticleAtlasPocLayout(session.Settings, session.Step));
    }

    private static void ReplyParticleAtlasPocLayout(
        ICommandContext context,
        ParticleAtlasPocConfig settings,
        string status)
    {
        context.Reply(
            string.Create(
                CultureInfo.InvariantCulture,
                $"[ParticleAtlasPoC] Layout {status}: " +
                $"x={settings.X:F3}, y={settings.Y:F3}, scale={settings.Scale:F3}."));
    }

    private static bool TryParseParticleAtlasPocFloat(
        string value,
        out float result)
    {
        return float.TryParse(
            value,
            NumberStyles.Float,
            CultureInfo.InvariantCulture,
            out result) && float.IsFinite(result);
    }

    private void ToggleParticleAtlasPocFromCommand(ICommandContext context)
    {
        var player = context.Sender;
        if (player?.IsValid != true)
        {
            context.Reply("[ParticleAtlasPoC] This command must be run by an in-game player.");
            return;
        }

        if (particleAtlasPocChatToggleAtMs.TryGetValue(player.Slot, out var lastChatToggleAt) &&
            Environment.TickCount64 - lastChatToggleAt < 750)
        {
            return;
        }

        ToggleParticleAtlasPoc(player, message => context.Reply(message), "command");
    }

    private static bool IsParticleAtlasPocChatAlias(string command)
    {
        return command is "!patlas" or ".patlas" or "patlas" or
            "!swift_particle_atlas_poc" or ".swift_particle_atlas_poc";
    }

    private HookResult ToggleParticleAtlasPocFromChat(
        int playerId,
        string text,
        bool teamOnly)
    {
        var player = Core.PlayerManager.GetPlayer(playerId);
        if (player?.IsValid != true)
            return HookResult.Handled;

        Logger.LogInformation(
            "Particle atlas PoC chat alias received from slot {Slot}: {Text} teamOnly={TeamOnly}",
            playerId,
            text,
            teamOnly);

        ToggleParticleAtlasPoc(player, message => player.SendChat(message), "chat");
        particleAtlasPocChatToggleAtMs[player.Slot] = Environment.TickCount64;
        return HookResult.Stop;
    }

    private void ToggleParticleAtlasPoc(
        IPlayer player,
        Action<string> reply,
        string source)
    {
        if (particleAtlasPocSessions.ContainsKey(player.Slot))
        {
            CloseParticleAtlasPoc(player.Slot, notify: false, reason: $"toggle:{source}");
            reply("[ParticleAtlasPoC] Closed.");
            return;
        }

        if (!player.IsAlive || player.PlayerPawn is null)
        {
            reply("[ParticleAtlasPoC] You must be alive to open the panel.");
            return;
        }

        if (!TryGetViewPose(player, out var eye, out _))
        {
            reply("[ParticleAtlasPoC] Could not read player view pose.");
            return;
        }

        CParticleSystem? createdParticle = null;
        try
        {
            const int initialStep = 0;
            var settings = ParticleAtlasPocRuntimeConfig.Copy();
            var initialLayout = CreateParticleAtlasPocLayout(
                settings,
                initialStep);
            createdParticle = SpawnParticleAtlasPocParticle(
                player.Slot,
                eye,
                initialLayout);
            var session = new ParticleAtlasPocSession(
                player.Slot,
                createdParticle,
                settings)
            {
                Step = initialStep,
                LastStepAtMs = Environment.TickCount64,
                LastButtons = player.PressedButtons
            };
            particleAtlasPocSessions[player.Slot] = session;
            ApplyParticleAtlasPocTransmit(session);

            Logger.LogInformation(
                "PARTICLE_ATLAS_POC_OPEN slot={Slot} source={Source} entity={Entity} " +
                "x={X:F3} y={Y:F3} scale={Scale:F3}",
                player.Slot,
                source,
                createdParticle.Index,
                settings.X,
                settings.Y,
                settings.Scale);
            reply(
                "[ParticleAtlasPoC] Opened. Digits must cycle without respawning; " +
                "a blank step follows 9012. Use !patlas again, R, or Esc to close.");
        }
        catch (Exception ex)
        {
            Logger.LogError(
                ex,
                "Failed to open particle atlas PoC for slot {Slot}.",
                player.Slot);
            if (!particleAtlasPocSessions.ContainsKey(player.Slot))
            {
                BeginParticleRemoval(
                    createdParticle,
                    "particle-atlas-poc-open-error");
            }

            CloseParticleAtlasPoc(
                player.Slot,
                notify: false,
                reason: "open-error");
            reply("[ParticleAtlasPoC] Failed to create the atlas panel.");
        }
    }

    private void PrecacheParticleAtlasPoc(
        IOnPrecacheResourceEvent @event,
        ref int resourceCount)
    {
        @event.AddItem(ParticleAtlasPocRootParticle);
        resourceCount++;

        for (var slot = 1; slot <= 4; slot++)
        {
            @event.AddItem(
                $"particles/swift_particle_menu/particle_ui_atlas_poc_slot_{slot}.vpcf");
            resourceCount++;
        }
    }

    private CParticleSystem SpawnParticleAtlasPocParticle(
        int playerSlot,
        Vector position,
        ParticleAtlasPocLayout layout)
    {
        using var kv = new CEntityKeyValues();
        kv.SetString("effect_name", ParticleAtlasPocRootParticle);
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
                particle.SetTransmitState(
                    player.Slot == playerSlot,
                    player.Slot);
            }
        }

        ApplyParticleAtlasPocLayout(particle, layout);
        StartParticleSystem(particle);

        Logger.LogInformation(
            "Spawned particle atlas PoC entity {Index} for slot {Slot} at {Position}.",
            particle.Index,
            playerSlot,
            position);
        return particle;
    }

    private static void ApplyParticleAtlasPocLayout(
        CParticleSystem particle,
        ParticleAtlasPocLayout layout)
    {
        if (!particle.IsValidEntity)
            return;

        // One shared VTEX contains sequences 0..9 plus blank sequence 10.
        // Four child particles continuously copy these CP components into
        // PARTICLE_ATTRIBUTE_SEQUENCE_NUMBER (attribute 9).
        particle.ServerControlPointAssignments[0] = 16;
        particle.ServerControlPoints[0] = new Vector(
            layout.Slot1,
            layout.Slot2,
            layout.Slot3);

        particle.ServerControlPointAssignments[1] = 17;
        particle.ServerControlPoints[1] = new Vector(1000000000f, 1f, 0f);

        particle.ServerControlPointAssignments[2] = 33;
        particle.ServerControlPoints[2] = new Vector(
            layout.X,
            layout.Y,
            layout.Slot4);

        particle.ServerControlPointAssignments[3] = 34;
        particle.ServerControlPoints[3] = new Vector(layout.Scale, 0f, 0f);

        particle.ServerControlPointAssignmentsUpdated();
        particle.ServerControlPointsUpdated();
    }

    private static void ApplyParticleAtlasPocSequences(
        CParticleSystem particle,
        ParticleAtlasPocLayout layout)
    {
        if (!particle.IsValidEntity)
            return;

        particle.ServerControlPoints[0] = new Vector(
            layout.Slot1,
            layout.Slot2,
            layout.Slot3);
        particle.ServerControlPoints[2] = new Vector(
            layout.X,
            layout.Y,
            layout.Slot4);
        particle.ServerControlPointsUpdated();
    }

    private void TickParticleAtlasPocs()
    {
        if (particleAtlasPocSessions.Count == 0)
            return;

        foreach (var (slot, session) in particleAtlasPocSessions.ToArray())
        {
            try
            {
                TickParticleAtlasPoc(slot, session);
            }
            catch (Exception ex)
            {
                Logger.LogWarning(
                    ex,
                    "Particle atlas PoC tick failed for slot {Slot}; closing session.",
                    slot);
                CloseParticleAtlasPoc(
                    slot,
                    notify: false,
                    reason: "tick-error");
            }
        }
    }

    private void TickParticleAtlasPoc(
        int slot,
        ParticleAtlasPocSession session)
    {
        var player = Core.PlayerManager.GetPlayer(slot);
        if (player?.IsValid != true ||
            !player.IsAlive ||
            player.PlayerPawn is null ||
            !session.Particle.IsValidEntity)
        {
            CloseParticleAtlasPoc(
                slot,
                notify: false,
                reason: "invalid-player-or-particle");
            return;
        }

        var now = Environment.TickCount64;
        if (now - session.LastStepAtMs >= ParticleAtlasPocStepIntervalMs)
        {
            session.LastStepAtMs = now;
            session.Step = (session.Step + 1) % 11;
            ApplyParticleAtlasPocSequences(
                session.Particle,
                CreateParticleAtlasPocLayout(
                    session.Settings,
                    session.Step));
        }

        if (now - session.LastTransmitRefreshAtMs >=
            ParticleAtlasPocTransmitRefreshIntervalMs)
        {
            ApplyParticleAtlasPocTransmit(session);
        }

        var buttons = player.PressedButtons;
        var pressed = buttons & ~session.LastButtons;
        session.LastButtons = buttons;
        if (HasButton(pressed, GameButtonFlags.R) ||
            HasButton(pressed, GameButtonFlags.Esc))
        {
            CloseParticleAtlasPoc(slot, notify: true, reason: "button");
        }
    }

    private bool HandleParticleAtlasPocKey(
        IOnClientKeyStateChangedEvent @event)
    {
        if (!@event.Pressed ||
            !particleAtlasPocSessions.ContainsKey(@event.PlayerId) ||
            (@event.Key != KeyKind.R && @event.Key != KeyKind.Esc))
        {
            return false;
        }

        CloseParticleAtlasPoc(
            @event.PlayerId,
            notify: true,
            reason: $"key:{@event.Key}");
        return true;
    }

    private void ApplyParticleAtlasPocTransmit(
        ParticleAtlasPocSession session)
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

    private void CloseAllParticleAtlasPocs(string reason)
    {
        foreach (var slot in particleAtlasPocSessions.Keys.ToArray())
        {
            CloseParticleAtlasPoc(slot, notify: false, reason);
        }
    }

    private void CloseParticleAtlasPoc(
        int slot,
        bool notify,
        string reason)
    {
        if (!particleAtlasPocSessions.Remove(slot, out var session))
            return;

        particleAtlasPocChatToggleAtMs.Remove(slot);
        Logger.LogInformation(
            "PARTICLE_ATLAS_POC_CLOSE slot={Slot} reason={Reason}; " +
            "sending CP17 kill before entity cleanup.",
            slot,
            reason);
        BeginParticleRemoval(
            session.Particle,
            $"particle-atlas-poc-close:{reason}");

        if (!notify)
            return;

        var player = Core.PlayerManager.GetPlayer(slot);
        if (player?.IsValid == true)
        {
            player.SendChat($"[ParticleAtlasPoC] Closed ({reason}).");
        }
    }

    private static ParticleAtlasPocLayout CreateParticleAtlasPocLayout(
        ParticleAtlasPocConfig settings,
        int step)
    {
        if (step == ParticleAtlasBlankSequence)
        {
            return new ParticleAtlasPocLayout(
                settings.X,
                settings.Y,
                settings.Scale,
                ParticleAtlasBlankSequence,
                ParticleAtlasBlankSequence,
                ParticleAtlasBlankSequence,
                ParticleAtlasBlankSequence);
        }

        step = Math.Clamp(step, 0, 9);
        return new ParticleAtlasPocLayout(
            settings.X,
            settings.Y,
            settings.Scale,
            step,
            (step + 1) % 10,
            (step + 2) % 10,
            (step + 3) % 10);
    }

    private sealed class ParticleAtlasPocSession(
        int slot,
        CParticleSystem particle,
        ParticleAtlasPocConfig settings)
    {
        public int Slot { get; } = slot;
        public CParticleSystem Particle { get; } = particle;
        public ParticleAtlasPocConfig Settings { get; set; } = settings;
        public int Step { get; set; }
        public long LastStepAtMs { get; set; }
        public long LastTransmitRefreshAtMs { get; set; }
        public GameButtonFlags LastButtons { get; set; }
    }

    private sealed record ParticleAtlasPocLayout(
        float X,
        float Y,
        float Scale,
        int Slot1,
        int Slot2,
        int Slot3,
        int Slot4);
}
