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
    private const string BlackjackHudRootParticle =
        "particles/swift_particle_menu/blackjack_hud_root.vpcf";
    private const string BlackjackDealerCards1RootParticle =
        "particles/swift_particle_menu/blackjack_dealer_cards_1_root.vpcf";
    private const string BlackjackDealerCards2RootParticle =
        "particles/swift_particle_menu/blackjack_dealer_cards_2_root.vpcf";
    private const string BlackjackPlayerCards1RootParticle =
        "particles/swift_particle_menu/blackjack_player_cards_1_root.vpcf";
    private const string BlackjackPlayerCards2RootParticle =
        "particles/swift_particle_menu/blackjack_player_cards_2_root.vpcf";
    private const string BlackjackScoreRootParticle =
        "particles/swift_particle_menu/blackjack_score_root.vpcf";
    private const string BlackjackOutcomeRootParticle =
        "particles/swift_particle_menu/blackjack_outcome_root.vpcf";
    private const float BlackjackPanelScale = 0.70f;
    private const float BlackjackCursorSensitivity = 0.035f;
    private const float BlackjackCursorXLimit = 0.72f;
    private const float BlackjackCursorYLimit = 0.82f;
    private const float BlackjackButtonRowMaximumY = -0.69f;
    private const float BlackjackButtonInnerEdgeX = 0.06f;
    private const int BlackjackBackSequence = 52;
    private const int BlackjackBlankSequence = 53;
    private const int BlackjackUnknownScoreSequence = 32;
    private const int BlackjackPlayingStatusSequence = 33;
    private const int BlackjackPlayerBlackjackStatusSequence = 34;
    private const int BlackjackPlayerWinStatusSequence = 35;
    private const int BlackjackDealerWinStatusSequence = 36;
    private const int BlackjackPushStatusSequence = 37;
    private const int BlackjackBustStatusSequence = 38;
    private const int BlackjackOutcomeHiddenSequence = 0;
    private const int BlackjackOutcomeBlackjackSequence = 1;
    private const int BlackjackOutcomePlayerWinSequence = 2;
    private const int BlackjackOutcomeDealerWinSequence = 3;
    private const int BlackjackOutcomePushSequence = 4;
    private const int BlackjackOutcomeBustSequence = 5;
    private const long BlackjackInputDebounceMs = 200;
    private const long BlackjackPanelOpenAnimationMs = 320;
    private const long BlackjackCardDealAnimationMs = 260;
    private const long BlackjackScoreAnimationMs = 220;
    private const string BlackjackShuffleSound =
        "sounds/dagou/blackjack/blackjack_shuffle.vsnd";
    private const string BlackjackCardSound =
        "sounds/dagou/blackjack/blackjack_card.vsnd";
    private const string BlackjackHoverSound =
        "sounds/dagou/blackjack/blackjack_hover.vsnd";
    private const string BlackjackDealerTurnSound =
        "sounds/dagou/blackjack/blackjack_dealer_turn.vsnd";
    private const string BlackjackWinSound =
        "sounds/dagou/blackjack/blackjack_win.vsnd";
    private const string BlackjackLoseSound =
        "sounds/dagou/blackjack/blackjack_lose.vsnd";
    private const string BlackjackPushSound =
        "sounds/dagou/blackjack/blackjack_push.vsnd";
    private const string BlackjackPlayerNaturalSound =
        "sounds/dagou/blackjack/blackjack_player_natural.vsnd";
    private const string BlackjackDealerNaturalSound =
        "sounds/dagou/blackjack/blackjack_dealer_natural.vsnd";

    private static readonly string[] BlackjackParticleResources =
        BuildBlackjackParticleResources();
    private static readonly string[] BlackjackSoundResources =
    [
        BlackjackShuffleSound,
        BlackjackCardSound,
        BlackjackHoverSound,
        BlackjackDealerTurnSound,
        BlackjackWinSound,
        BlackjackLoseSound,
        BlackjackPushSound,
        BlackjackPlayerNaturalSound,
        BlackjackDealerNaturalSound
    ];

    private readonly Dictionary<int, BlackjackSession> blackjackSessions = [];
    private readonly Dictionary<int, long> blackjackChatToggleAtMs = [];
    private readonly List<KeyValuePair<int, BlackjackSession>> blackjackTickSnapshot = [];

    [Command(
        "blackjack",
        registerRaw: true,
        helpText: "Open the single-player particle blackjack demo.")]
    public void BlackjackCommand(ICommandContext context)
    {
        ToggleBlackjackFromCommand(context);
    }

    [Command(
        "bj",
        registerRaw: true,
        helpText: "Alias for the single-player particle blackjack demo.")]
    public void BlackjackAliasCommand(ICommandContext context)
    {
        ToggleBlackjackFromCommand(context);
    }

    private static string[] BuildBlackjackParticleResources()
    {
        var resources = new List<string>
        {
            BlackjackHudRootParticle,
            BlackjackDealerCards1RootParticle,
            BlackjackDealerCards2RootParticle,
            BlackjackPlayerCards1RootParticle,
            BlackjackPlayerCards2RootParticle,
            BlackjackScoreRootParticle,
            BlackjackOutcomeRootParticle,
            "particles/swift_particle_menu/blackjack_highlight_hit.vpcf",
            "particles/swift_particle_menu/blackjack_highlight_stand.vpcf",
            "particles/swift_particle_menu/blackjack_score_dealer.vpcf",
            "particles/swift_particle_menu/blackjack_score_player.vpcf",
            "particles/swift_particle_menu/blackjack_score_status.vpcf",
            "particles/swift_particle_menu/blackjack_score_outcome.vpcf"
        };

        for (var index = 1; index <= BlackjackGame.MaximumVisibleCardsPerHand; index++)
        {
            resources.Add($"particles/swift_particle_menu/blackjack_dealer_card_{index}.vpcf");
            resources.Add($"particles/swift_particle_menu/blackjack_player_card_{index}.vpcf");
        }

        return resources.ToArray();
    }

    private void AddBlackjackPrecacheResources(
        IOnPrecacheResourceEvent @event,
        ref int resourceCount)
    {
        foreach (var resource in BlackjackParticleResources)
        {
            @event.AddItem(resource);
            resourceCount++;
        }

        foreach (var resource in BlackjackSoundResources)
        {
            @event.AddItem(resource);
            resourceCount++;
        }
    }

    private static bool IsBlackjackChatAlias(string command)
    {
        return command.Equals("bj", StringComparison.OrdinalIgnoreCase) ||
            command.Equals("!bj", StringComparison.OrdinalIgnoreCase) ||
            command.Equals(".bj", StringComparison.OrdinalIgnoreCase) ||
            command.Equals("blackjack", StringComparison.OrdinalIgnoreCase) ||
            command.Equals("!blackjack", StringComparison.OrdinalIgnoreCase) ||
            command.Equals(".blackjack", StringComparison.OrdinalIgnoreCase);
    }

    private HookResult ToggleBlackjackFromChat(
        int playerId,
        string text,
        bool teamOnly)
    {
        var player = Core.PlayerManager.GetPlayer(playerId);
        if (player?.IsValid != true)
            return HookResult.Handled;

        Logger.LogInformation(
            "Blackjack chat alias received from slot {Slot}: {Text} teamOnly={TeamOnly}.",
            playerId,
            text,
            teamOnly);
        ToggleBlackjack(player, message => player.SendChat(message), "chat");
        blackjackChatToggleAtMs[player.Slot] = Environment.TickCount64;
        return HookResult.Stop;
    }

    private void ToggleBlackjackFromCommand(ICommandContext context)
    {
        var player = context.Sender;
        if (player?.IsValid != true)
        {
            context.Reply("[21点] 该命令只能由游戏内玩家使用。");
            return;
        }

        if (blackjackChatToggleAtMs.TryGetValue(player.Slot, out var lastChatToggleAt) &&
            Environment.TickCount64 - lastChatToggleAt < 750)
        {
            return;
        }

        ToggleBlackjack(player, context.Reply, "command");
    }

    private void ToggleBlackjack(
        IPlayer player,
        Action<string> reply,
        string source)
    {
        if (blackjackSessions.ContainsKey(player.Slot))
        {
            CloseBlackjack(player.Slot, notify: false, reason: $"toggle:{source}");
            reply("[21点] 已关闭。");
            return;
        }

        if (!player.IsAlive || player.PlayerPawn?.IsValid != true)
        {
            reply("[21点] 你必须存活才能打开游戏画面。");
            return;
        }

        if (!TryGetViewPose(player, out var eye, out var viewAngles))
        {
            reply("[21点] 无法读取玩家视角。");
            return;
        }

        CloseSession(player.Slot, notify: false, reason: "open-blackjack");
        CloseBoxSoundMenu(player.Slot, notify: false, reason: "open-blackjack");
        CloseBlackjack(player.Slot, notify: false, reason: "replace");

        var session = new BlackjackSession(
            player.Slot,
            viewAngles,
            new BlackjackGame(Random.Shared))
        {
            CursorX = -0.37f,
            CursorY = -0.66f,
            HoverIndex = -1
        };

        try
        {
            session.Game.StartNewRound();

            var panel = SpawnMenuParticle(
                player.Slot,
                BlackjackHudRootParticle,
                eye,
                viewAngles,
                startActive: true,
                new HudParticleLayout(
                    0f,
                    0f,
                    BlackjackPanelScale,
                    new Vector(255f, 255f, 255f),
                    Frame: session.HoverIndex + 1,
                    CursorX: session.CursorX,
                    CursorY: session.CursorY));
            session.Panel = session.Track(Core.EntitySystem.GetRefEHandle(panel));

            session.DealerCardGroups[0] = session.Track(
                Core.EntitySystem.GetRefEHandle(SpawnBlackjackSequenceRoot(
                    player.Slot,
                    BlackjackDealerCards1RootParticle,
                    eye,
                    ResolveCardGroupSequences(session.Game, dealer: true, groupIndex: 0))));
            session.DealerCardGroups[1] = session.Track(
                Core.EntitySystem.GetRefEHandle(SpawnBlackjackSequenceRoot(
                    player.Slot,
                    BlackjackDealerCards2RootParticle,
                    eye,
                    ResolveCardGroupSequences(session.Game, dealer: true, groupIndex: 1))));
            session.PlayerCardGroups[0] = session.Track(
                Core.EntitySystem.GetRefEHandle(SpawnBlackjackSequenceRoot(
                    player.Slot,
                    BlackjackPlayerCards1RootParticle,
                    eye,
                    ResolveCardGroupSequences(session.Game, dealer: false, groupIndex: 0))));
            session.PlayerCardGroups[1] = session.Track(
                Core.EntitySystem.GetRefEHandle(SpawnBlackjackSequenceRoot(
                    player.Slot,
                    BlackjackPlayerCards2RootParticle,
                    eye,
                    ResolveCardGroupSequences(session.Game, dealer: false, groupIndex: 1))));
            session.ScoreRoot = session.Track(
                Core.EntitySystem.GetRefEHandle(SpawnBlackjackSequenceRoot(
                    player.Slot,
                    BlackjackScoreRootParticle,
                    eye,
                    ResolveScoreSequences(session.Game))));
            session.OutcomeRoot = session.Track(
                Core.EntitySystem.GetRefEHandle(SpawnBlackjackSequenceRoot(
                    player.Slot,
                    BlackjackOutcomeRootParticle,
                    eye,
                    ResolveOutcomeSequences(session.Game))));
            QueueBlackjackOpenAnimations(session);

            session.SentCursorX = session.CursorX;
            session.SentCursorY = session.CursorY;
            session.SentHoverIndex = session.HoverIndex;
            blackjackSessions[player.Slot] = session;
            ApplyBlackjackTransmit(session);
            QueueBlackjackAudio(session, BlackjackVisualTransition.NewRound);
            SendBlackjackRoundSummary(player, session.Game, includeControls: true);

            Logger.LogInformation(
                "BLACKJACK_OPEN slot={Slot} source={Source} outcome={Outcome}.",
                player.Slot,
                source,
                session.Game.Outcome);
        }
        catch (Exception ex)
        {
            Logger.LogError(
                ex,
                "Failed to open blackjack demo for slot {Slot}.",
                player.Slot);
            session.Closing = true;
            RemoveBlackjackParticles(session, "open-error");
            reply("[21点] 游戏画面创建失败，请先生成、编译并安装 blackjack 资源。");
        }
    }

    private CParticleSystem SpawnBlackjackSequenceRoot(
        int playerSlot,
        string effectName,
        Vector position,
        int[] sequences)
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
                {
                    particle.SetTransmitState(player.Slot == playerSlot, player.Slot);
                }
            }

            ApplyBlackjackSequenceState(particle, sequences);
            StartParticleSystem(particle);
            return particle;
        }
        catch
        {
            BeginParticleRemoval(particle, "blackjack-sequence-open-error");
            throw;
        }
    }

    private static void ApplyBlackjackSequenceState(
        CParticleSystem? particle,
        IReadOnlyList<int> sequences)
    {
        if (particle?.IsValidEntity != true)
            return;

        particle.ServerControlPointAssignments[0] = 16;
        particle.ServerControlPoints[0] = new Vector(
            GetSequence(sequences, 0),
            GetSequence(sequences, 1),
            GetSequence(sequences, 2));

        particle.ServerControlPointAssignments[1] = 17;
        particle.ServerControlPoints[1] = new Vector(1000000000f, 1f, 0f);

        particle.ServerControlPointAssignments[2] = 33;
        particle.ServerControlPoints[2] = new Vector(
            0f,
            0f,
            GetSequence(sequences, 3));

        particle.ServerControlPointAssignments[3] = 34;
        particle.ServerControlPoints[3] = new Vector(BlackjackPanelScale, 0f, 0f);

        particle.ServerControlPointAssignmentsUpdated();
        particle.ServerControlPointsUpdated();
    }

    private static float GetSequence(IReadOnlyList<int> sequences, int index)
    {
        return index < sequences.Count ? sequences[index] : BlackjackBlankSequence;
    }

    private static int[] ResolveCardGroupSequences(
        BlackjackGame game,
        bool dealer,
        int groupIndex)
    {
        var hand = dealer ? game.DealerHand : game.PlayerHand;
        var result = Enumerable.Repeat(BlackjackBlankSequence, 4).ToArray();
        var startIndex = groupIndex * 4;

        for (var slot = 0; slot < result.Length; slot++)
        {
            var cardIndex = startIndex + slot;
            if (cardIndex >= hand.Count ||
                cardIndex >= BlackjackGame.MaximumVisibleCardsPerHand)
            {
                continue;
            }

            result[slot] = dealer &&
                cardIndex == 1 &&
                !game.IsDealerHoleRevealed
                    ? BlackjackBackSequence
                    : hand[cardIndex].Sequence;
        }

        return result;
    }

    private static int[] ResolveScoreSequences(BlackjackGame game)
    {
        var dealerScore = game.IsDealerHoleRevealed
            ? game.DealerScore.Total
            : game.VisibleDealerScore.Total;
        return
        [
            Math.Clamp(dealerScore, 0, 31),
            Math.Clamp(game.PlayerScore.Total, 0, 31),
            ResolveStatusSequence(game.Outcome),
            ResolveOutcomeSequence(game.Outcome)
        ];
    }

    private static int[] ResolveOutcomeSequences(BlackjackGame game)
    {
        return
        [
            BlackjackOutcomeHiddenSequence,
            BlackjackOutcomeHiddenSequence,
            BlackjackOutcomeHiddenSequence,
            ResolveOutcomeSequence(game.Outcome)
        ];
    }

    private static int ResolveStatusSequence(BlackjackOutcome outcome)
    {
        return outcome switch
        {
            BlackjackOutcome.Playing => BlackjackPlayingStatusSequence,
            BlackjackOutcome.PlayerBlackjack => BlackjackPlayerBlackjackStatusSequence,
            BlackjackOutcome.PlayerWin or BlackjackOutcome.DealerBust =>
                BlackjackPlayerWinStatusSequence,
            BlackjackOutcome.DealerBlackjack or BlackjackOutcome.DealerWin =>
                BlackjackDealerWinStatusSequence,
            BlackjackOutcome.Push or BlackjackOutcome.BlackjackPush =>
                BlackjackPushStatusSequence,
            BlackjackOutcome.PlayerBust => BlackjackBustStatusSequence,
            _ => BlackjackUnknownScoreSequence
        };
    }

    private static int ResolveOutcomeSequence(BlackjackOutcome outcome)
    {
        return outcome switch
        {
            BlackjackOutcome.PlayerBlackjack =>
                BlackjackOutcomeBlackjackSequence,
            BlackjackOutcome.PlayerWin or BlackjackOutcome.DealerBust =>
                BlackjackOutcomePlayerWinSequence,
            BlackjackOutcome.DealerWin or BlackjackOutcome.DealerBlackjack =>
                BlackjackOutcomeDealerWinSequence,
            BlackjackOutcome.Push or BlackjackOutcome.BlackjackPush =>
                BlackjackOutcomePushSequence,
            BlackjackOutcome.PlayerBust =>
                BlackjackOutcomeBustSequence,
            _ => BlackjackOutcomeHiddenSequence
        };
    }

    private bool TryHandleBlackjackKeyEvent(IOnClientKeyStateChangedEvent @event)
    {
        if (!@event.Pressed ||
            !blackjackSessions.TryGetValue(@event.PlayerId, out var session) ||
            session.Closing)
        {
            return false;
        }

        if (@event.Key == KeyKind.E || @event.Key == KeyKind.Mouse1)
        {
            ActivateBlackjackSelection(session, $"key:{@event.Key}");
            return true;
        }

        if (@event.Key == KeyKind.R || @event.Key == KeyKind.Esc)
        {
            CloseBlackjack(@event.PlayerId, notify: true, reason: $"key:{@event.Key}");
            return true;
        }

        return false;
    }

    private void ActivateBlackjackSelection(BlackjackSession session, string source)
    {
        var now = Environment.TickCount64;
        if (session.HoverIndex < 0 ||
            now - session.LastActivatedAtMs < BlackjackInputDebounceMs)
        {
            return;
        }

        session.LastActivatedAtMs = now;
        var player = Core.PlayerManager.GetPlayer(session.Slot);
        if (player?.IsValid != true)
            return;

        if (!session.Game.IsPlaying)
        {
            if (session.HoverIndex == 0)
            {
                session.Game.StartNewRound();
                ApplyBlackjackGameState(
                    session,
                    BlackjackVisualTransition.NewRound);
                QueueBlackjackAudio(
                    session,
                    BlackjackVisualTransition.NewRound);
                SendBlackjackRoundSummary(player, session.Game, includeControls: false);
                Logger.LogInformation(
                    "BLACKJACK_NEW_ROUND slot={Slot} source={Source}.",
                    session.Slot,
                    source);
            }
            else
            {
                CloseBlackjack(session.Slot, notify: false, reason: $"result-close:{source}");
            }
            return;
        }

        var transition = session.HoverIndex == 0
            ? BlackjackVisualTransition.Hit
            : BlackjackVisualTransition.Stand;
        if (transition == BlackjackVisualTransition.Hit)
        {
            session.Game.Hit();
            ApplyBlackjackGameState(
                session,
                transition);
        }
        else
        {
            session.Game.Stand();
            ApplyBlackjackGameState(
                session,
                transition);
        }

        QueueBlackjackAudio(session, transition);
        SendBlackjackRoundSummary(player, session.Game, includeControls: false);
        Logger.LogInformation(
            "BLACKJACK_ACTION slot={Slot} action={Action} source={Source} playerScore={PlayerScore} dealerScore={DealerScore} outcome={Outcome}.",
            session.Slot,
            session.HoverIndex == 0 ? "hit" : "stand",
            source,
            session.Game.PlayerScore.Total,
            session.Game.DealerScore.Total,
            session.Game.Outcome);
    }

    private void ApplyBlackjackGameState(
        BlackjackSession session,
        BlackjackVisualTransition transition)
    {
        for (var groupIndex = 0; groupIndex < 2; groupIndex++)
        {
            ApplyBlackjackSequenceState(
                session.DealerCardGroups[groupIndex]?.Particle,
                ResolveCardGroupSequences(
                    session.Game,
                    dealer: true,
                    groupIndex));
            ApplyBlackjackSequenceState(
                session.PlayerCardGroups[groupIndex]?.Particle,
                ResolveCardGroupSequences(
                    session.Game,
                    dealer: false,
                    groupIndex));
        }

        ApplyBlackjackSequenceState(
            session.ScoreRoot?.Particle,
            ResolveScoreSequences(session.Game));
        ApplyBlackjackSequenceState(
            session.OutcomeRoot?.Particle,
            ResolveOutcomeSequences(session.Game));
        QueueBlackjackStateAnimations(session, transition);
    }

    private static void QueueBlackjackOpenAnimations(BlackjackSession session)
    {
        var now = Environment.TickCount64;
        QueueBlackjackAnimation(
            session,
            session.Panel,
            now,
            BlackjackPanelOpenAnimationMs,
            BlackjackPanelScale * 0.86f,
            BlackjackPanelScale,
            1f,
            1f,
            0f,
            0.035f,
            0f,
            0f,
            overshoot: false);

        QueueBlackjackHandAnimations(
            session,
            session.DealerCardGroups,
            session.Game.DealerHand.Count,
            now + 100,
            staggerMs: 90);
        QueueBlackjackHandAnimations(
            session,
            session.PlayerCardGroups,
            session.Game.PlayerHand.Count,
            now + 220,
            staggerMs: 90);
        QueueBlackjackScoreAnimation(session, now + 350);
        QueueBlackjackOutcomeAnimation(session, now + 410);
    }

    private static void QueueBlackjackStateAnimations(
        BlackjackSession session,
        BlackjackVisualTransition transition)
    {
        var now = Environment.TickCount64;
        switch (transition)
        {
            case BlackjackVisualTransition.NewRound:
                QueueBlackjackHandAnimations(
                    session,
                    session.DealerCardGroups,
                    session.Game.DealerHand.Count,
                    now + 50,
                    staggerMs: 90);
                QueueBlackjackHandAnimations(
                    session,
                    session.PlayerCardGroups,
                    session.Game.PlayerHand.Count,
                    now + 170,
                    staggerMs: 90);
                QueueBlackjackScoreAnimation(session, now + 300);
                if (session.Game.IsPlaying)
                {
                    ResetBlackjackOutcomeAnimation(session);
                }
                else
                {
                    QueueBlackjackOutcomeAnimation(session, now + 360);
                }
                break;

            case BlackjackVisualTransition.Hit:
            {
                var groupIndex = Math.Clamp(
                    (session.Game.PlayerHand.Count - 1) / 4,
                    0,
                    session.PlayerCardGroups.Length - 1);
                QueueBlackjackAnimation(
                    session,
                    session.PlayerCardGroups[groupIndex],
                    now,
                    BlackjackCardDealAnimationMs,
                    BlackjackPanelScale * 0.76f,
                    BlackjackPanelScale,
                    0.15f,
                    1f,
                    0.24f,
                    0.05f,
                    0f,
                    0f,
                    overshoot: true);

                if (!session.Game.IsPlaying)
                {
                    QueueBlackjackHandAnimations(
                        session,
                        session.DealerCardGroups,
                        session.Game.DealerHand.Count,
                        now + 120,
                        staggerMs: 90);
                    QueueBlackjackScoreAnimation(session, now + 260);
                    QueueBlackjackOutcomeAnimation(session, now + 330);
                }
                else
                {
                    QueueBlackjackScoreAnimation(session, now + 100);
                }
                break;
            }

            case BlackjackVisualTransition.Stand:
                QueueBlackjackHandAnimations(
                    session,
                    session.DealerCardGroups,
                    session.Game.DealerHand.Count,
                    now + 40,
                    staggerMs: 110);
                QueueBlackjackScoreAnimation(session, now + 280);
                QueueBlackjackOutcomeAnimation(session, now + 350);
                break;
        }
    }

    private static void QueueBlackjackHandAnimations(
        BlackjackSession session,
        IReadOnlyList<BlackjackParticleRef?> groups,
        int cardCount,
        long startAtMs,
        int staggerMs)
    {
        var visibleGroups = Math.Clamp(
            (cardCount + 3) / 4,
            0,
            groups.Count);
        for (var groupIndex = 0; groupIndex < visibleGroups; groupIndex++)
        {
            QueueBlackjackAnimation(
                session,
                groups[groupIndex],
                startAtMs + (groupIndex * staggerMs),
                BlackjackCardDealAnimationMs,
                BlackjackPanelScale * 0.76f,
                BlackjackPanelScale,
                0f,
                1f,
                0.28f,
                0.07f,
                0f,
                0f,
                overshoot: true);
        }
    }

    private static void QueueBlackjackScoreAnimation(
        BlackjackSession session,
        long startAtMs)
    {
        QueueBlackjackAnimation(
            session,
            session.ScoreRoot,
            startAtMs,
            BlackjackScoreAnimationMs,
            BlackjackPanelScale * 0.82f,
            BlackjackPanelScale,
            0f,
            1f,
            0f,
            0.04f,
            0f,
            0f,
            overshoot: true);
    }

    private static void ResetBlackjackOutcomeAnimation(BlackjackSession session)
    {
        if (session.OutcomeRoot?.Particle?.IsValidEntity != true)
            return;

        session.Animations.RemoveAll(animation =>
            ReferenceEquals(animation.ParticleRef, session.OutcomeRoot));
        ApplyBlackjackAnimationFrame(
            session.OutcomeRoot.Particle,
            BlackjackPanelScale,
            1f,
            0f,
            0f);
    }

    private static void QueueBlackjackOutcomeAnimation(
        BlackjackSession session,
        long startAtMs)
    {
        if (session.Game.IsPlaying ||
            session.OutcomeRoot?.Particle?.IsValidEntity != true)
        {
            return;
        }

        session.Animations.RemoveAll(animation =>
            ReferenceEquals(animation.ParticleRef, session.OutcomeRoot));
        var isCelebration = session.Game.Outcome is
            BlackjackOutcome.PlayerBlackjack or
            BlackjackOutcome.PlayerWin or
            BlackjackOutcome.DealerBust;
        var isDefeat = session.Game.Outcome is
            BlackjackOutcome.DealerBlackjack or
            BlackjackOutcome.DealerWin or
            BlackjackOutcome.PlayerBust;

        if (isCelebration)
        {
            QueueBlackjackAnimation(
                session,
                session.OutcomeRoot,
                startAtMs,
                330,
                BlackjackPanelScale * 0.42f,
                BlackjackPanelScale * 1.10f,
                0f,
                1f,
                0f,
                0.10f,
                0f,
                -0.025f,
                overshoot: true,
                replaceExisting: false);
            QueueBlackjackAnimation(
                session,
                session.OutcomeRoot,
                startAtMs + 330,
                170,
                BlackjackPanelScale * 1.10f,
                BlackjackPanelScale,
                1f,
                1f,
                0f,
                -0.025f,
                0f,
                0f,
                overshoot: false,
                replaceExisting: false);
            return;
        }

        if (isDefeat)
        {
            QueueBlackjackAnimation(
                session,
                session.OutcomeRoot,
                startAtMs,
                220,
                BlackjackPanelScale * 0.90f,
                BlackjackPanelScale,
                0f,
                1f,
                0.055f,
                -0.055f,
                -0.025f,
                0.012f,
                overshoot: false,
                replaceExisting: false);
            QueueBlackjackAnimation(
                session,
                session.OutcomeRoot,
                startAtMs + 220,
                70,
                BlackjackPanelScale,
                BlackjackPanelScale,
                1f,
                1f,
                -0.025f,
                0.012f,
                0.020f,
                0.006f,
                overshoot: false,
                replaceExisting: false);
            QueueBlackjackAnimation(
                session,
                session.OutcomeRoot,
                startAtMs + 290,
                70,
                BlackjackPanelScale,
                BlackjackPanelScale,
                1f,
                1f,
                0.020f,
                0.006f,
                -0.012f,
                0.002f,
                overshoot: false,
                replaceExisting: false);
            QueueBlackjackAnimation(
                session,
                session.OutcomeRoot,
                startAtMs + 360,
                100,
                BlackjackPanelScale,
                BlackjackPanelScale,
                1f,
                1f,
                -0.012f,
                0.002f,
                0f,
                0f,
                overshoot: false,
                replaceExisting: false);
            return;
        }

        QueueBlackjackAnimation(
            session,
            session.OutcomeRoot,
            startAtMs,
            300,
            BlackjackPanelScale * 0.84f,
            BlackjackPanelScale,
            0f,
            1f,
            0f,
            0.04f,
            0f,
            0f,
            overshoot: true,
            replaceExisting: false);
    }

    private static void QueueBlackjackAnimation(
        BlackjackSession session,
        BlackjackParticleRef? particleRef,
        long startAtMs,
        long durationMs,
        float fromScale,
        float toScale,
        float fromAlpha,
        float toAlpha,
        float fromX,
        float fromY,
        float toX,
        float toY,
        bool overshoot,
        bool replaceExisting = true)
    {
        if (particleRef?.Particle?.IsValidEntity != true)
            return;

        if (replaceExisting)
        {
            session.Animations.RemoveAll(animation =>
                ReferenceEquals(animation.ParticleRef, particleRef));
        }
        var animation = new BlackjackOverlayAnimation(
            particleRef,
            startAtMs,
            durationMs,
            fromScale,
            toScale,
            fromAlpha,
            toAlpha,
            fromX,
            fromY,
            toX,
            toY,
            overshoot);
        session.Animations.Add(animation);
        ApplyBlackjackAnimationFrame(
            particleRef.Particle,
            fromScale,
            fromAlpha,
            fromX,
            fromY);
    }

    private static void TickBlackjackAnimations(
        BlackjackSession session,
        long now)
    {
        for (var index = 0; index < session.Animations.Count;)
        {
            var animation = session.Animations[index];
            var particle = animation.ParticleRef.Particle;
            if (particle?.IsValidEntity != true)
            {
                session.Animations.RemoveAt(index);
                continue;
            }
            if (now < animation.StartAtMs)
            {
                index++;
                continue;
            }

            var progress = Math.Clamp(
                (float)(now - animation.StartAtMs) / animation.DurationMs,
                0f,
                1f);
            var eased = 1f - MathF.Pow(1f - progress, 3f);
            var scaleProgress = animation.Overshoot
                ? EaseOutBack(progress)
                : eased;
            ApplyBlackjackAnimationFrame(
                particle,
                Lerp(animation.FromScale, animation.ToScale, scaleProgress),
                Lerp(animation.FromAlpha, animation.ToAlpha, eased),
                Lerp(animation.FromX, animation.ToX, eased),
                Lerp(animation.FromY, animation.ToY, eased));

            if (progress >= 1f)
            {
                session.Animations.RemoveAt(index);
                continue;
            }

            index++;
        }
    }

    private static void QueueBlackjackAudio(
        BlackjackSession session,
        BlackjackVisualTransition transition)
    {
        var now = Environment.TickCount64;
        session.SoundCues.Clear();

        switch (transition)
        {
            case BlackjackVisualTransition.NewRound:
                QueueBlackjackSound(session, BlackjackShuffleSound, now);
                QueueBlackjackSound(session, BlackjackCardSound, now + 100);
                QueueBlackjackSound(session, BlackjackCardSound, now + 190);
                QueueBlackjackSound(session, BlackjackCardSound, now + 280);
                QueueBlackjackSound(session, BlackjackCardSound, now + 370);
                QueueBlackjackOutcomeSound(session, now + 620);
                break;

            case BlackjackVisualTransition.Hit:
                QueueBlackjackSound(session, BlackjackCardSound, now);
                if (!session.Game.IsPlaying &&
                    session.Game.Outcome != BlackjackOutcome.PlayerBust)
                {
                    QueueBlackjackDealerAudio(session, now + 120);
                }
                else
                {
                    QueueBlackjackOutcomeSound(session, now + 360);
                }
                break;

            case BlackjackVisualTransition.Stand:
                QueueBlackjackDealerAudio(session, now);
                break;
        }
    }

    private static void QueueBlackjackDealerAudio(
        BlackjackSession session,
        long startAtMs)
    {
        QueueBlackjackSound(session, BlackjackDealerTurnSound, startAtMs);
        var dealerCardSounds = Math.Max(
            1,
            session.Game.DealerHand.Count - 1);
        for (var index = 0; index < dealerCardSounds; index++)
        {
            QueueBlackjackSound(
                session,
                BlackjackCardSound,
                startAtMs + 120 + (index * 110));
        }

        QueueBlackjackOutcomeSound(
            session,
            startAtMs + 380 + (dealerCardSounds * 110));
    }

    private static void QueueBlackjackOutcomeSound(
        BlackjackSession session,
        long playAtMs)
    {
        var soundPath = session.Game.Outcome switch
        {
            BlackjackOutcome.PlayerBlackjack => BlackjackPlayerNaturalSound,
            BlackjackOutcome.DealerBlackjack => BlackjackDealerNaturalSound,
            BlackjackOutcome.BlackjackPush => BlackjackPushSound,
            BlackjackOutcome.PlayerBust => BlackjackLoseSound,
            BlackjackOutcome.DealerBust => BlackjackWinSound,
            BlackjackOutcome.PlayerWin => BlackjackWinSound,
            BlackjackOutcome.DealerWin => BlackjackLoseSound,
            BlackjackOutcome.Push => BlackjackPushSound,
            _ => null
        };
        if (soundPath is not null)
        {
            QueueBlackjackSound(session, soundPath, playAtMs);
        }
    }

    private static void QueueBlackjackSound(
        BlackjackSession session,
        string soundPath,
        long playAtMs)
    {
        session.SoundCues.Add(new BlackjackSoundCue(soundPath, playAtMs));
    }

    private void TickBlackjackSoundCues(
        BlackjackSession session,
        IPlayer player,
        long now)
    {
        for (var index = 0; index < session.SoundCues.Count;)
        {
            var cue = session.SoundCues[index];
            if (now < cue.PlayAtMs)
            {
                index++;
                continue;
            }

            PlayMenuSound(player, cue.SoundPath);
            session.SoundCues.RemoveAt(index);
        }
    }

    private static void ApplyBlackjackAnimationFrame(
        CParticleSystem particle,
        float scale,
        float alpha,
        float x,
        float y)
    {
        if (!particle.IsValidEntity)
            return;

        var controlPoint17 = particle.ServerControlPoints[1];
        particle.ServerControlPoints[1] = new Vector(
            controlPoint17.X,
            Math.Clamp(alpha, 0f, 1f),
            controlPoint17.Z);

        var controlPoint33 = particle.ServerControlPoints[2];
        particle.ServerControlPoints[2] = new Vector(
            x,
            y,
            controlPoint33.Z);

        var controlPoint34 = particle.ServerControlPoints[3];
        particle.ServerControlPoints[3] = new Vector(
            Math.Max(scale, 0.001f),
            controlPoint34.Y,
            controlPoint34.Z);
        particle.ServerControlPointsUpdated();
    }

    private static float EaseOutBack(float value)
    {
        const float c1 = 1.35f;
        const float c3 = c1 + 1f;
        var offset = value - 1f;
        return 1f + (c3 * offset * offset * offset) +
            (c1 * offset * offset);
    }

    private static float Lerp(float from, float to, float amount) =>
        from + ((to - from) * amount);

    private void SendBlackjackRoundSummary(
        IPlayer player,
        BlackjackGame game,
        bool includeControls)
    {
        var dealer = game.IsDealerHoleRevealed
            ? DescribeHand(game.DealerHand)
            : $"{game.DealerHand[0].ShortName} ??";
        var result = game.Outcome switch
        {
            BlackjackOutcome.Playing => "继续要牌或停牌。",
            BlackjackOutcome.PlayerBlackjack => "Blackjack，你赢了！",
            BlackjackOutcome.DealerBlackjack => "庄家 Blackjack。",
            BlackjackOutcome.BlackjackPush => "双方 Blackjack，平局。",
            BlackjackOutcome.PlayerBust => "爆牌，庄家获胜。",
            BlackjackOutcome.DealerBust => "庄家爆牌，你赢了！",
            BlackjackOutcome.PlayerWin => "你赢了！",
            BlackjackOutcome.DealerWin => "庄家获胜。",
            BlackjackOutcome.Push => "同点，平局。",
            _ => string.Empty
        };

        player.SendChat(
            $"[21点] 庄家: {dealer} | 你: {DescribeHand(game.PlayerHand)} ({game.PlayerScore.Total})。{result}");
        if (includeControls)
        {
            player.SendChat(
                "[21点] 移动鼠标到下方按钮；E / 左键确认，R / Esc 关闭。结算后左键位新一局、右键位关闭。");
        }
    }

    private static string DescribeHand(IReadOnlyList<BlackjackCard> hand)
    {
        return string.Join(' ', hand.Select(card => card.ShortName));
    }

    private void TickBlackjackDemos()
    {
        if (blackjackSessions.Count == 0)
            return;

        blackjackTickSnapshot.Clear();
        foreach (var entry in blackjackSessions)
        {
            blackjackTickSnapshot.Add(entry);
        }

        foreach (var (slot, session) in blackjackTickSnapshot)
        {
            if (!blackjackSessions.TryGetValue(slot, out var currentSession) ||
                !ReferenceEquals(currentSession, session))
            {
                continue;
            }

            try
            {
                TickBlackjack(slot, session);
            }
            catch (Exception ex)
            {
                Logger.LogWarning(
                    ex,
                    "Blackjack tick failed for slot {Slot}; closing session.",
                    slot);
                CloseBlackjack(slot, notify: false, reason: "tick-error");
            }
        }
    }

    private void TickBlackjack(int slot, BlackjackSession session)
    {
        var player = Core.PlayerManager.GetPlayer(slot);
        if (player?.IsValid != true ||
            !player.IsAlive ||
            player.PlayerPawn?.IsValid != true)
        {
            CloseBlackjack(slot, notify: false, reason: "invalid-player");
            return;
        }

        if (session.Particles.Any(reference => reference.Particle?.IsValidEntity != true))
        {
            CloseBlackjack(slot, notify: false, reason: "invalid-particle");
            return;
        }

        var now = Environment.TickCount64;
        TickBlackjackAnimations(session, now);
        TickBlackjackSoundCues(session, player, now);
        UpdateBlackjackCursor(session, player);

        if (now - session.LastTransmitRefreshAtMs >=
            RuntimeConfig.Network.TransmitRefreshIntervalMs)
        {
            ApplyBlackjackTransmit(session);
        }
    }

    private void UpdateBlackjackCursor(BlackjackSession session, IPlayer player)
    {
        if (!TryGetViewPose(player, out _, out var viewAngles))
            return;

        var yawDelta = Math.Clamp(
            NormalizeAngleDelta(viewAngles.Yaw - session.LastViewAngles.Yaw),
            -12f,
            12f);
        var pitchDelta = Math.Clamp(
            NormalizeAngleDelta(viewAngles.Pitch - session.LastViewAngles.Pitch),
            -12f,
            12f);
        session.LastViewAngles = viewAngles;

        var nextX = Math.Clamp(
            session.CursorX - (yawDelta * BlackjackCursorSensitivity),
            -BlackjackCursorXLimit,
            BlackjackCursorXLimit);
        var nextY = Math.Clamp(
            session.CursorY - (pitchDelta * BlackjackCursorSensitivity),
            -BlackjackCursorYLimit,
            BlackjackCursorYLimit);
        var nextHover = ComputeBlackjackHover(nextX, nextY);

        if (MathF.Abs(nextX - session.CursorX) < 0.001f &&
            MathF.Abs(nextY - session.CursorY) < 0.001f &&
            nextHover == session.HoverIndex)
        {
            return;
        }

        var hoverChanged = nextHover != session.HoverIndex;
        session.CursorX = nextX;
        session.CursorY = nextY;
        session.HoverIndex = nextHover;
        ApplyBlackjackHudState(session);

        if (hoverChanged && nextHover >= 0)
        {
            PlayMenuSound(player, BlackjackHoverSound);
        }
    }

    private static int ComputeBlackjackHover(float cursorX, float cursorY)
    {
        if (cursorY > BlackjackButtonRowMaximumY)
            return -1;

        if (cursorX <= -BlackjackButtonInnerEdgeX)
            return 0;
        if (cursorX >= BlackjackButtonInnerEdgeX)
            return 1;
        return -1;
    }

    private static void ApplyBlackjackHudState(BlackjackSession session)
    {
        var root = session.Panel?.Particle;
        if (root?.IsValidEntity != true)
            return;

        if (session.CursorX != session.SentCursorX)
        {
            var controlPoint33 = root.ServerControlPoints[2];
            root.ServerControlPoints[2] = new Vector(
                controlPoint33.X,
                controlPoint33.Y,
                session.CursorX);
            session.SentCursorX = session.CursorX;
        }

        if (session.CursorY != session.SentCursorY ||
            session.HoverIndex != session.SentHoverIndex)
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

    private void ApplyBlackjackTransmit(BlackjackSession session)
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
                {
                    particle.SetTransmitState(visible, player.Slot);
                }
            }
        }

        session.LastTransmitRefreshAtMs = Environment.TickCount64;
    }

    private void OnBlackjackClientConnected(IOnClientConnectedEvent @event)
    {
        foreach (var session in blackjackSessions.Values)
        {
            var visible = @event.PlayerId == session.Slot;
            foreach (var reference in session.Particles)
            {
                var particle = reference.Particle;
                if (particle?.IsValidEntity == true)
                {
                    particle.SetTransmitState(visible, @event.PlayerId);
                }
            }
        }
    }

    private void OnBlackjackClientDisconnected(IOnClientDisconnectedEvent @event)
    {
        blackjackChatToggleAtMs.Remove(@event.PlayerId);
        CloseBlackjack(@event.PlayerId, notify: false, reason: "disconnect");
    }

    private void CloseAllBlackjackDemos(string reason)
    {
        foreach (var slot in blackjackSessions.Keys.ToArray())
        {
            CloseBlackjack(slot, notify: false, reason);
        }
    }

    private void CloseBlackjack(int slot, bool notify, string reason)
    {
        if (!blackjackSessions.Remove(slot, out var session))
            return;

        session.Closing = true;
        RemoveBlackjackParticles(session, reason);

        var player = Core.PlayerManager.GetPlayer(slot);
        if (player?.IsValid == true)
        {
            PlayMenuSound(player, CloseSound);
            if (notify)
            {
                player.SendChat("[21点] 游戏已关闭。");
            }
        }

        Logger.LogInformation(
            "BLACKJACK_CLOSE slot={Slot} reason={Reason}.",
            slot,
            reason);
    }

    private void RemoveBlackjackParticles(BlackjackSession session, string reason)
    {
        foreach (var reference in session.Particles)
        {
            BeginParticleRemoval(
                reference.Particle,
                $"blackjack-close:{reason}");
        }
    }

    private sealed class BlackjackSession(
        int slot,
        QAngle viewAngles,
        BlackjackGame game)
    {
        public int Slot { get; } = slot;
        public BlackjackGame Game { get; } = game;
        public List<BlackjackParticleRef> Particles { get; } = [];
        public BlackjackParticleRef? Panel { get; set; }
        public BlackjackParticleRef?[] DealerCardGroups { get; } = new BlackjackParticleRef?[2];
        public BlackjackParticleRef?[] PlayerCardGroups { get; } = new BlackjackParticleRef?[2];
        public BlackjackParticleRef? ScoreRoot { get; set; }
        public BlackjackParticleRef? OutcomeRoot { get; set; }
        public List<BlackjackOverlayAnimation> Animations { get; } = [];
        public List<BlackjackSoundCue> SoundCues { get; } = [];
        public QAngle LastViewAngles { get; set; } = viewAngles;
        public float CursorX { get; set; }
        public float CursorY { get; set; }
        public int HoverIndex { get; set; }
        public float SentCursorX { get; set; }
        public float SentCursorY { get; set; }
        public int SentHoverIndex { get; set; } = -1;
        public long LastActivatedAtMs { get; set; }
        public long LastTransmitRefreshAtMs { get; set; }
        public bool Closing { get; set; }

        public BlackjackParticleRef Track(CHandle<CParticleSystem> handle)
        {
            var reference = new BlackjackParticleRef(handle);
            Particles.Add(reference);
            return reference;
        }
    }

    private sealed class BlackjackParticleRef(CHandle<CParticleSystem> handle)
    {
        public CHandle<CParticleSystem> Handle { get; } = handle;
        public CParticleSystem? Particle => Handle.Value;
    }

    private sealed record BlackjackOverlayAnimation(
        BlackjackParticleRef ParticleRef,
        long StartAtMs,
        long DurationMs,
        float FromScale,
        float ToScale,
        float FromAlpha,
        float ToAlpha,
        float FromX,
        float FromY,
        float ToX,
        float ToY,
        bool Overshoot);

    private sealed record BlackjackSoundCue(
        string SoundPath,
        long PlayAtMs);

    private enum BlackjackVisualTransition
    {
        NewRound,
        Hit,
        Stand
    }

    private sealed class BlackjackGame(Random random)
    {
        public const int MaximumVisibleCardsPerHand = 8;

        private readonly Random random = random;
        private readonly List<BlackjackCard> deck = [];
        private int drawIndex;

        public List<BlackjackCard> PlayerHand { get; } = [];
        public List<BlackjackCard> DealerHand { get; } = [];
        public BlackjackOutcome Outcome { get; private set; } = BlackjackOutcome.Playing;
        public bool IsPlaying => Outcome == BlackjackOutcome.Playing;
        public bool IsDealerHoleRevealed => !IsPlaying;
        public BlackjackScore PlayerScore => Evaluate(PlayerHand);
        public BlackjackScore DealerScore => Evaluate(DealerHand);
        public BlackjackScore VisibleDealerScore =>
            DealerHand.Count == 0
                ? default
                : Evaluate([DealerHand[0]]);

        public void StartNewRound()
        {
            BuildAndShuffleDeck();
            PlayerHand.Clear();
            DealerHand.Clear();
            Outcome = BlackjackOutcome.Playing;

            PlayerHand.Add(Draw());
            DealerHand.Add(Draw());
            PlayerHand.Add(Draw());
            DealerHand.Add(Draw());

            var playerBlackjack = PlayerScore.Total == 21;
            var dealerBlackjack = DealerScore.Total == 21;
            if (playerBlackjack && dealerBlackjack)
            {
                Outcome = BlackjackOutcome.BlackjackPush;
            }
            else if (playerBlackjack)
            {
                Outcome = BlackjackOutcome.PlayerBlackjack;
            }
            else if (dealerBlackjack)
            {
                Outcome = BlackjackOutcome.DealerBlackjack;
            }
        }

        public void Hit()
        {
            if (!IsPlaying)
                return;

            PlayerHand.Add(Draw());
            var score = PlayerScore.Total;
            if (score > 21)
            {
                Outcome = BlackjackOutcome.PlayerBust;
            }
            else if (score == 21)
            {
                ResolveDealer();
            }
        }

        public void Stand()
        {
            if (IsPlaying)
            {
                ResolveDealer();
            }
        }

        private void ResolveDealer()
        {
            while (DealerScore.Total < 17)
            {
                DealerHand.Add(Draw());
            }

            var dealerTotal = DealerScore.Total;
            var playerTotal = PlayerScore.Total;
            Outcome = dealerTotal > 21
                ? BlackjackOutcome.DealerBust
                : playerTotal > dealerTotal
                    ? BlackjackOutcome.PlayerWin
                    : playerTotal < dealerTotal
                        ? BlackjackOutcome.DealerWin
                        : BlackjackOutcome.Push;
        }

        private void BuildAndShuffleDeck()
        {
            deck.Clear();
            drawIndex = 0;
            foreach (var suit in Enum.GetValues<BlackjackSuit>())
            {
                for (var rank = 1; rank <= 13; rank++)
                {
                    deck.Add(new BlackjackCard(rank, suit));
                }
            }

            for (var index = deck.Count - 1; index > 0; index--)
            {
                var swapIndex = random.Next(index + 1);
                (deck[index], deck[swapIndex]) = (deck[swapIndex], deck[index]);
            }
        }

        private BlackjackCard Draw()
        {
            if (drawIndex >= deck.Count)
            {
                throw new InvalidOperationException("The blackjack deck is empty.");
            }

            return deck[drawIndex++];
        }

        private static BlackjackScore Evaluate(IReadOnlyList<BlackjackCard> hand)
        {
            var total = 0;
            var aces = 0;
            foreach (var card in hand)
            {
                if (card.Rank == 1)
                {
                    aces++;
                    total += 11;
                }
                else
                {
                    total += Math.Min(card.Rank, 10);
                }
            }

            var isSoft = aces > 0;
            while (total > 21 && aces > 0)
            {
                total -= 10;
                aces--;
            }

            return new BlackjackScore(total, isSoft && aces > 0);
        }
    }

    private readonly record struct BlackjackCard(int Rank, BlackjackSuit Suit)
    {
        public int Sequence => ((int)Suit * 13) + (Rank - 1);

        public string ShortName
        {
            get
            {
                var rank = Rank switch
                {
                    1 => "A",
                    11 => "J",
                    12 => "Q",
                    13 => "K",
                    _ => Rank.ToString()
                };
                var suit = Suit switch
                {
                    BlackjackSuit.Clubs => "♣",
                    BlackjackSuit.Diamonds => "♦",
                    BlackjackSuit.Hearts => "♥",
                    BlackjackSuit.Spades => "♠",
                    _ => "?"
                };
                return rank + suit;
            }
        }
    }

    private readonly record struct BlackjackScore(int Total, bool IsSoft);

    private enum BlackjackSuit
    {
        Clubs,
        Diamonds,
        Hearts,
        Spades
    }

    private enum BlackjackOutcome
    {
        Playing,
        PlayerBlackjack,
        DealerBlackjack,
        BlackjackPush,
        PlayerBust,
        DealerBust,
        PlayerWin,
        DealerWin,
        Push
    }
}
