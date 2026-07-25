using System.Globalization;
using Microsoft.Extensions.Logging;
using SwiftlyS2.Shared;
using SwiftlyS2.Shared.Commands;
using SwiftlyS2.Shared.EntitySystem;
using SwiftlyS2.Shared.Events;
using SwiftlyS2.Shared.GameEventDefinitions;
using SwiftlyS2.Shared.GameEvents;
using SwiftlyS2.Shared.Misc;
using SwiftlyS2.Shared.Natives;
using SwiftlyS2.Shared.Players;
using SwiftlyS2.Shared.SchemaDefinitions;

namespace SwiftParticleMenuDemo;

public sealed partial class SwiftParticleMenuDemoPlugin
{
    private const string ParticleTextManifestFileName =
        "particle_text_ui_manifest.json";
    private const string DefaultParticleTextResourceName =
        "particle_text_runtime";
    private const int ParticleTextControlPointSlotCount = 7;
    private const long ParticleTextMaintenanceIntervalMs = 50;

    private readonly Dictionary<int, ParticleTextPanelSession> particleTextDemoSessions = [];
    private readonly Dictionary<int, long> particleTextDemoChatToggleAtMs = [];
    private ParticleGlyphAtlas? particleTextAtlas;
    private ParticleTextLayout particleTextRuntimeLayout = new(0f, 0f, 0.45f);
    private long nextParticleTextMaintenanceAtMs;

    [GameEventHandler(HookMode.Pre)]
    public HookResult OnParticleTextRoundEnd(EventRoundEnd @event)
    {
        CloseAllParticleTextDemos("round-end");
        return HookResult.Continue;
    }

    [GameEventHandler(HookMode.Pre)]
    public HookResult OnParticleTextRoundPrestart(EventRoundPrestart @event)
    {
        CloseAllParticleTextDemos("round-prestart");
        return HookResult.Continue;
    }

    [Command(
        "swift_particle_text_demo",
        registerRaw: true,
        helpText: "Toggle the configurable multi-row particle information panel.")]
    public void ToggleParticleTextDemoCommand(ICommandContext context)
    {
        ToggleParticleTextDemoFromCommand(context);
    }

    [Command(
        "ptext",
        registerRaw: true,
        helpText: "Toggle the configurable multi-row particle information panel.")]
    public void ToggleParticleTextDemoAlias(ICommandContext context)
    {
        ToggleParticleTextDemoFromCommand(context);
    }

    [Command(
        "ptext_set",
        registerRaw: true,
        helpText: "Override one information row: ptext_set <rowId> <text>.")]
    public void SetParticleTextDemoCommand(ICommandContext context)
    {
        var player = context.Sender;
        if (player?.IsValid != true)
        {
            context.Reply("[ParticleText] This command must be run by an in-game player.");
            return;
        }

        if (context.Args.Length < 2)
        {
            context.Reply("[ParticleText] Usage: ptext_set <rowId> <text>");
            return;
        }

        if (!particleTextDemoSessions.TryGetValue(player.Slot, out var session))
        {
            context.Reply("[ParticleText] Open the panel with !ptext first.");
            return;
        }

        var rowId = context.Args[0];
        var row = ResolveParticleTextRow(session, rowId);
        if (row is null)
        {
            context.Reply(
                $"[ParticleText] Unknown row '{rowId}'. Available: " +
                string.Join(", ", session.Rows.Select(candidate => candidate.Definition.Id)));
            return;
        }

        var text = string.Join(" ", context.Args.Skip(1));
        row.ManualValue = text;
        var encoding = ApplyParticleTextRow(session, row, text);
        ReplyParticleTextEncoding(context, row.Definition.Id, text, encoding);
    }

    /// <summary>
    /// Pushes a value into an open information-panel row without enabling a
    /// manual override. Push rows retain it until the next push; Poll rows may
    /// replace it on their next configured provider sample.
    /// Call from the game thread.
    /// </summary>
    public bool TryPushParticleTextRowValue(
        int playerSlot,
        string rowId,
        string? text)
    {
        if (string.IsNullOrWhiteSpace(rowId) ||
            !particleTextDemoSessions.TryGetValue(playerSlot, out var session))
        {
            return false;
        }

        var row = ResolveParticleTextRow(session, rowId);
        if (row is null)
            return false;

        ApplyParticleTextRow(session, row, text ?? string.Empty);
        return true;
    }

    /// <summary>Opens the configured text panel for a player if it is not already open.</summary>
    public bool TryOpenParticleTextPanel(IPlayer player)
    {
        ArgumentNullException.ThrowIfNull(player);
        if (!player.IsValid)
            return false;

        if (particleTextDemoSessions.ContainsKey(player.Slot))
            return true;

        ToggleParticleTextDemo(player, _ => { }, "api");
        return particleTextDemoSessions.ContainsKey(player.Slot);
    }

    /// <summary>Closes a player's configured text panel, if present.</summary>
    public bool TryCloseParticleTextPanel(int playerSlot)
    {
        if (!particleTextDemoSessions.ContainsKey(playerSlot))
            return false;

        CloseParticleTextDemo(playerSlot, notify: false, reason: "api");
        return true;
    }

    /// <summary>
    /// Sets a manual row value. Use <see cref="TryPushParticleTextRowValue"/>
    /// when a Push row should remain owned by its external producer instead.
    /// </summary>
    public bool TrySetParticleTextRowValue(int playerSlot, string rowId, string? text)
    {
        if (string.IsNullOrWhiteSpace(rowId) ||
            !particleTextDemoSessions.TryGetValue(playerSlot, out var session))
        {
            return false;
        }

        var row = ResolveParticleTextRow(session, rowId);
        if (row is null)
            return false;

        row.ManualValue = text ?? string.Empty;
        ApplyParticleTextRow(session, row, row.ManualValue);
        return true;
    }

