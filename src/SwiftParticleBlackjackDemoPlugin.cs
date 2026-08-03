using Microsoft.Extensions.Logging;
using SwiftlyS2.Shared;
using SwiftlyS2.Shared.EntitySystem;
using SwiftlyS2.Shared.Events;
using SwiftlyS2.Shared.Misc;
using SwiftlyS2.Shared.Natives;
using SwiftlyS2.Shared.Players;
using SwiftlyS2.Shared.Plugins;
using SwiftlyS2.Shared.SchemaDefinitions;

namespace SwiftParticleBlackjackDemo;

[PluginMetadata(
    Id = "swift_particle_blackjack_demo",
    Version = "1.0.0",
    Name = "Swift Particle Blackjack Demo",
    Author = "SkinTools",
    Description = "Server-authoritative single-player blackjack rendered with Source 2 particles.",
    MinimumAPIVersion = "1.1.0"
)]
public sealed partial class SwiftParticleBlackjackDemoPlugin(ISwiftlyCore core) : BasePlugin(core)
{
    private const string CloseSound = "sounds/ui/buttonclickrelease.vsnd";
    private const long ParticleTransmitRefreshIntervalMs = 1000;

    private readonly HashSet<CHandle<CParticleSystem>> pendingParticleRemovals = [];
    private Guid? clientChatHookId;

    private ILogger<SwiftParticleBlackjackDemoPlugin> Logger =>
        Core.LoggerFactory.CreateLogger<SwiftParticleBlackjackDemoPlugin>();

    public override void Load(bool hotReload)
    {
        Core.Event.OnPrecacheResource += OnPrecacheResource;
        Core.Event.OnTick += OnTick;
        Core.Event.OnClientKeyStateChanged += OnClientKeyStateChanged;
        Core.Event.OnClientConnected += OnBlackjackClientConnected;
        Core.Event.OnClientDisconnected += OnBlackjackClientDisconnected;
        clientChatHookId = Core.Command.HookClientChat(OnClientChat);
        Logger.LogInformation(
            "SwiftParticleBlackjackDemo loaded. Commands: !bj, !blackjack.");
    }

    public override void Unload()
    {
        Core.Event.OnPrecacheResource -= OnPrecacheResource;
        Core.Event.OnTick -= OnTick;
        Core.Event.OnClientKeyStateChanged -= OnClientKeyStateChanged;
        Core.Event.OnClientConnected -= OnBlackjackClientConnected;
        Core.Event.OnClientDisconnected -= OnBlackjackClientDisconnected;

        if (clientChatHookId is { } hookId)
        {
            Core.Command.UnhookClientChat(hookId);
            clientChatHookId = null;
        }

        CloseAllBlackjackDemos("unload");
        FlushPendingParticleRemovals("unload");
    }

    private void OnPrecacheResource(IOnPrecacheResourceEvent @event)
    {
        var resourceCount = 0;
        AddBlackjackPrecacheResources(@event, ref resourceCount);
        Logger.LogInformation(
            "SwiftParticleBlackjackDemo added {Count} resources to the precache manifest.",
            resourceCount);
    }

    private void OnTick() => TickBlackjackDemos();

    private void OnClientKeyStateChanged(IOnClientKeyStateChangedEvent @event) =>
        TryHandleBlackjackKeyEvent(@event);

    private HookResult OnClientChat(int playerId, string text, bool teamOnly)
    {
        var command = FirstToken(text.Trim());
        return IsBlackjackChatAlias(command)
            ? ToggleBlackjackFromChat(playerId, text, teamOnly)
            : HookResult.Continue;
    }

    private CParticleSystem SpawnMenuParticle(
        int playerSlot,
        string effectName,
        Vector position,
        QAngle angles,
        bool startActive,
        HudParticleLayout? hudLayout)
    {
        using var kv = new CEntityKeyValues();
        kv.SetString("effect_name", effectName);
        var spawnActive = startActive && hudLayout is null;
        kv.SetBool("start_active", spawnActive);
        kv.SetInt32("flag_as_weather", 0);
        kv.SetVector("origin", position);

        var particle = Core.EntitySystem.CreateEntityByDesignerName<CParticleSystem>(
            "info_particle_system")
            ?? throw new InvalidOperationException(
                "CreateEntityByDesignerName(info_particle_system) returned null.");
        particle.DispatchSpawn(kv);

        if (hudLayout is null)
            particle.Teleport(position, angles, Vector.Zero);

        particle.NoSave = true;
        particle.NoFreeze = true;
        particle.NoRamp = true;
        particle.Active = spawnActive;
        particle.NoSaveUpdated();
        particle.NoFreezeUpdated();
        particle.NoRampUpdated();
        particle.ActiveUpdated();

        foreach (var player in Core.PlayerManager.GetAllPlayers())
        {
            if (player?.IsValid == true)
                particle.SetTransmitState(player.Slot == playerSlot, player.Slot);
        }

        if (hudLayout is not null)
            ApplyHudLayout(particle, hudLayout);

        if (startActive && !spawnActive)
            StartParticleSystem(particle);

        return particle;
    }