    private static ParticleTextRowSession? ResolveParticleTextRow(
        ParticleTextPanelSession session,
        string rowId)
    {
        var resolvedId = rowId.Equals("notice", StringComparison.OrdinalIgnoreCase)
            ? "custom_4"
            : rowId;
        return session.Rows.FirstOrDefault(candidate =>
            candidate.Definition.Id.Equals(resolvedId, StringComparison.OrdinalIgnoreCase));
    }

    [Command(
        "ptext_auto",
        registerRaw: true,
        helpText: "Resume configured providers: ptext_auto [rowId].")]
    public void ResumeParticleTextDemoCommand(ICommandContext context)
    {
        var player = context.Sender;
        if (player?.IsValid != true)
        {
            context.Reply("[ParticleText] This command must be run by an in-game player.");
            return;
        }

        if (!particleTextDemoSessions.TryGetValue(player.Slot, out var session))
        {
            context.Reply("[ParticleText] Open the panel with !ptext first.");
            return;
        }

        if (context.Args.Length == 0)
        {
            foreach (var row in session.Rows)
            {
                ResumeParticleTextRow(player, session, row);
            }
            context.Reply("[ParticleText] All rows resumed their configured data providers.");
            return;
        }

        var rowId = context.Args[0];
        var target = ResolveParticleTextRow(session, rowId);
        if (target is null)
        {
            context.Reply($"[ParticleText] Unknown row '{rowId}'.");
            return;
        }
        ResumeParticleTextRow(player, session, target);
        context.Reply($"[ParticleText] Row '{target.Definition.Id}' resumed its provider.");
    }

    [Command(
        "ptext_layout",
        registerRaw: true,
        helpText: "Inspect or tune panel placement: ptext_layout [x y scale|reload].")]
    public void ConfigureParticleTextDemoLayout(ICommandContext context)
    {
        var player = context.Sender;
        if (player?.IsValid != true)
        {
            context.Reply("[ParticleText] This command must be run by an in-game player.");
            return;
        }

        if (context.Args.Length == 1 &&
            context.Args[0].Equals("reload", StringComparison.OrdinalIgnoreCase))
        {
            if (!InitializeParticleTextRuntime())
            {
                context.Reply(
                    "[ParticleText] Reload failed; the previous valid manifest remains active.");
                return;
            }

            var reopenRequester = particleTextDemoSessions.ContainsKey(player.Slot);
            // A manifest replaces the global sequence/bank contract. Existing
            // sessions may otherwise keep entities whose VPCFs no longer
            // match the active atlas, so the reload boundary is all-or-nothing.
            CloseAllParticleTextDemos("manifest-reload");
            if (reopenRequester)
            {
                ToggleParticleTextDemo(
                    player,
                    message => context.Reply(message),
                    "reload");
            }
            ReplyParticleTextLayout(context, particleTextRuntimeLayout, "reloaded");
            return;
        }

        if (context.Args.Length == 0)
        {
            var current = particleTextDemoSessions.TryGetValue(
                player.Slot,
                out var currentSession)
                ? currentSession.Layout
                : particleTextRuntimeLayout;
            ReplyParticleTextLayout(context, current, "current");
            return;
        }

        if (context.Args.Length != 3 ||
            !TryParseParticleTextFloat(context.Args[0], out var x) ||
            !TryParseParticleTextFloat(context.Args[1], out var y) ||
            !TryParseParticleTextFloat(context.Args[2], out var scale) ||
            scale <= 0f)
        {
            context.Reply(
                "[ParticleText] Usage: ptext_layout <x> <y> <scale> | " +
                "ptext_layout reload");
            return;
        }

        particleTextRuntimeLayout = new ParticleTextLayout(x, y, scale);
        if (particleTextDemoSessions.TryGetValue(player.Slot, out var session)
            && session.PanelParticle is { IsValidEntity: true })
        {
            session.Layout = particleTextRuntimeLayout.Copy();
            ApplyParticleTextPanelLayout(session);
        }

        ReplyParticleTextLayout(
            context,
            particleTextRuntimeLayout,
            "applied for this runtime; regenerate to persist");
    }

    [Command(
        "ptext_adjust",
        registerRaw: true,
        helpText: "Enter or exit WASD layout adjustment for the open information panel.")]
    public void ToggleParticleTextLayoutAdjustment(ICommandContext context)
    {
        var player = context.Sender;
        if (player?.IsValid != true)
        {
            context.Reply("[ParticleText] This command must be run by an in-game player.");
            return;
        }

        if (!particleTextDemoSessions.TryGetValue(player.Slot, out var session))
        {
            context.Reply("[ParticleText] Open the panel with !ptext first.");
            return;
        }

        if (session.IsAdjustingLayout)
        {
            ExitParticleTextLayoutAdjustment(player, session, "command");
            context.Reply(
                $"[ParticleText] Layout adjustment ended. x={session.Layout.X:F3}, y={session.Layout.Y:F3}.");
            return;
        }

        if (!player.IsAlive || player.PlayerPawn is null)
        {
            context.Reply("[ParticleText] You must be alive to adjust layout.");
            return;
        }

        FreezePlayerForTextLayout(player, session);
        session.IsAdjustingLayout = true;
        var border = new string('─', 22);
        context.Reply(
            $" {Helper.ChatColors.Grey}{border}{Helper.ChatColors.Default}\n" +
            $" {Helper.ChatColors.Grey} {Helper.ChatColors.Gold}▶ LAYOUT ADJUST  ◀{Helper.ChatColors.Default}\n" +
            $" {Helper.ChatColors.Grey} {Helper.ChatColors.Green}W/A/S/D{Helper.ChatColors.Grey}  Move Panel{Helper.ChatColors.Default}\n" +
            $" {Helper.ChatColors.Grey} {Helper.ChatColors.Green}E{Helper.ChatColors.Grey}        Confirm{Helper.ChatColors.Default}\n" +
            $" {Helper.ChatColors.Grey} {Helper.ChatColors.Green}R{Helper.ChatColors.Grey}        Cancel{Helper.ChatColors.Default}\n" +
            $" {Helper.ChatColors.Grey}{border}{Helper.ChatColors.Default}".Colored());
    }

    private void FreezePlayerForTextLayout(IPlayer player, ParticleTextPanelSession session)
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
                if (!particleTextDemoSessions.TryGetValue(session.Slot, out var activeSession) ||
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
                "Failed to freeze player for text layout adjustment; slot={Slot}.",
                session.Slot);
        }
    }

    private void RestorePlayerAfterTextLayout(IPlayer player, ParticleTextPanelSession session)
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
                "Failed to restore player movement after text layout adjustment; slot={Slot}.",
                session.Slot);
        }
        finally
        {
            session.MoveFrozen = false;
        }
    }

    private void ExitParticleTextLayoutAdjustment(
        IPlayer player,
        ParticleTextPanelSession session,
        string reason)
    {
        if (!session.IsAdjustingLayout)
            return;

        session.IsAdjustingLayout = false;
        session.LayoutAdjustX = 0;
        session.LayoutAdjustY = 0;
        RestorePlayerAfterTextLayout(player, session);
        Logger.LogInformation(
            "PARTICLE_TEXT_ADJUST_END slot={Slot} x={X:F3} y={Y:F3} reason={Reason}.",
            session.Slot,
            session.Layout.X,
            session.Layout.Y,
            reason);
    }

    private bool InitializeParticleTextRuntime()
    {
        var manifestPath = Path.Combine(
            Core.PluginPath,
            ParticleTextManifestFileName);
        var previousAtlas = particleTextAtlas;
        try
        {
            particleTextAtlas = ParticleGlyphAtlas.Load(manifestPath);
            if (particleTextAtlas.SlotCount != ParticleTextControlPointSlotCount)
            {
                throw new InvalidDataException(
                    $"The internal text segment requires exactly " +
                    $"{ParticleTextControlPointSlotCount} slots; manifest has " +
                    $"{particleTextAtlas.SlotCount}.");
            }

            particleTextRuntimeLayout = new ParticleTextLayout(
                particleTextAtlas.X,
                particleTextAtlas.Y,
                particleTextAtlas.Scale);
            Logger.LogInformation(
                "Particle information manifest loaded from {Path}: resource={Resource}, " +
                "glyphs={Glyphs}, banks={Banks}x{BankSize}, rows={Rows}, " +
                "maxStableSegments={Segments}.",
                manifestPath,
                particleTextAtlas.ResourceName,
                particleTextAtlas.GlyphCount,
                particleTextAtlas.SequenceBankCount,
                particleTextAtlas.SequenceBankSize,
                particleTextAtlas.Rows.Count,
                particleTextAtlas.Rows.Sum(row => row.SegmentCount));
            return true;
        }
        catch (Exception ex)
        {
            particleTextAtlas = previousAtlas;
            Logger.LogWarning(
                ex,
                "Could not load particle information manifest from {Path}.",
                manifestPath);
            return false;
        }
    }

    private void ToggleParticleTextDemoFromCommand(ICommandContext context)
    {
        var player = context.Sender;
        if (player?.IsValid != true)
        {
            context.Reply("[ParticleText] This command must be run by an in-game player.");
            return;
        }

        if (particleTextDemoChatToggleAtMs.TryGetValue(player.Slot, out var lastChatToggleAt) &&
            Environment.TickCount64 - lastChatToggleAt < 750)
        {
            return;
        }

        ToggleParticleTextDemo(player, message => context.Reply(message), "command");
    }

    private static bool IsParticleTextDemoChatAlias(string command)
    {
        return command is "!ptext" or ".ptext" or "ptext";
    }

    private HookResult ToggleParticleTextDemoFromChat(
        int playerId,
        string text,
        bool teamOnly)
    {
        var player = Core.PlayerManager.GetPlayer(playerId);
        if (player?.IsValid != true)
            return HookResult.Handled;

        Logger.LogInformation(
            "Particle information chat alias received from slot {Slot}: {Text} teamOnly={TeamOnly}",
            playerId,
            text,
            teamOnly);
        ToggleParticleTextDemo(player, message => player.SendChat(message), "chat");
        particleTextDemoChatToggleAtMs[player.Slot] = Environment.TickCount64;
        return HookResult.Stop;
    }

    private void ToggleParticleTextDemo(
        IPlayer player,
        Action<string> reply,
        string source)
    {
        if (particleTextDemoSessions.ContainsKey(player.Slot))
        {
            CloseParticleTextDemo(player.Slot, notify: false, reason: $"toggle:{source}");
            reply("[ParticleText] Closed.");
            return;
        }

        var atlas = particleTextAtlas;
        if (atlas is null)
        {
            reply(
                "[ParticleText] Runtime manifest is unavailable; check " +
                "particle_text_ui_manifest.json.");
            return;
        }
        if (!player.IsAlive || player.PlayerPawn is null)
        {
            reply("[ParticleText] You must be alive to open the panel.");
            return;
        }
        if (!TryGetViewPose(player, out var eye, out _))
        {
            reply("[ParticleText] Could not read player view pose.");
            return;
        }

        var createdParticles = new List<CParticleSystem>();
        ParticleTextPanelSession? pendingSession = null;
        try
        {
            var layout = particleTextRuntimeLayout.Copy();
            var ts = atlas.TextScale;
            var panelParticle = SpawnParticleTextEntity(
                player.Slot,
                eye,
                $"particles/swift_particle_menu/{atlas.ResourceName}_root.vpcf",
                particle => ParticleTextControlPointCodec.SetPanelLayout(
                    particle,
                    layout.X,
                    layout.Y,
                    layout.Scale));
            createdParticles.Add(panelParticle);
            var rowSessions = new List<ParticleTextRowSession>();
            foreach (var definition in atlas.Rows)
            {
                var initialValue = ResolveInitialParticleTextRowValue(
                    player,
                    definition);
                rowSessions.Add(new ParticleTextRowSession(
                    definition,
                    definition.SegmentCount,
                    initialValue)
                {
                    LastValueCheckAtMs = Environment.TickCount64
                });
            }

            var session = new ParticleTextPanelSession(
                player.Slot,
                rowSessions,
                atlas,
                layout,
                eye)
            {
                LastButtons = player.PressedButtons
            };
            session.SetPanelParticle(panelParticle);
            pendingSession = session;
            foreach (var row in rowSessions)
            {
                ApplyParticleTextRow(session, row, row.CurrentValue);
            }
            particleTextDemoSessions[player.Slot] = session;
            var textEntityIndexes = session.GetParticleRefsSnapshot()
                .Where(reference => reference.EntityIndex != panelParticle.Index)
                .Select(reference => reference.EntityIndex)
                .Order()
                .ToArray();
            Logger.LogInformation(
                "PARTICLE_TEXT_PANEL_OPEN slot={Slot} source={Source} panel={Panel} " +
                "rows={Rows} textEntities={TextEntities} segmentRoots={SegmentRoots} " +
                "pollRows={PollRows} textEntityRange={TextEntityRange} x={X:F3} y={Y:F3} scale={Scale:F3}",
                player.Slot,
                source,
                panelParticle.Index,
                rowSessions.Count,
                textEntityIndexes.Length,
                rowSessions.Sum(row => row.ActiveEntityCount),
                rowSessions
                    .Count(row =>
                        row.Definition.RefreshMode == ParticleTextRefreshMode.Poll),
                textEntityIndexes.Length == 0
                    ? "none"
                    : $"{textEntityIndexes[0]}-{textEntityIndexes[^1]}",
                layout.X,
                layout.Y,
                layout.Scale);
            reply(
                $"[ParticleText] Opened {rowSessions.Count} low-overhead row(s). " +
                "Use ptext_set <rowId> <text>, ptext_auto [rowId], ptext_layout, R, or Esc.");
        }
        catch (Exception ex)
        {
            Logger.LogError(
                ex,
                "Failed to open particle information panel for slot {Slot}.",
                player.Slot);
            if (pendingSession is not null)
            {
                foreach (var particleRef in pendingSession.GetParticleRefsSnapshot())
                {
                    BeginParticleTextRemoval(
                        particleRef.Particle,
                        particleRef.EntityIndex,
                        "particle-text-panel-open-error");
                }
            }
            else
            {
                foreach (var particle in createdParticles)
                {
                    BeginParticleTextRemoval(
                        particle,
                        "particle-text-panel-open-error");
                }
            }
            particleTextDemoSessions.Remove(player.Slot);
            reply("[ParticleText] Failed to create the information panel.");
        }
    }

    private void PrecacheParticleTextDemo(
        IOnPrecacheResourceEvent @event,
        ref int resourceCount)
    {
        var resourceName = particleTextAtlas?.ResourceName ??
            DefaultParticleTextResourceName;
        @event.AddItem(
            $"particles/swift_particle_menu/{resourceName}_root.vpcf");
        resourceCount++;
        var bankCount = particleTextAtlas?.SequenceBankCount ?? 1;
        for (var bank = 1; bank <= bankCount; bank++)
        {
            @event.AddItem(
                $"particles/swift_particle_menu/{resourceName}" +
                $"_segment_bank_{bank}.vpcf");
            resourceCount++;
        }
        for (var slot = 1; slot <= ParticleTextControlPointSlotCount; slot++)
        {
            for (var bank = 1; bank <= bankCount; bank++)
            {
                @event.AddItem(
                    $"particles/swift_particle_menu/{resourceName}" +
                    $"_segment_slot_{slot}_bank_{bank}.vpcf");
                resourceCount++;
            }
        }
    }

    private CParticleSystem SpawnParticleTextEntity(
        int playerSlot,
        Vector position,
        string effectName,
        Action<CParticleSystem> configure)
    {
        using var kv = new CEntityKeyValues();
        kv.SetString("effect_name", effectName);
        kv.SetBool("start_active", false);
        kv.SetInt32("flag_as_weather", 0);
        kv.SetVector("origin", position);

        var particle = Core.EntitySystem.CreateEntityByDesignerName<CParticleSystem>(
            "info_particle_system")
            ?? throw new InvalidOperationException(
                "CreateEntityByDesignerName(info_particle_system) returned null.");
        try
        {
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

            configure(particle);
            StartParticleSystem(particle);
            return particle;
        }
        catch
        {
            DespawnEntity(particle, "particle-text-spawn-error");
            throw;
        }
    }

    private void BeginParticleTextRemoval(
        CParticleSystem? particle,
        string reason)
    {
        // IsValidEntity is the only wrapper member that is safe to inspect
        // after Source 2 has deleted the native entity. Reading Index first
        // can dereference a stale native pointer and fail-fast CoreCLR.
        if (particle?.IsValidEntity != true)
            return;

        BeginParticleTextRemoval(particle, particle.Index, reason);
    }

    private void BeginParticleTextRemoval(
        CParticleSystem? particle,
        uint entityIndex,
        string reason)
    {
        if (particle?.IsValidEntity != true)
        {
            Logger.LogDebug(
                "PARTICLE_TEXT_REMOVE_SKIP entity={Entity} reason={Reason} state=stale.",
                entityIndex,
                reason);
            return;
        }

        BeginParticleRemoval(particle, reason);
    }

    private ParticleTextEncoding ApplyParticleTextRow(
        ParticleTextPanelSession session,
        ParticleTextRowSession row,
        string text)
    {
        var capacity =
            row.Definition.SegmentCount * ParticleTextControlPointSlotCount;
        var encoding = session.Atlas.Encode(
            text,
            capacity,
            row.Definition.Alignment,
            row.Definition.MaxCharacters);
        for (var segmentIndex = 0;
             segmentIndex < row.Segments.Length;
             segmentIndex++)
        {
            var encodedSequences = encoding.Sequences
                .Skip(segmentIndex * ParticleTextControlPointSlotCount)
                .Take(ParticleTextControlPointSlotCount)
                .ToArray();
            var (x, y, scale) = ResolveParticleTextSegmentLayout(
                session.Atlas,
                row.Definition,
                session.Layout,
                segmentIndex);
            ApplyParticleTextSegment(
                session,
                row.Segments[segmentIndex],
                encodedSequences,
                x,
                y,
                scale);
        }
        row.CurrentValue = text;
        row.LastValueCheckAtMs = Environment.TickCount64;
        Logger.LogDebug(
            "PARTICLE_TEXT_ROW_SET slot={Slot} row={Row} text={Text} " +
            "missing={Missing} truncated={Truncated}",
            session.Slot,
            row.Definition.Id,
            text,
            encoding.MissingGlyphCount,
            encoding.TruncatedGlyphCount);
        return encoding;
    }

    private void ApplyParticleTextSegment(
        ParticleTextPanelSession session,
        ParticleTextSegmentSession segment,
        IReadOnlyList<int> sequences,
        float x,
        float y,
        float scale)
    {
        var activeBanks = sequences
            .Where(sequence => sequence != session.Atlas.BlankSequence)
            .Select(sequence =>
                (sequence / session.Atlas.SequenceBankSize) + 1)
            .ToHashSet();

        foreach (var bankNumber in segment.BankRoots.Keys
                     .Where(bankNumber => !activeBanks.Contains(bankNumber))
                     .ToArray())
        {
            var obsoleteRoot = segment.RemoveBankRoot(bankNumber);
            BeginParticleTextRemoval(
                obsoleteRoot.Particle,
                obsoleteRoot.EntityIndex,
                "particle-text-bank-root-unused");
        }

        foreach (var bankNumber in activeBanks.Order())
        {
            var bankSequences = sequences
                .Select(sequence =>
                    sequence != session.Atlas.BlankSequence &&
                    ((sequence / session.Atlas.SequenceBankSize) + 1) == bankNumber
                        ? sequence
                        : session.Atlas.BlankSequence)
                .ToArray();
            if (segment.BankRoots.TryGetValue(bankNumber, out var existingRoot))
            {
                ParticleTextControlPointCodec.SetSegment(
                    existingRoot.Particle,
                    bankSequences,
                    x,
                    y,
                    scale);
                continue;
            }

            var particle = SpawnParticleTextEntity(
                session.Slot,
                session.SpawnPosition,
                $"particles/swift_particle_menu/{session.Atlas.ResourceName}" +
                $"_segment_bank_{bankNumber}.vpcf",
                value => ParticleTextControlPointCodec.SetSegment(
                    value,
                    bankSequences,
                    x,
                    y,
                    scale));
            segment.AddBankRoot(bankNumber, particle);
        }
    }

    private void ApplyParticleTextPanelLayout(ParticleTextPanelSession session)
    {
        // Chrome uses the same text-space CP33/CP34 contract as dynamic rows.
        // It is a transparent text-only sprite, not a background panel.
        var ts = session.Atlas.TextScale;
        ParticleTextControlPointCodec.SetPanelLayout(
            session.PanelParticle,
            session.Layout.X,
            session.Layout.Y,
            session.Layout.Scale);
        foreach (var row in session.Rows)
        {
            ApplyParticleTextRow(session, row, row.CurrentValue);
        }
    }

    private static (float X, float Y, float Scale) ResolveParticleTextSegmentLayout(
        ParticleGlyphAtlas atlas,
        ParticleTextRowDefinition row,
        ParticleTextLayout layout,
        int segmentIndex)
    {
        // Align segments according to the row alignment so that multi-segment
        // rows flush with single-segment rows that share the same row.X.
        var centeredSegment = row.Alignment switch
        {
            // Left: seg 0 starts at row.X, subsequent segments advance right.
            ParticleTextAlignment.Left => segmentIndex,
            // Right: last seg ends at row.X, preceding segments shift left.
            ParticleTextAlignment.Right =>
                segmentIndex - (row.SegmentCount - 1),
            // Center: existing symmetric spread around row.X.
            _ => segmentIndex - ((row.SegmentCount - 1) * 0.5f)
        };
        var logicalX =
            layout.X +
            row.X +
            (centeredSegment * atlas.SegmentAdvance);
        var logicalY = layout.Y + row.Y;
        // The established text-space coordinates keep rows, segment origins,
        // and generated slots aligned. CP34.x supplies the verified glyph size.
        return (
            logicalX / atlas.TextScale,
            logicalY / atlas.TextScale,
            layout.Scale * atlas.TextScale);
    }

    private static string ResolveParticleTextRowValue(
        IPlayer player,
        ParticleTextRowDefinition row)
    {
        return row.Source switch
        {
            "player_speed" => ReadDynamicTextDemoSpeed(
                    player,
                    ResolveMaximumInteger(row.MaxCharacters))
                .ToString(CultureInfo.InvariantCulture),
            "player_name" => player.Name,
            "steamid64" => player.SteamID.ToString(CultureInfo.InvariantCulture),
            "literal" => row.Sample,
            "custom" => BuildCustomParticleTextRowValue(player, row.Id) ?? row.Sample,
            _ => row.Sample
        };
    }

    private static string ResolveInitialParticleTextRowValue(
        IPlayer player,
        ParticleTextRowDefinition row)
    {
        return row.RefreshMode == ParticleTextRefreshMode.Push
            ? row.Sample
            : ResolveParticleTextRowValue(player, row);
    }

    private void ResumeParticleTextRow(
        IPlayer player,
        ParticleTextPanelSession session,
        ParticleTextRowSession row)
    {
        row.ManualValue = null;
        var value = ResolveInitialParticleTextRowValue(
            player,
            row.Definition);
        if (!string.Equals(value, row.CurrentValue, StringComparison.Ordinal))
        {
            ApplyParticleTextRow(session, row, value);
        }
        row.LastValueCheckAtMs = Environment.TickCount64;
    }

    private static int ResolveMaximumInteger(int characters)
    {
        var digits = Math.Clamp(characters, 1, 9);
        var maximum = 1;
        for (var index = 0; index < digits; index++)
        {
            maximum *= 10;
        }
        return maximum - 1;
    }

    private void TickParticleTextDemos()
    {
        if (particleTextDemoSessions.Count == 0)
            return;

        var now = Environment.TickCount64;
        if (now < nextParticleTextMaintenanceAtMs)
            return;
        nextParticleTextMaintenanceAtMs =
            now + ParticleTextMaintenanceIntervalMs;

        foreach (var (slot, session) in particleTextDemoSessions.ToArray())
        {
            try
            {
                TickParticleTextDemo(slot, session, now);
            }
            catch (Exception ex)
            {
                Logger.LogWarning(
                    ex,
                    "Particle information tick failed for slot {Slot}; closing session.",
                    slot);
                CloseParticleTextDemo(slot, notify: false, reason: "tick-error");
            }
        }

    }

    private void TickParticleTextDemo(
        int slot,
        ParticleTextPanelSession session,
        long now)
    {
        var player = Core.PlayerManager.GetPlayer(slot);
        if (player?.IsValid != true ||
            !player.IsAlive ||
            player.PlayerPawn is null)
        {
            CloseParticleTextDemo(
                slot,
                notify: false,
                reason: "invalid-player");
            return;
        }
        if (session.TryGetInvalidParticle(
                out var invalidEntityIndex,
                out var invalidRole))
        {
            Logger.LogWarning(
                "PARTICLE_TEXT_ENTITY_INVALID slot={Slot} role={Role} entity={Entity}.",
                slot,
                invalidRole,
                invalidEntityIndex);
            CloseParticleTextDemo(
                slot,
                notify: false,
                reason: $"invalid-particle:{invalidRole}:{invalidEntityIndex}");
            return;
        }

        foreach (var row in session.Rows)
        {
            if (row.ManualValue is not null ||
                row.Definition.RefreshMode != ParticleTextRefreshMode.Poll ||
                now - row.LastValueCheckAtMs < row.Definition.UpdateIntervalMs)
            {
                continue;
            }
            row.LastValueCheckAtMs = now;
            var nextValue = ResolveParticleTextRowValue(player, row.Definition);
            if (!string.Equals(nextValue, row.CurrentValue, StringComparison.Ordinal))
            {
                ApplyParticleTextRow(session, row, nextValue);
            }
        }

        var buttons = player.PressedButtons;
        var pressed = buttons & ~session.LastButtons;
        session.LastButtons = buttons;

        if (session.IsAdjustingLayout)
        {
            const float adjustStep = 0.015f;
            var deltaX = session.LayoutAdjustX * adjustStep;
            var deltaY = session.LayoutAdjustY * adjustStep;

            if (deltaX != 0f || deltaY != 0f)
            {
                session.Layout = new ParticleTextLayout(
                    session.Layout.X + deltaX,
                    session.Layout.Y + deltaY,
                    session.Layout.Scale);
                ApplyParticleTextPanelLayout(session);
            }

            // E/R exit is also handled via OnClientKeyStateChanged for
            // reliability; the GameButtonFlags path here acts as a fallback.
            if (HasButton(pressed, GameButtonFlags.E))
            {
                ExitParticleTextLayoutAdjustment(player, session, "confirm");
                player.SendChat(
                    $"[ParticleText] Layout confirmed: x={session.Layout.X:F3}, y={session.Layout.Y:F3}.");
                return;
            }

            return;
        }

        if (HasButton(pressed, GameButtonFlags.R) ||
            HasButton(pressed, GameButtonFlags.Esc))
        {
            CloseParticleTextDemo(slot, notify: true, reason: "button");
        }
    }

    private bool HandleParticleTextDemoKey(
        IOnClientKeyStateChangedEvent @event)
    {
        if (!particleTextDemoSessions.TryGetValue(@event.PlayerId, out var session))
            return false;

        // Layout adjustment mode: WASD press/release sets movement direction,
        // E confirms, R cancels. OnClientKeyStateChanged is reliable even when
        // MoveType is MOVETYPE_NONE (unlike PressedButtons which freezes).
        if (session.IsAdjustingLayout)
        {
            var player = Core.PlayerManager.GetPlayer(@event.PlayerId);

            if (@event.Key == KeyKind.W)
            {
                session.LayoutAdjustY = @event.Pressed ? 1 : (session.LayoutAdjustY == 1 ? 0 : session.LayoutAdjustY);
                return true;
            }
            if (@event.Key == KeyKind.S)
            {
                session.LayoutAdjustY = @event.Pressed ? -1 : (session.LayoutAdjustY == -1 ? 0 : session.LayoutAdjustY);
                return true;
            }
            if (@event.Key == KeyKind.A)
            {
                session.LayoutAdjustX = @event.Pressed ? -1 : (session.LayoutAdjustX == -1 ? 0 : session.LayoutAdjustX);
                return true;
            }
            if (@event.Key == KeyKind.D)
            {
                session.LayoutAdjustX = @event.Pressed ? 1 : (session.LayoutAdjustX == 1 ? 0 : session.LayoutAdjustX);
                return true;
            }
            if (@event.Key == KeyKind.E && @event.Pressed)
            {
                if (player?.IsValid == true)
                {
                    ExitParticleTextLayoutAdjustment(player, session, "confirm");
                    player.SendChat(
                        $"[ParticleText] Layout confirmed: x={session.Layout.X:F3}, y={session.Layout.Y:F3}.");
                }
                return true;
            }
            if (@event.Key == KeyKind.R && @event.Pressed)
            {
                if (player?.IsValid == true)
                {
                    ExitParticleTextLayoutAdjustment(player, session, "cancel");
                    player.SendChat(
                        $"[ParticleText] Layout adjustment ended. x={session.Layout.X:F3}, y={session.Layout.Y:F3}.");
                }
                return true;
            }

            return false;
        }

        // Normal (non-adjustment) mode: R and Esc close the panel.
        if (!@event.Pressed ||
            (@event.Key != KeyKind.R && @event.Key != KeyKind.Esc))
        {
            return false;
        }

        CloseParticleTextDemo(
            @event.PlayerId,
            notify: true,
            reason: $"key:{@event.Key}");
        return true;
    }

    private void OnParticleTextClientConnected(IOnClientConnectedEvent @event)
    {
        // Transmit state is persistent. Only initialize the newly connected
        // slot instead of rescanning every player and entity every five
        // seconds for the lifetime of every open panel.
        foreach (var session in particleTextDemoSessions.Values)
        {
            foreach (var particle in session.EnumerateParticles())
            {
                if (particle.IsValidEntity)
                {
                    particle.SetTransmitState(
                        @event.PlayerId == session.Slot,
                        @event.PlayerId);
                }
            }
        }

    }

    private void OnParticleTextClientDisconnected(IOnClientDisconnectedEvent @event)
    {
        CloseParticleTextDemo(
            @event.PlayerId,
            notify: false,
            reason: "disconnect");
    }

    private void CloseAllParticleTextDemos(string reason)
    {
        foreach (var slot in particleTextDemoSessions.Keys.ToArray())
        {
            CloseParticleTextDemo(slot, notify: false, reason);
        }
    }

    private void CloseParticleTextDemo(
        int slot,
        bool notify,
        string reason)
    {
        if (!particleTextDemoSessions.Remove(slot, out var session))
            return;

        particleTextDemoChatToggleAtMs.Remove(slot);

        var restorePlayer = Core.PlayerManager.GetPlayer(slot);
        if (restorePlayer?.IsValid == true)
        {
            RestorePlayerAfterTextLayout(restorePlayer, session);
        }

        var particleRefs = session.GetParticleRefsSnapshot();
        Logger.LogInformation(
            "PARTICLE_TEXT_PANEL_CLOSE slot={Slot} reason={Reason} entities={Entities}.",
            slot,
            reason,
            particleRefs.Count);
        foreach (var particleRef in particleRefs)
        {
            BeginParticleTextRemoval(
                particleRef.Particle,
                particleRef.EntityIndex,
                $"particle-text-panel-close:{reason}");
        }

        if (!notify)
            return;

        var player = Core.PlayerManager.GetPlayer(slot);
        if (player?.IsValid == true)
        {
            player.SendChat($"[ParticleText] Closed ({reason}).");
        }
    }

    private static void ReplyParticleTextEncoding(
        ICommandContext context,
        string rowId,
        string text,
        ParticleTextEncoding encoding)
    {
        var notes = new List<string>();
        if (encoding.MissingGlyphCount > 0)
        {
            notes.Add($"{encoding.MissingGlyphCount} missing glyph(s) used '?'");
        }
        if (encoding.TruncatedGlyphCount > 0)
        {
            notes.Add($"{encoding.TruncatedGlyphCount} glyph(s) truncated");
        }
        var suffix = notes.Count == 0
            ? "all glyphs mapped"
            : string.Join(", ", notes);
        context.Reply(
            $"[ParticleText] Row '{rowId}' set to \"{text}\"; {suffix}.");
    }

    private static void ReplyParticleTextLayout(
        ICommandContext context,
        ParticleTextLayout layout,
        string state)
    {
        context.Reply(
            FormattableString.Invariant(
                $"[ParticleText] Layout {state}: x={layout.X:F3}, y={layout.Y:F3}, scale={layout.Scale:F3}."));
    }

    private static bool TryParseParticleTextFloat(
        string value,
        out float result)
    {
        return float.TryParse(
            value,
            NumberStyles.Float,
            CultureInfo.InvariantCulture,
            out result) &&
            float.IsFinite(result);
    }

    private sealed class ParticleTextPanelSession(
        int slot,
        IReadOnlyList<ParticleTextRowSession> rows,
        ParticleGlyphAtlas atlas,
        ParticleTextLayout layout,
        Vector spawnPosition)
    {
        private CParticleSystem? panelParticle;
        public int Slot { get; } = slot;
        public CParticleSystem PanelParticle => panelParticle ??
            throw new InvalidOperationException("Particle text chrome has not been created.");
        public uint PanelEntityIndex { get; private set; }
        public IReadOnlyList<ParticleTextRowSession> Rows { get; } = rows;
        public ParticleGlyphAtlas Atlas { get; } = atlas;
        public ParticleTextLayout Layout { get; set; } = layout;
        public Vector SpawnPosition { get; } = spawnPosition;
        public GameButtonFlags LastButtons { get; set; }
        public bool IsAdjustingLayout { get; set; }
        public bool MoveFrozen { get; set; }
        public int LayoutAdjustX { get; set; }
        public int LayoutAdjustY { get; set; }
        public MoveType_t? OriginalMoveType { get; set; }
        public MoveType_t? OriginalActualMoveType { get; set; }
        public void SetPanelParticle(CParticleSystem particle)
        {
            ArgumentNullException.ThrowIfNull(particle);
            panelParticle = particle;
            PanelEntityIndex = particle.Index;
        }
        public IEnumerable<ParticleTextEntityRef> EnumerateParticleRefs()
        {
            if (panelParticle is not null)
            {
                yield return new ParticleTextEntityRef(
                    panelParticle,
                    PanelEntityIndex);
            }
            foreach (var row in Rows)
            {
                foreach (var segment in row.Segments)
                {
                    foreach (var bankRoot in segment.BankRoots.Values)
                    {
                        yield return new ParticleTextEntityRef(
                            bankRoot.Particle,
                            bankRoot.EntityIndex);
                    }
                }
            }
        }

        public IEnumerable<CParticleSystem> EnumerateParticles()
        {
            foreach (var particleRef in EnumerateParticleRefs())
            {
                yield return particleRef.Particle;
            }
        }

        public List<ParticleTextEntityRef> GetParticleRefsSnapshot() =>
            EnumerateParticleRefs().ToList();

        public bool TryGetInvalidParticle(
            out uint entityIndex,
            out string role)
        {
            if (panelParticle is null || !panelParticle.IsValidEntity)
            {
                entityIndex = PanelEntityIndex;
                role = panelParticle is null ? "chrome-pending" : "chrome";
                return true;
            }
            foreach (var row in Rows)
            {
                for (var segmentIndex = 0;
                    segmentIndex < row.Segments.Length;
                    segmentIndex++)
                {
                    var segment = row.Segments[segmentIndex];
                    foreach (var (bankNumber, bankRoot) in segment.BankRoots)
                    {
                        if (!bankRoot.Particle.IsValidEntity)
                        {
                            entityIndex = bankRoot.EntityIndex;
                            role = $"row-{row.Definition.Id}-segment-{segmentIndex}" +
                                $"-bank-{bankNumber}";
                            return true;
                        }
                    }
                }
            }
            entityIndex = 0;
            role = string.Empty;
            return false;
        }
    }

    private sealed class ParticleTextRowSession(
        ParticleTextRowDefinition definition,
        int segmentCount,
        string currentValue)
    {
        public ParticleTextRowDefinition Definition { get; } = definition;
        public ParticleTextSegmentSession[] Segments { get; } =
            Enumerable.Range(0, segmentCount)
                .Select(_ => new ParticleTextSegmentSession())
                .ToArray();
        public int ActiveEntityCount =>
            Segments.Sum(segment => segment.BankRoots.Count);
        public string CurrentValue { get; set; } = currentValue;
        public string? ManualValue { get; set; }
        public long LastValueCheckAtMs { get; set; }
    }

    private sealed class ParticleTextSegmentSession
    {
        public Dictionary<int, ParticleTextBankRootSession> BankRoots { get; } = [];

        public void AddBankRoot(int bankNumber, CParticleSystem particle)
        {
            ArgumentNullException.ThrowIfNull(particle);
            if (!BankRoots.TryAdd(
                    bankNumber,
                    new ParticleTextBankRootSession(particle)))
            {
                throw new InvalidOperationException(
                    $"Particle text bank root {bankNumber} already exists.");
            }
        }

        public ParticleTextBankRootSession RemoveBankRoot(int bankNumber)
        {
            if (!BankRoots.Remove(bankNumber, out var bankRoot))
            {
                throw new InvalidOperationException(
                    $"Particle text bank root {bankNumber} does not exist.");
            }
            return bankRoot;
        }
    }

    private sealed class ParticleTextBankRootSession(CParticleSystem particle)
    {
        public CParticleSystem Particle { get; } = particle;
        public uint EntityIndex { get; } = particle.Index;
    }

    private readonly record struct ParticleTextEntityRef(
        CParticleSystem Particle,
        uint EntityIndex);

    private sealed record ParticleTextLayout(float X, float Y, float Scale)
    {
        public ParticleTextLayout Copy() => new(X, Y, Scale);
    }
}