    private static void ApplyHudLayout(
        CParticleSystem particle,
        HudParticleLayout layout)
    {
        if (!particle.IsValidEntity)
            return;

        particle.ServerControlPointAssignments[0] = 16;
        particle.ServerControlPoints[0] = layout.Color;
        particle.ServerControlPointAssignments[1] = 17;
        particle.ServerControlPoints[1] = new Vector(1000000000f, 1f, layout.Page + 1f);
        particle.ServerControlPointAssignments[2] = 33;
        particle.ServerControlPoints[2] = new Vector(layout.X, layout.Y, layout.CursorX);
        particle.ServerControlPointAssignments[3] = 34;
        particle.ServerControlPoints[3] = new Vector(
            layout.Scale,
            layout.Frame ?? 0f,
            layout.CursorY);
        particle.ServerControlPointAssignmentsUpdated();
        particle.ServerControlPointsUpdated();
    }

    private static void StartParticleSystem(CParticleSystem particle)
    {
        if (!particle.IsValidEntity)
            return;

        particle.AcceptInput<string>("Start", null);
        particle.Active = true;
        particle.ActiveUpdated();
    }

    private void BeginParticleRemoval(
        CParticleSystem? particle,
        string reason,
        bool requireKillControlPoint = true)
    {
        if (particle?.IsValidEntity != true)
            return;

        var cp17Slot = -1;
        for (var index = 0; index < 4; index++)
        {
            if (particle.ServerControlPointAssignments[index] == 17)
            {
                cp17Slot = index;
                break;
            }
        }

        if (cp17Slot >= 0)
        {
            particle.ServerControlPoints[cp17Slot] = new Vector(-1f, 0f, 0f);
            particle.ServerControlPointsUpdated();
        }
        else if (requireKillControlPoint)
        {
            Logger.LogWarning(
                "Particle {Index} has no CP17 kill channel; using delayed cleanup; reason={Reason}.",
                particle.Index,
                reason);
        }

        var handle = Core.EntitySystem.GetRefEHandle(particle);
        pendingParticleRemovals.Add(handle);
        Core.Scheduler.DelayBySeconds(0.05f, () =>
        {
            if (handle.IsValid && handle.Value?.IsValidEntity == true)
            {
                handle.Value.AcceptInput<string>("StopPlayEndCap", string.Empty);
                handle.Value.Active = false;
                handle.Value.ActiveUpdated();
            }
        });
        Core.Scheduler.DelayBySeconds(0.35f, () =>
        {
            if (handle.IsValid)
                DespawnEntity(handle.Value, reason);
            pendingParticleRemovals.Remove(handle);
        });
    }

    private void FlushPendingParticleRemovals(string reason)
    {
        var handles = pendingParticleRemovals.ToArray();
        pendingParticleRemovals.Clear();
        foreach (var handle in handles)
        {
            if (handle.IsValid)
                DespawnEntity(handle.Value, $"pending-particle-flush:{reason}");
        }
    }

    private void DespawnEntity(CEntityInstance? entity, string reason)
    {
        if (entity?.IsValidEntity != true)
            return;

        try
        {
            if (entity is CParticleSystem particle)
            {
                particle.AcceptInput<string>("DestroyImmediately", string.Empty);
                particle.Active = false;
                particle.ActiveUpdated();
            }

            if (entity.IsValidEntity)
                entity.Despawn();
        }
        catch (Exception ex)
        {
            Logger.LogWarning(
                ex,
                "Failed to remove particle entity {Index}; reason={Reason}.",
                entity.Index,
                reason);
        }
    }

    private static bool TryGetViewPose(
        IPlayer player,
        out Vector eye,
        out QAngle viewAngles)
    {
        eye = Vector.Zero;
        viewAngles = new QAngle(0f, 0f, 0f);
        try
        {
            var pawn = player.RequiredPlayerPawn;
            if (pawn.EyePosition is not { } eyePosition)
                return false;

            eye = eyePosition;
            viewAngles = pawn.EyeAngles;
            return true;
        }
        catch
        {
            return false;
        }
    }

    private static float NormalizeAngleDelta(float degrees)
    {
        degrees %= 360f;
        if (degrees > 180f)
            degrees -= 360f;
        else if (degrees < -180f)
            degrees += 360f;
        return degrees;
    }

    private void PlayMenuSound(IPlayer player, string soundPath)
    {
        try
        {
            player.ExecuteCommand($"play {soundPath}");
        }
        catch (Exception ex)
        {
            Logger.LogDebug(
                ex,
                "Failed to play sound {SoundPath} for slot {Slot}.",
                soundPath,
                player.Slot);
        }
    }

    private static string FirstToken(string commandLine) =>
        commandLine
            .Split(
                ' ',
                StringSplitOptions.RemoveEmptyEntries |
                StringSplitOptions.TrimEntries)
            .FirstOrDefault()?
            .ToLowerInvariant() ?? string.Empty;

    private sealed record HudParticleLayout(
        float X,
        float Y,
        float Scale,
        Vector Color,
        int? Frame = null,
        float CursorX = 0f,
        float CursorY = 0f,
        int Page = 0);
}
