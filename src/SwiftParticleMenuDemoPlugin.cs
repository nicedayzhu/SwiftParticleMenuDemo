using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Primitives;
using System.Text.Json;
using SwiftlyS2.Shared;
using SwiftlyS2.Shared.Commands;
using SwiftlyS2.Shared.EntitySystem;
using SwiftlyS2.Shared.Events;
using SwiftlyS2.Shared.GameHooks;
using SwiftlyS2.Shared.Misc;
using SwiftlyS2.Shared.Natives;
using SwiftlyS2.Shared.Players;
using SwiftlyS2.Shared.Plugins;
using SwiftlyS2.Shared.SchemaDefinitions;

namespace SwiftParticleMenuDemo;

[PluginMetadata(
    Id = "swift_particle_menu_demo",
    Version = "1.11.0-runtime-config",
    Name = "Swift Particle Menu Demo",
    Author = "SkinTools",
    Description = "Image particle screen-locked menu proof of concept using info_particle_system.",
    MinimumAPIVersion = "1.1.0"
)]
public sealed partial class SwiftParticleMenuDemoPlugin(ISwiftlyCore core) : BasePlugin(core)
{
    private const int ItemCount = 6;
    // Cursor input lives in logical row space. Rendering converts it once to
    // Source 2's normalized center-offset coordinates from the same 1024px
    // canvas constants used by the asset generator.
    private const float HudCanvasHalfSize = 512f;
    private const float HudFirstRowCenterTextureY = 359f;
    private const float HudRowTextureSpacing = 90f;
    private const float HudRowRendererSpacing = -(HudRowTextureSpacing / HudCanvasHalfSize);
    private const float HudCursorRowMin = -0.5f;
    private const float HudCursorRowMax = ItemCount - 0.5f;
    private const ulong MenuCandidateButtonBits = ulong.MaxValue << 20;
    private const string RuntimeConfigFileName = "config.jsonc";
    private const string RuntimeConfigSectionName = "ParticleMenu";

    private const string HoverParticle = "particles/ui/annotation/ui_annotation_aim.vpcf";
    private const string SelectParticle = "particles/generic_fx/fx_sparks.vpcf";
    private const string OpenParticle = "particles/overhead_icon_fx/player_ping.vpcf";
    private const string OpenSound = "sounds/ui/buttonrollover.vsnd";
    private const string SelectSound = "sounds/ui/buttonclick.vsnd";
    private const string CloseSound = "sounds/ui/buttonclickrelease.vsnd";
    private const string BuiltinItemParticle = "particles/ui/ui_mainmenu_nav_hover.vpcf";
    private const string BuiltinHighlightParticle = "particles/ui/xpshop/xpshop_panel_select.vpcf";
    private const string CustomHeaderParticle = "particles/swift_particle_menu/menu_header.vpcf";
    private const string CustomPanelParticle = "particles/swift_particle_menu/menu_panel.vpcf";
    private const string CustomRootParticle = "particles/swift_particle_menu/menu_hud_root.vpcf";
    private const string CustomShellParticle = "particles/swift_particle_menu/menu_shell.vpcf";
    private const string CustomHighlightParticle = "particles/swift_particle_menu/menu_highlight.vpcf";
    private const string CustomCursorParticle = "particles/swift_particle_menu/menu_cursor.vpcf";
    private const string PreviewParticle = "particles/swift_particle_menu/menu_item_1_preview.vpcf";
    private const string OverlayTestParticle = "particles/swift_particle_menu/menu_item_1_overlay_lifetime_test.vpcf";

    private static readonly string[] DefaultLabels =
    [
        "Inventory",
        "Loadout",
        "Market",
        "Craft",
        "Settings",
        "Close"
    ];

    private static readonly string[] CustomItemParticles =
    [
        "particles/swift_particle_menu/menu_item_1.vpcf",
        "particles/swift_particle_menu/menu_item_2.vpcf",
        "particles/swift_particle_menu/menu_item_3.vpcf",
        "particles/swift_particle_menu/menu_item_4.vpcf",
        "particles/swift_particle_menu/menu_item_5.vpcf",
        "particles/swift_particle_menu/menu_item_6.vpcf"
    ];

    private static readonly string[] ClientSlotBindShimCommands =
    [
        @"bind 1 ""slot1; swift_particle_menu_select 1""",
        @"bind 2 ""slot2; swift_particle_menu_select 2""",
        @"bind 3 ""slot3; swift_particle_menu_select 3""",
        @"bind 4 ""slot4; swift_particle_menu_select 4""",
        @"bind 5 ""slot5; swift_particle_menu_select 5""",
        @"bind 6 ""slot6; swift_particle_menu_select 6"""
    ];

    private static readonly string[] DefaultClientSlotBindCommands =
    [
        "bind 1 slot1",
        "bind 2 slot2",
        "bind 3 slot3",
        "bind 4 slot4",
        "bind 5 slot5",
        "bind 6 slot6"
    ];

    private static readonly HashSet<string> PrimaryWeaponClassNames = new(StringComparer.OrdinalIgnoreCase)
    {
        "weapon_ak47",
        "weapon_aug",
        "weapon_awp",
        "weapon_bizon",
        "weapon_famas",
        "weapon_g3sg1",
        "weapon_galilar",
        "weapon_m249",
        "weapon_m4a1",
        "weapon_m4a1_silencer",
        "weapon_mac10",
        "weapon_mag7",
        "weapon_mp5sd",
        "weapon_mp7",
        "weapon_mp9",
        "weapon_negev",
        "weapon_nova",
        "weapon_p90",
        "weapon_sawedoff",
        "weapon_scar20",
        "weapon_sg556",
        "weapon_ssg08",
        "weapon_ump45",
        "weapon_xm1014"
    };

    private static readonly HashSet<string> SecondaryWeaponClassNames = new(StringComparer.OrdinalIgnoreCase)
    {
        "weapon_cz75a",
        "weapon_deagle",
        "weapon_elite",
        "weapon_fiveseven",
        "weapon_glock",
        "weapon_hkp2000",
        "weapon_p250",
        "weapon_revolver",
        "weapon_tec9",
        "weapon_usp_silencer"
    };

    private static readonly HashSet<string> UtilityWeaponClassNames = new(StringComparer.OrdinalIgnoreCase)
    {
        "weapon_decoy",
        "weapon_flashbang",
        "weapon_incgrenade",
        "weapon_molotov",
        "weapon_smokegrenade"
    };

    private static readonly string[] PrecacheResources =
    [
        PreviewParticle,
        OverlayTestParticle,
        CustomHeaderParticle,
        CustomPanelParticle,
        CustomRootParticle,
        CustomShellParticle,
        ..CustomItemParticles,
        CustomHighlightParticle,
        CustomCursorParticle,
        BuiltinItemParticle,
        BuiltinHighlightParticle,
        HoverParticle,
        SelectParticle,
        OpenParticle
    ];

    private readonly Dictionary<int, MenuSession> sessions = [];
    private readonly Dictionary<int, long> chatOpenAtMs = [];
    private Guid? clientCommandHookId;
    private Guid? clientChatHookId;
    private IDisposable? configReloadSubscription;
    private string[] labels = DefaultLabels.ToArray();
    private volatile ParticleMenuPluginConfig runtimeConfig = ParticleMenuPluginConfig.Normalize(null);

    private ParticleMenuPluginConfig RuntimeConfig => runtimeConfig;

    private ILogger<SwiftParticleMenuDemoPlugin> Logger =>
        Core.LoggerFactory.CreateLogger<SwiftParticleMenuDemoPlugin>();

    public override void Load(bool hotReload)
    {
        InitializeRuntimeConfiguration();
        labels = LoadMenuLabels();
        Core.Event.OnPrecacheResource += OnPrecacheResource;
        Core.Event.OnTick += OnTick;
        Core.Event.OnClientKeyStateChanged += OnClientKeyStateChanged;
        clientCommandHookId = Core.Command.HookClientCommand(OnClientCommand);
        clientChatHookId = Core.Command.HookClientChat(OnClientChat);
        Logger.LogInformation(
            "SwiftParticleMenuDemo loaded. Tests: swift_particle_menu_test, swift_particle_menu_overlay_test [x] [y] [scale]. Menu: swift_particle_menu, pmenu, swift_particle_menu_close, swift_particle_menu_select <1-6>");
    }

    public override void Unload()
    {
        configReloadSubscription?.Dispose();
        configReloadSubscription = null;
        Core.Event.OnPrecacheResource -= OnPrecacheResource;
        Core.Event.OnTick -= OnTick;
        Core.Event.OnClientKeyStateChanged -= OnClientKeyStateChanged;

        if (clientCommandHookId is { } hookId)
        {
            Core.Command.UnhookClientCommand(hookId);
            clientCommandHookId = null;
        }

        if (clientChatHookId is { } chatHookId)
        {
            Core.Command.UnhookClientChat(chatHookId);
            clientChatHookId = null;
        }

        foreach (var slot in sessions.Keys.ToArray())
        {
            CloseSession(slot, notify: false, reason: "unload");
        }
    }

    private void InitializeRuntimeConfiguration()
    {
        _ = Core.Configuration
            .InitializeJsonWithModel<ParticleMenuPluginConfig>(RuntimeConfigFileName, RuntimeConfigSectionName)
            .Configure(builder =>
                builder.AddJsonFile(RuntimeConfigFileName, optional: false, reloadOnChange: true));

        ReloadRuntimeConfiguration();
        configReloadSubscription?.Dispose();
        configReloadSubscription = ChangeToken.OnChange(
            () => Core.Configuration.Manager.GetReloadToken(),
            ReloadRuntimeConfiguration);
    }

    private void ReloadRuntimeConfiguration()
    {
        try
        {
            var configured = Core.Configuration.Manager
                .GetSection(RuntimeConfigSectionName)
                .Get<ParticleMenuPluginConfig>();
            var normalized = ParticleMenuPluginConfig.Normalize(configured);
            runtimeConfig = normalized;

            Logger.LogInformation(
                "Particle menu config loaded from {Path}: cursor interval={CursorInterval}ms, X step={CursorXStep:F4}, row step={CursorRowStep:F3}.",
                Core.Configuration.GetConfigPath(RuntimeConfigFileName),
                normalized.Network.CursorSyncIntervalMs,
                normalized.Network.CursorXStep,
                normalized.Network.CursorRowStep);
        }
        catch (Exception ex)
        {
            Logger.LogWarning(
                ex,
                "Failed to reload particle menu config from {Path}; keeping the previous validated settings.",
                Core.Configuration.GetConfigPath(RuntimeConfigFileName));
        }
    }

    private void OnPrecacheResource(IOnPrecacheResourceEvent @event)
    {
        foreach (var resource in PrecacheResources)
        {
            @event.AddItem(resource);
        }

        Logger.LogInformation("SwiftParticleMenuDemo added {Count} resources to the precache manifest.", PrecacheResources.Length);
    }

    private string[] LoadMenuLabels()
    {
        var resolvedLabels = DefaultLabels.ToArray();
        var configPath = Path.Combine(AppContext.BaseDirectory, "menu_config.json");

        if (!File.Exists(configPath))
        {
            Logger.LogInformation("Menu config not found at {Path}; using built-in labels.", configPath);
            return resolvedLabels;
        }

        try
        {
            using var document = JsonDocument.Parse(File.ReadAllText(configPath));
            if (!document.RootElement.TryGetProperty("items", out var itemsElement) ||
                itemsElement.ValueKind != JsonValueKind.Array)
            {
                Logger.LogWarning("Menu config {Path} does not contain an items array; using built-in labels.", configPath);
                return resolvedLabels;
            }

            var index = 0;
            foreach (var itemElement in itemsElement.EnumerateArray())
            {
                if (index >= ItemCount)
                    break;

                if (itemElement.TryGetProperty("title", out var titleElement) &&
                    titleElement.ValueKind == JsonValueKind.String)
                {
                    var title = titleElement.GetString();
                    if (!string.IsNullOrWhiteSpace(title))
                    {
                        resolvedLabels[index] = title;
                    }
                }

                index++;
            }

            Logger.LogInformation("Loaded {Count} menu labels from {Path}.", resolvedLabels.Length, configPath);
            return resolvedLabels;
        }
        catch (Exception ex)
        {
            Logger.LogWarning(ex, "Failed to load menu labels from {Path}; using built-in labels.", configPath);
            return resolvedLabels;
        }
    }

    [Command("swift_particle_menu_test", registerRaw: true, helpText: "Spawn the standalone preview particle for 10 seconds.")]
    public void TestPreviewParticle(ICommandContext context)
    {
        var player = context.Sender;
        if (player?.IsValid != true)
        {
            context.Reply("[ParticleMenu] This command must be run by an in-game player.");
            return;
        }

        if (!player.IsAlive || player.PlayerPawn is null)
        {
            context.Reply("[ParticleMenu] You must be alive to run the particle test.");
            return;
        }

        if (!TryGetViewPose(player, out var eye, out var viewAngles))
        {
            context.Reply("[ParticleMenu] Could not read player view pose.");
            return;
        }

        viewAngles.ToDirectionVectors(out var forward, out _, out _);
        forward = NormalizeOr(forward, new Vector(1f, 0f, 0f));

        var position = eye + (forward * 96f);
        var particle = SpawnMenuParticle(
            player.Slot,
            PreviewParticle,
            position,
            forward.ToQAngles(),
            startActive: true,
            hudLayout: null);

        foreach (var other in Core.PlayerManager.GetAllPlayers())
        {
            if (other?.IsValid != true)
                continue;

            particle.SetTransmitState(other.Slot == player.Slot, other.Slot);
        }

        ScheduleParticleRemoval(particle, 10f, "preview-test-timeout");

        Logger.LogInformation(
            "Spawned standalone preview particle {Index} for slot {Slot} at {Position}.",
            particle.Index,
            player.Slot,
            position);

        context.Reply("[ParticleMenu] Preview particle spawned for 10 seconds.");
    }

    [Command("swift_particle_menu_overlay_test", registerRaw: true, helpText: "Spawn one true game-overlay particle. Optional: <x> <y> <scale>.")]
    public void TestOverlayParticle(ICommandContext context)
    {
        var player = context.Sender;
        if (player?.IsValid != true)
        {
            context.Reply("[ParticleMenu] This command must be run by an in-game player.");
            return;
        }

        if (!player.IsAlive || player.PlayerPawn is null)
        {
            context.Reply("[ParticleMenu] You must be alive to run the overlay test.");
            return;
        }

        if (!TryGetViewPose(player, out var eye, out var viewAngles))
        {
            context.Reply("[ParticleMenu] Could not read player view pose.");
            return;
        }

        var x = 0.0f;
        var y = 0.0f;
        var scale = 0.18f;

        if (context.Args.Length >= 1 && !float.TryParse(context.Args[0], out x))
        {
            context.Reply("[ParticleMenu] Invalid X. Usage: swift_particle_menu_overlay_test [x] [y] [scale]");
            return;
        }

        if (context.Args.Length >= 2 && !float.TryParse(context.Args[1], out y))
        {
            context.Reply("[ParticleMenu] Invalid Y. Usage: swift_particle_menu_overlay_test [x] [y] [scale]");
            return;
        }

        if (context.Args.Length >= 3 && !float.TryParse(context.Args[2], out scale))
        {
            context.Reply("[ParticleMenu] Invalid scale. Usage: swift_particle_menu_overlay_test [x] [y] [scale]");
            return;
        }

        scale = Math.Clamp(scale, 0.01f, 2.0f);

        var layout = new HudParticleLayout(
            x,
            y,
            scale,
            new Vector(255f, 255f, 255f));

        var particle = SpawnMenuParticle(
            player.Slot,
            OverlayTestParticle,
            eye,
            viewAngles,
            startActive: true,
            hudLayout: layout);

        foreach (var other in Core.PlayerManager.GetAllPlayers())
        {
            if (other?.IsValid != true)
                continue;

            particle.SetTransmitState(other.Slot == player.Slot, other.Slot);
        }

        ScheduleParticleRemoval(particle, 15f, "overlay-test-timeout");

        Logger.LogInformation(
            "Spawned overlay test particle {Index} for slot {Slot}; x={X:F3} y={Y:F3} scale={Scale:F3}.",
            particle.Index,
            player.Slot,
            x,
            y,
            scale);

        context.Reply(
            $"[ParticleMenu] Overlay test spawned for 15 seconds. x={x:F2}, y={y:F2}, scale={scale:F3}");
    }

    [Command("swift_particle_menu", registerRaw: true, helpText: "Open the image-material particle menu.")]
    public void OpenCustomMenu(ICommandContext context)
    {
        OpenMenu(context, useCustomMaterials: true, followMode: MenuFollowMode.FollowView);
    }

    [Command("pmenu", registerRaw: true, helpText: "Open the image-material particle menu.")]
    public void OpenCustomMenuAlias(ICommandContext context)
    {
        OpenMenu(context, useCustomMaterials: true, followMode: MenuFollowMode.FollowView);
    }

    [Command("swift_particle_menu_hud", registerRaw: true, helpText: "Open the image-material menu as a screen-locked HUD.")]
    public void OpenCustomHudMenu(ICommandContext context)
    {
        OpenMenu(context, useCustomMaterials: true, followMode: MenuFollowMode.FollowView);
    }

    [Command("swift_particle_menu_fixed", registerRaw: true, helpText: "Open the image-material menu as a fixed world panel.")]
    public void OpenCustomFixedMenu(ICommandContext context)
    {
        OpenMenu(context, useCustomMaterials: true, followMode: MenuFollowMode.Fixed);
    }

    [Command("swift_particle_menu_follow", registerRaw: true, helpText: "Open the image-material particle menu and follow player movement.")]
    public void OpenCustomFollowMenu(ICommandContext context)
    {
        OpenMenu(context, useCustomMaterials: true, followMode: MenuFollowMode.FollowPosition);
    }

    [Command("swift_particle_menu_builtin", registerRaw: true, helpText: "Open the particle menu with built-in fallback particles.")]
    public void OpenBuiltinMenu(ICommandContext context)
    {
        OpenMenu(context, useCustomMaterials: false, followMode: MenuFollowMode.FollowView);
    }

    [Command("swift_particle_menu_builtin_hud", registerRaw: true, helpText: "Open the built-in fallback particle menu as a screen-locked HUD.")]
    public void OpenBuiltinHudMenu(ICommandContext context)
    {
        OpenMenu(context, useCustomMaterials: false, followMode: MenuFollowMode.FollowView);
    }

    [Command("swift_particle_menu_builtin_fixed", registerRaw: true, helpText: "Open the built-in fallback particle menu as a fixed world panel.")]
    public void OpenBuiltinFixedMenu(ICommandContext context)
    {
        OpenMenu(context, useCustomMaterials: false, followMode: MenuFollowMode.Fixed);
    }

    [Command("swift_particle_menu_builtin_follow", registerRaw: true, helpText: "Open the built-in fallback particle menu and follow player movement.")]
    public void OpenBuiltinFollowMenu(ICommandContext context)
    {
        OpenMenu(context, useCustomMaterials: false, followMode: MenuFollowMode.FollowPosition);
    }

    [Command("swift_particle_menu_close", registerRaw: true, helpText: "Close the active particle menu.")]
    public void CloseMenuCommand(ICommandContext context)
    {
        if (context.Sender?.IsValid != true)
        {
            context.Reply("[ParticleMenu] This command must be run by an in-game player.");
            return;
        }

        CloseSession(context.Sender.Slot, notify: true, reason: "command");
    }

    [Command("swift_particle_menu_prev", registerRaw: true, helpText: "Move to the previous particle-menu item.")]
    public void PreviousMenuItemCommand(ICommandContext context)
    {
        if (context.Sender?.IsValid != true)
        {
            context.Reply("[ParticleMenu] This command must be run by an in-game player.");
            return;
        }

        if (!sessions.TryGetValue(context.Sender.Slot, out var session) || session.Closing)
        {
            context.Reply("[ParticleMenu] No active menu.");
            return;
        }

        MoveHover(session, -1);
    }

    [Command("swift_particle_menu_next", registerRaw: true, helpText: "Move to the next particle-menu item.")]
    public void NextMenuItemCommand(ICommandContext context)
    {
        if (context.Sender?.IsValid != true)
        {
            context.Reply("[ParticleMenu] This command must be run by an in-game player.");
            return;
        }

        if (!sessions.TryGetValue(context.Sender.Slot, out var session) || session.Closing)
        {
            context.Reply("[ParticleMenu] No active menu.");
            return;
        }

        MoveHover(session, 1);
    }

    [Command("swift_particle_menu_confirm", registerRaw: true, helpText: "Confirm the highlighted particle-menu item.")]
    public void ConfirmMenuItemCommand(ICommandContext context)
    {
        if (context.Sender?.IsValid != true)
        {
            context.Reply("[ParticleMenu] This command must be run by an in-game player.");
            return;
        }

        if (!sessions.TryGetValue(context.Sender.Slot, out var session) || session.Closing)
        {
            context.Reply("[ParticleMenu] No active menu.");
            return;
        }

        SelectItem(session, session.HoverIndex, "command");
    }

    [Command("swift_particle_menu_select", registerRaw: true, helpText: "Select a particle menu item by index.")]
    public void SelectMenuCommand(ICommandContext context)
    {
        if (context.Sender?.IsValid != true)
        {
            context.Reply("[ParticleMenu] This command must be run by an in-game player.");
            return;
        }

        if (!sessions.TryGetValue(context.Sender.Slot, out var session))
        {
            return;
        }

        if (context.Args.Length == 0 || !int.TryParse(context.Args[0], out var number))
        {
            context.Reply("[ParticleMenu] Usage: swift_particle_menu_select <1-6>");
            return;
        }

        SelectItem(session, number - 1, "command");
    }

    [Command("swift_particle_menu_install_slot_binds", registerRaw: true, helpText: "Bind 1-6 to slotN plus particle-menu selection.")]
    public void InstallSlotBindsCommand(ICommandContext context)
    {
        if (context.Sender?.IsValid != true)
        {
            context.Reply("[ParticleMenu] This command must be run by an in-game player.");
            return;
        }

        InstallSlotBindShim(context.Sender, "command");
        context.Reply("[ParticleMenu] Installed 1-6 slot/menu bind shim.");
    }

    [Command("swift_particle_menu_restore_slot_binds", registerRaw: true, helpText: "Restore default 1-6 slot binds.")]
    public void RestoreSlotBindsCommand(ICommandContext context)
    {
        if (context.Sender?.IsValid != true)
        {
            context.Reply("[ParticleMenu] This command must be run by an in-game player.");
            return;
        }

        RestoreDefaultSlotBinds(context.Sender, "command");
        context.Reply("[ParticleMenu] Restored default 1-6 slot binds.");
    }

    private void OpenMenu(ICommandContext context, bool useCustomMaterials, MenuFollowMode followMode)
    {
        if (context.Sender?.IsValid != true)
        {
            context.Reply("[ParticleMenu] This command must be run by an in-game player.");
            return;
        }

        if (chatOpenAtMs.TryGetValue(context.Sender.Slot, out var lastChatOpenAt) &&
            Environment.TickCount64 - lastChatOpenAt < 750)
        {
            return;
        }

        OpenMenuForPlayer(
            context.Sender,
            message => context.Reply(message),
            useCustomMaterials,
            followMode,
            "command");
    }

    private void OpenMenuForPlayer(
        IPlayer player,
        Action<string> reply,
        bool useCustomMaterials,
        MenuFollowMode followMode,
        string source)
    {
        if (!player.IsAlive || player.PlayerPawn is null)
        {
            reply("[ParticleMenu] You must be alive to open the menu.");
            return;
        }

        if (!TryGetViewPose(player, out var eye, out var viewAngles))
        {
            reply("[ParticleMenu] Could not read player view pose.");
            return;
        }

        CloseSession(player.Slot, notify: false, reason: "replace");

        try
        {
            var settings = RuntimeConfig;
            var pose = BuildMenuPose(eye, viewAngles, followMode, settings);
            var session = new MenuSession(player.Slot, pose, useCustomMaterials, followMode, settings)
            {
                LastButtons = player.PressedButtons,
                LastViewAngles = viewAngles,
                HudCursorX = settings.Hud.ItemX,
                HudCursorRowPosition = 0f
            };
            FreezePlayerForMenu(player, session);
            var useHudOverlay = session.UseHudOverlay;

            if (useCustomMaterials && useHudOverlay)
            {
                // One network entity starts the full VPCF tree. CP34.y selects
                // the item for the single highlight child; CP33.z/CP34.z carry
                // the single cursor child's continuous X/Y offsets.
                session.Panel = SpawnMenuParticle(
                    player.Slot,
                    CustomRootParticle,
                    pose.Center,
                    pose.SpriteAngles,
                    startActive: true,
                    CreateCompositeHudLayout(settings, frame: 1, session.HudCursorX, session.HudCursorRowPosition));
                session.HoverIndex = 0;
                session.HudSelection = 1;
                session.SentHudCursorX = session.HudCursorX;
                session.SentHudCursorRowPosition = session.HudCursorRowPosition;

                for (var i = 0; i < ItemCount; i++)
                {
                    var localY = ((ItemCount - 1) * settings.World.ItemSpacing * 0.5f) -
                        (i * settings.World.ItemSpacing);
                    var logicalPosition = pose.Center + (pose.Up * localY);
                    session.Items.Add(new MenuItem(
                        i,
                        labels[i],
                        null,
                        localY,
                        logicalPosition,
                        settings.Hud.ItemX,
                        settings.Hud.PanelY));
                }
            }
            else if (useCustomMaterials)
            {
                session.Panel = SpawnCompositeShellParticle(session);

                for (var i = 0; i < ItemCount; i++)
                {
                    var localY = ((ItemCount - 1) * settings.World.ItemSpacing * 0.5f) -
                        (i * settings.World.ItemSpacing);
                    var logicalPosition = pose.Center + (pose.Up * localY);
                    var particle = SpawnMenuParticle(
                        player.Slot,
                        CustomItemParticles[i],
                        pose.Center,
                        pose.SpriteAngles,
                        startActive: true,
                        hudLayout: null);

                    session.Items.Add(new MenuItem(
                        i,
                        labels[i],
                        particle,
                        localY,
                        logicalPosition,
                        settings.Hud.ItemX,
                        settings.Hud.PanelY));
                }
            }
            else
            {
                for (var i = 0; i < ItemCount; i++)
                {
                    var localY = ((ItemCount - 1) * settings.World.ItemSpacing * 0.5f) -
                        (i * settings.World.ItemSpacing);
                    var position = pose.Center + (pose.Up * localY);
                    var hudY = settings.Hud.TopY - (i * settings.Hud.ItemSpacing);
                    var hudLayout = useHudOverlay
                        ? new HudParticleLayout(
                            settings.Hud.ItemX,
                            hudY,
                            settings.Hud.ItemScale,
                            new Vector(255f, 255f, 255f))
                        : null;
                    var particle = SpawnMenuParticle(player.Slot, BuiltinItemParticle, position, pose.SpriteAngles, startActive: true, hudLayout);

                    session.Items.Add(new MenuItem(
                        i,
                        labels[i],
                        particle,
                        localY,
                        position,
                        settings.Hud.ItemX,
                        hudY));
                }

                var highlightLayout = useHudOverlay
                    ? new HudParticleLayout(
                        settings.Hud.ItemX,
                        settings.Hud.TopY + settings.Hud.HighlightYOffset,
                        settings.Hud.HighlightScale,
                        new Vector(86f, 205f, 255f))
                    : null;

                session.Highlight = SpawnMenuParticle(
                    player.Slot,
                    BuiltinHighlightParticle,
                    pose.Center - (pose.Normal * settings.World.HighlightDepthOffset),
                    pose.SpriteAngles,
                    startActive: false,
                    highlightLayout);
                StopParticleSystem(session.Highlight);
            }

            sessions[player.Slot] = session;
            ApplyMenuTransmit(session);
            if (!useCustomMaterials && useHudOverlay)
            {
                SetHoverIndex(session, 0);
            }

            PlayMenuSound(player, OpenSound);
            if (!useHudOverlay)
            {
                TryDispatchParticle(player.Slot, session.Items[0].Particle, OpenParticle);
            }

            var controls = followMode == MenuFollowMode.FollowView
                ? "Move the mouse or use W/S to highlight, E selects, R/Esc closes."
                : "Aim to hover, Mouse1/E selects, R/Esc closes.";
            var modeLabel = GetModeLabel(followMode);

            Logger.LogInformation(
                "Particle menu opened for slot {Slot} via {Source}; mode={Mode}; hudOverlay={Hud}; items={Count}.",
                player.Slot,
                source,
                modeLabel,
                useHudOverlay,
                session.Items.Count);

            reply(useCustomMaterials
                ? $"[ParticleMenu] Opened ({modeLabel}). {controls}"
                : $"[ParticleMenu] Opened with built-in fallback particles ({modeLabel}). {controls}");
        }
        catch (Exception ex)
        {
            CloseSession(player.Slot, notify: false, reason: "open-failed");
            reply($"[ParticleMenu] Failed to open: {ex.GetType().Name}: {ex.Message}");
            Logger.LogError(ex, "Failed to open particle menu for slot {Slot}", player.Slot);
        }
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
        // HUD particle trees must not emit until all networked layout CPs are
        // assigned. Otherwise early children can capture default CP33/CP34
        // values during DispatchSpawn while later children see final values.
        var spawnActive = startActive && hudLayout is null;
        kv.SetBool("start_active", spawnActive);
        kv.SetInt32("flag_as_weather", 0);
        kv.SetVector("origin", position);

        var particle = Core.EntitySystem.CreateEntityByDesignerName<CParticleSystem>("info_particle_system")
            ?? throw new InvalidOperationException("CreateEntityByDesignerName(info_particle_system) returned null.");
        particle.DispatchSpawn(kv);

        if (hudLayout is null)
        {
            particle.Teleport(position, angles, Vector.Zero);
        }

        particle.NoSave = true;
        particle.NoFreeze = true;
        particle.NoRamp = true;
        particle.Active = spawnActive;
        particle.NoSaveUpdated();
        particle.NoFreezeUpdated();
        particle.NoRampUpdated();
        particle.ActiveUpdated();

        particle.SetTransmitState(true, playerSlot);

        if (hudLayout is not null)
        {
            ApplyHudLayout(particle, hudLayout);
        }

        Logger.LogInformation(
            "Spawned menu particle entity {Index}; slot={Slot}; effect={Effect}; hud={Hud}; spawnActive={SpawnActive}; start={Start}",
            particle.Index,
            playerSlot,
            effectName,
            hudLayout is not null,
            spawnActive,
            startActive);

        if (startActive && !spawnActive)
        {
            StartParticleSystem(particle);
        }

        return particle;
    }

    private void ApplyHudLayout(CParticleSystem particle, HudParticleLayout layout)
    {
        if (!particle.IsValidEntity)
            return;

        // CParticleSystem exposes four server-controlled networked CP slots.
        // CP16 = sprite tint.
        // CP17 = (lifetime, alpha, self-illumination).
        // CP33 = (overlay X, overlay Y, virtual cursor X).
        // CP34 = (overlay scale, selection/frame, reserved).
        particle.ServerControlPointAssignments[0] = 16;
        particle.ServerControlPoints[0] = layout.Color;

        particle.ServerControlPointAssignments[1] = 17;
        particle.ServerControlPoints[1] = new Vector(1000000000f, 1f, 1f);

        particle.ServerControlPointAssignments[2] = 33;
        particle.ServerControlPoints[2] = new Vector(layout.X, layout.Y, layout.CursorX);

        particle.ServerControlPointAssignments[3] = 34;
        particle.ServerControlPoints[3] = new Vector(layout.Scale, layout.Frame ?? 0f, layout.CursorY);

        particle.ServerControlPointAssignmentsUpdated();
        particle.ServerControlPointsUpdated();

        Logger.LogDebug(
            "Applied overlay CPs to entity {Index}: CP16=({R:F0},{G:F0},{B:F0}), CP17=(1e9,1,1), CP33=({X:F3},{Y:F3},{CursorX:F3}), CP34=({Scale:F3},{Frame:F0},{CursorY:F3}).",
            particle.Index,
            layout.Color.X,
            layout.Color.Y,
            layout.Color.Z,
            layout.X,
            layout.Y,
            layout.CursorX,
            layout.Scale,
            layout.Frame ?? 0,
            layout.CursorY);
    }

    private void OnProcessUsercmdsPre(ref ProcessUsercmdsPreContext context)
    {
        var player = context.Params.Player;
        if (player?.IsValid != true ||
            !sessions.TryGetValue(player.Slot, out var session) ||
            session.Closing)
        {
            return;
        }

        var selectedIndex = -1;
        var selectedWeapon = 0;

        foreach (var userCmd in context.Params.Usercmds)
        {
            var baseCmd = userCmd.CSGOUserCmd.Base;
            if (baseCmd is null)
                continue;

            var weaponSelect = baseCmd.Weaponselect;
            if (weaponSelect == 0)
                continue;

            // Stop the normal client-requested weapon switch while the menu is open.
            // We only modify this field; movement/buttons continue through RunCommand.
            baseCmd.Weaponselect = 0;

            if (selectedIndex >= 0)
                continue;

            selectedIndex = WeaponSelectToMenuIndex(player, weaponSelect);
            selectedWeapon = weaponSelect;

            var now = Environment.TickCount64;
            if (weaponSelect == session.LastWeaponSelectValue &&
                now - session.LastWeaponSelectLogAtMs < 100)
            {
                continue;
            }

            session.LastWeaponSelectValue = weaponSelect;
            session.LastWeaponSelectLogAtMs = now;

            Logger.LogInformation(
                "MENU_WEAPONSELECT slot={Slot} command={CommandNumber} weaponselect={WeaponSelect} mappedIndex={MappedIndex} hover={Hover}.",
                player.Slot,
                userCmd.CommandNumber,
                weaponSelect,
                selectedIndex,
                session.HoverIndex);
        }

        if (selectedIndex >= 0 && !session.Closing)
        {
            SelectItem(session, selectedIndex, $"weaponselect:{selectedWeapon}");
        }
    }

    private HookResult OnClientCommand(int playerId, string commandLine)
    {
        if (!sessions.TryGetValue(playerId, out var session) || session.Closing)
            return HookResult.Continue;

        var command = FirstToken(commandLine);
        if (string.IsNullOrEmpty(command))
            return HookResult.Continue;

        if (command.Equals("invnext", StringComparison.OrdinalIgnoreCase))
        {
            MoveHover(session, 1);
            return HookResult.Stop;
        }

        if (command.Equals("invprev", StringComparison.OrdinalIgnoreCase))
        {
            MoveHover(session, -1);
            return HookResult.Stop;
        }

        if (command.Equals("+attack", StringComparison.OrdinalIgnoreCase) ||
            command.Equals("+use", StringComparison.OrdinalIgnoreCase))
        {
            SelectItem(session, session.HoverIndex, command);
            return HookResult.Stop;
        }

        if (command.Equals("-attack", StringComparison.OrdinalIgnoreCase) ||
            command.Equals("-use", StringComparison.OrdinalIgnoreCase))
            return HookResult.Stop;

        if (command.Equals("cancelselect", StringComparison.OrdinalIgnoreCase) ||
            command.Equals("lastinv", StringComparison.OrdinalIgnoreCase))
        {
            CloseSession(playerId, notify: true, reason: command);
            return HookResult.Stop;
        }

        return HookResult.Continue;
    }

    private HookResult OnClientChat(int playerId, string text, bool teamOnly)
    {
        var command = FirstToken(text.Trim());
        if (!IsOpenChatAlias(command))
            return HookResult.Continue;

        var player = Core.PlayerManager.GetPlayer(playerId);
        if (player?.IsValid != true)
            return HookResult.Handled;

        Logger.LogInformation(
            "Particle menu chat alias received from slot {Slot}: {Text} teamOnly={TeamOnly}",
            playerId,
            text,
            teamOnly);

        OpenMenuForPlayer(
            player,
            message => player.SendChat(message),
            useCustomMaterials: true,
            followMode: MenuFollowMode.FollowView,
            source: "chat");
        chatOpenAtMs[player.Slot] = Environment.TickCount64;

        return HookResult.Stop;
    }

    private void OnClientKeyStateChanged(IOnClientKeyStateChangedEvent @event)
    {
        if (!@event.Pressed ||
            !sessions.TryGetValue(@event.PlayerId, out var session) ||
            session.Closing)
        {
            return;
        }

        if (@event.Key == KeyKind.E || @event.Key == KeyKind.Mouse1)
        {
            SelectItem(session, session.HoverIndex, $"key:{@event.Key}");
            return;
        }

        if (@event.Key == KeyKind.R || @event.Key == KeyKind.Esc)
        {
            CloseSession(@event.PlayerId, notify: true, reason: $"key:{@event.Key}");
            return;
        }

    }

    private void OnTick()
    {
        if (sessions.Count == 0)
            return;

        foreach (var (slot, session) in sessions.ToArray())
        {
            try
            {
                TickSession(slot, session);
            }
            catch (Exception ex)
            {
                Logger.LogWarning(ex, "Particle menu tick failed for slot {Slot}; closing session", slot);
                CloseSession(slot, notify: false, reason: "tick-error");
            }
        }
    }

    private void TickSession(int slot, MenuSession session)
    {
        var player = Core.PlayerManager.GetPlayer(slot);
        if (player?.IsValid != true || !player.IsAlive || player.PlayerPawn is null)
        {
            CloseSession(slot, notify: false, reason: "invalid-player");
            return;
        }

        if (session.UseHudOverlay)
        {
            UpdateHudCursor(session, player);
        }
        else
        {
            UpdateFollowPose(session, player);
            var hover = ComputeHoverIndex(player, session);
            if (hover != session.HoverIndex)
            {
                SetHoverIndex(session, hover);
                if (hover >= 0)
                {
                    TryDispatchParticle(slot, session.Items[hover].Particle, HoverParticle);
                }
            }
        }

        var now = Environment.TickCount64;
        if (now - session.LastTransmitRefreshAtMs >= RuntimeConfig.Network.TransmitRefreshIntervalMs)
        {
            ApplyMenuTransmit(session);
        }

        var buttons = player.PressedButtons;
        var pressed = buttons & ~session.LastButtons;
        session.LastButtons = buttons;

        // Navigation is intentionally read from the raw button bitset. Some
        // Swiftly key-state event builds report W/S inconsistently; the raw
        // movement bits preserve the physical direction and edge semantics.
        var wPressed = HasButton(pressed, GameButtonFlags.W);
        var sPressed = HasButton(pressed, GameButtonFlags.S);
        if (wPressed != sPressed)
        {
            MoveHover(session, wPressed ? -1 : 1, wPressed ? "button:W" : "button:S");
            return;
        }

        if (HasButton(pressed, GameButtonFlags.Mouse1) ||
            HasButton(pressed, GameButtonFlags.E))
        {
            SelectItem(session, session.HoverIndex, "button");
            return;
        }

        if (HasButton(pressed, GameButtonFlags.R) || HasButton(pressed, GameButtonFlags.Esc))
        {
            CloseSession(slot, notify: true, reason: "button");
        }
    }

    private void UpdateHudCursor(MenuSession session, IPlayer player)
    {
        if (!TryGetViewPose(player, out _, out var viewAngles))
            return;

        var yawDelta = NormalizeAngleDelta(viewAngles.Yaw - session.LastViewAngles.Yaw);
        var pitchDelta = NormalizeAngleDelta(viewAngles.Pitch - session.LastViewAngles.Pitch);
        session.LastViewAngles = viewAngles;

        // Ignore discontinuities caused by teleports, reconnects, or external
        // view-angle setters. Normal mouse input remains far below this bound.
        yawDelta = Math.Clamp(yawDelta, -12f, 12f);
        pitchDelta = Math.Clamp(pitchDelta, -12f, 12f);

        var hud = RuntimeConfig.Hud;
        var nextX = Math.Clamp(
            session.HudCursorX - (yawDelta * hud.CursorSensitivityX),
            -hud.CursorXLimit,
            hud.CursorXLimit);
        var nextY = Math.Clamp(
            session.HudCursorRowPosition + (pitchDelta * hud.CursorRowsPerPitchDegree),
            HudCursorRowMin,
            HudCursorRowMax);

        var moved = MathF.Abs(nextX - session.HudCursorX) >= 0.0001f ||
            MathF.Abs(nextY - session.HudCursorRowPosition) >= 0.0001f;
        if (!moved)
        {
            ApplyCompositeHudState(session, force: false);
            return;
        }

        session.HudCursorX = nextX;
        session.HudCursorRowPosition = nextY;

        var hover = ComputeHudCursorHover(session);
        if (hover != session.HoverIndex)
        {
            SetHoverIndex(session, hover);
            if (hover >= 0)
            {
                PlayMenuSound(player, OpenSound);
            }

            return;
        }

        ApplyCompositeHudState(session, force: false);
    }

    private int ComputeHudCursorHover(MenuSession session)
    {
        if (MathF.Abs(session.HudCursorX) > RuntimeConfig.Hud.CursorXLimit)
            return -1;

        if (session.HudCursorRowPosition < HudCursorRowMin || session.HudCursorRowPosition > HudCursorRowMax)
            return -1;

        var index = (int)MathF.Floor(session.HudCursorRowPosition + 0.5f);
        return session.Items.Count == 0
            ? -1
            : Math.Clamp(index, 0, session.Items.Count - 1);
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

    private int ComputeHoverIndex(IPlayer player, MenuSession session)
    {
        if (!TryGetViewPose(player, out var eye, out var viewAngles))
            return -1;

        viewAngles.ToDirectionVectors(out var rayDirection, out _, out _);
        rayDirection.Normalize();

        var denom = rayDirection.Dot(session.Pose.Normal);
        if (MathF.Abs(denom) < 0.035f)
            return -1;

        var t = (session.Pose.Center - eye).Dot(session.Pose.Normal) / denom;
        if (t < 0f || t > session.Settings.World.MaxInteractDistance)
            return -1;

        var hit = eye + (rayDirection * t);
        var local = hit - session.Pose.Center;
        var x = local.Dot(session.Pose.Right);
        var y = local.Dot(session.Pose.Up);

        if (MathF.Abs(x) > session.Settings.World.ItemHalfWidth)
            return -1;

        foreach (var item in session.Items)
        {
            if (MathF.Abs(y - item.LocalY) <= session.Settings.World.ItemHalfHeight)
                return item.Index;
        }

        return -1;
    }

    private void UpdateFollowPose(MenuSession session, IPlayer player)
    {
        if (session.FollowMode == MenuFollowMode.Fixed)
            return;

        if (!TryGetViewPose(player, out var eye, out var viewAngles))
            return;

        session.Pose = session.FollowMode switch
        {
            MenuFollowMode.FollowPosition => session.Pose with
            {
                Center = eye + (session.Pose.Normal * session.Settings.World.WorldDistance)
            },
            MenuFollowMode.FollowView => BuildMenuPose(eye, viewAngles, session.FollowMode, session.Settings),
            _ => session.Pose
        };

        RepositionParticles(session);
    }

    private void RepositionParticles(MenuSession session)
    {
        if (session.UseHudOverlay)
        {
            return;
        }

        if (session.Header?.IsValidEntity == true)
        {
            session.Header.Teleport(
                session.Pose.Center + (session.Pose.Up * GetHeaderLocalY(session.Settings)),
                session.Pose.SpriteAngles,
                Vector.Zero);
        }

        if (session.UsesCustomMaterials)
        {
            foreach (var item in session.Items)
            {
                item.WorldPosition = session.Pose.Center + (session.Pose.Up * item.LocalY);
                if (item.Particle?.IsValidEntity == true)
                {
                    item.Particle.Teleport(session.Pose.Center, session.Pose.SpriteAngles, Vector.Zero);
                }
            }

            if (session.Panel?.IsValidEntity == true)
            {
                session.Panel.Teleport(session.Pose.Center, session.Pose.SpriteAngles, Vector.Zero);
            }

            return;
        }

        foreach (var item in session.Items)
        {
            item.WorldPosition = session.Pose.Center + (session.Pose.Up * item.LocalY);
            if (item.Particle?.IsValidEntity == true)
            {
                item.Particle.Teleport(item.WorldPosition, session.Pose.SpriteAngles, Vector.Zero);
            }
        }

        if (session.Highlight?.IsValidEntity == true && session.HoverIndex >= 0 && session.HoverIndex < session.Items.Count)
        {
            var hovered = session.Items[session.HoverIndex];
            session.Highlight.Teleport(
                hovered.WorldPosition - (session.Pose.Normal * session.Settings.World.HighlightDepthOffset),
                session.Pose.SpriteAngles,
                Vector.Zero);
        }
    }

    private void MoveHover(MenuSession session, int direction, string source = "button")
    {
        if (session.Items.Count == 0 || direction == 0)
            return;

        var current = session.HoverIndex;
        int next;
        if (current < 0 || current >= session.Items.Count)
        {
            next = direction > 0 ? 0 : session.Items.Count - 1;
        }
        else
        {
            next = (current + direction) % session.Items.Count;
            if (next < 0)
                next += session.Items.Count;
        }

        if (next == session.HoverIndex)
            return;

        Logger.LogInformation(
            "MENU_NAV slot={Slot} source={Source} direction={Direction} from={From} to={To} items={Count}.",
            session.Slot,
            source,
            direction,
            session.HoverIndex,
            next,
            session.Items.Count);

        if (session.UseHudOverlay)
        {
            session.HudCursorRowPosition = next;
        }

        SetHoverIndex(session, next);

        var player = Core.PlayerManager.GetPlayer(session.Slot);
        if (player?.IsValid == true)
        {
            PlayMenuSound(player, OpenSound);
        }
    }

    private void SetHoverIndex(MenuSession session, int hover)
    {
        session.HoverIndex = hover;

        if (session.UsesCustomMaterials)
        {
            if (session.UseHudOverlay)
            {
                ApplyCompositeHudState(session, force: false);
                return;
            }

            foreach (var item in session.Items)
            {
                if (item.Particle?.IsValidEntity != true)
                    continue;

                var selection = item.Index == hover ? item.Index + 1 : 0;
                if (item.HudFrame == selection)
                    continue;

                ApplyHudLayout(
                    item.Particle,
                    CreateCompositeHudLayout(session.Settings, selection));
                item.HudFrame = selection;
            }

            return;
        }

        if (hover >= 0 && hover < session.Items.Count)
        {
            var item = session.Items[hover];
            if (session.Highlight?.IsValidEntity == true)
            {
                if (session.UseHudOverlay)
                {
                    ApplyHudLayout(
                        session.Highlight,
                        new HudParticleLayout(
                            item.HudX,
                            item.HudY + session.Settings.Hud.HighlightYOffset,
                            session.Settings.Hud.HighlightScale,
                            new Vector(86f, 205f, 255f)));
                }
                else
                {
                    session.Highlight.Teleport(
                        item.WorldPosition - (session.Pose.Normal * session.Settings.World.HighlightDepthOffset),
                        session.Pose.SpriteAngles,
                        Vector.Zero);
                }

                if (!session.HighlightStarted)
                {
                    StartParticleSystem(session.Highlight);
                    session.HighlightStarted = true;
                }
            }
        }
        else if (session.Highlight?.IsValidEntity == true && !session.UseHudOverlay)
        {
            StopParticleSystem(session.Highlight);
            session.HighlightStarted = false;
        }
    }

    private CParticleSystem SpawnCompositeShellParticle(MenuSession session)
    {
        var hudLayout = session.UseHudOverlay
            ? CreateCompositeHudLayout(session.Settings, frame: 0)
            : null;

        return SpawnMenuParticle(
            session.Slot,
            CustomShellParticle,
            session.Pose.Center,
            session.Pose.SpriteAngles,
            startActive: true,
            hudLayout);
    }

    private void ApplyCompositeHudState(MenuSession session, bool force)
    {
        if (session.Panel?.IsValidEntity != true)
            return;

        var selection = session.HoverIndex >= 0 && session.HoverIndex < session.Items.Count
            ? session.HoverIndex + 1
            : 0;
        var selectionChanged = session.HudSelection != selection;
        var network = RuntimeConfig.Network;
        var cursorMoved = MathF.Abs(session.HudCursorX - session.SentHudCursorX) >= network.CursorXStep ||
            MathF.Abs(session.HudCursorRowPosition - session.SentHudCursorRowPosition) >= network.CursorRowStep;
        var now = Environment.TickCount64;
        if (!force && !selectionChanged &&
            (!cursorMoved || now - session.LastHudCursorSyncAtMs < network.CursorSyncIntervalMs))
            return;

        ApplyHudLayout(
            session.Panel,
            CreateCompositeHudLayout(
                session.Settings,
                selection,
                session.HudCursorX,
                session.HudCursorRowPosition));
        session.HudSelection = selection;
        session.SentHudCursorX = session.HudCursorX;
        session.SentHudCursorRowPosition = session.HudCursorRowPosition;
        session.LastHudCursorSyncAtMs = now;
    }

    private static HudParticleLayout CreateCompositeHudLayout(
        ParticleMenuPluginConfig settings,
        int frame,
        float? cursorX = null,
        float cursorRowPosition = 0f)
    {
        var hud = settings.Hud;
        var firstRowRendererY = hud.PanelY -
            ((HudFirstRowCenterTextureY - HudCanvasHalfSize) / HudCanvasHalfSize);
        return new HudParticleLayout(
            hud.ItemX,
            hud.PanelY,
            hud.PanelScale,
            new Vector(255f, 255f, 255f),
            frame,
            cursorX ?? hud.ItemX,
            firstRowRendererY + (cursorRowPosition * HudRowRendererSpacing));
    }

    private static void StartParticleSystem(CParticleSystem particle)
    {
        if (!particle.IsValidEntity)
            return;

        particle.AcceptInput<string>("Start", null);
        particle.Active = true;
        particle.ActiveUpdated();
    }

    private static void StopParticleSystem(CParticleSystem particle)
    {
        if (!particle.IsValidEntity)
            return;

        particle.AcceptInput<string>("Stop", null);
        particle.Active = false;
        particle.ActiveUpdated();
    }

    private void SelectItem(MenuSession session, int index, string source)
    {
        if (session.Closing)
            return;

        if (index < 0 || index >= session.Items.Count)
            return;

        var item = session.Items[index];
        SetHoverIndex(session, index);
        if (!session.UseHudOverlay)
        {
            TryDispatchParticle(session.Slot, session.Panel ?? item.Particle, SelectParticle);
        }

        var player = Core.PlayerManager.GetPlayer(session.Slot);
        if (player?.IsValid == true)
        {
            PlayMenuSound(player, SelectSound);
            player.SendChat($"[ParticleMenu] Selected {index + 1}: {item.Label} ({source})");
        }

        session.Closing = true;
        CloseSession(session.Slot, notify: false, reason: "selected");
    }

    private void ApplyMenuTransmit(MenuSession session)
    {
        foreach (var player in Core.PlayerManager.GetAllPlayers())
        {
            if (player?.IsValid != true)
                continue;

            var visible = player.Slot == session.Slot;
            if (session.Panel?.IsValidEntity == true)
            {
                session.Panel.SetTransmitState(visible, player.Slot);
            }

            if (session.Header?.IsValidEntity == true)
            {
                session.Header.SetTransmitState(visible, player.Slot);
            }

            foreach (var item in session.Items)
            {
                if (item.Particle?.IsValidEntity == true)
                {
                    item.Particle.SetTransmitState(visible, player.Slot);
                }
            }

            if (session.Highlight?.IsValidEntity == true)
            {
                session.Highlight.SetTransmitState(visible, player.Slot);
            }
        }

        session.LastTransmitRefreshAtMs = Environment.TickCount64;
    }

    private void CloseSession(int slot, bool notify, string reason)
    {
        if (!sessions.Remove(slot, out var session))
            return;

        var player = Core.PlayerManager.GetPlayer(slot);
        if (player?.IsValid == true && ShouldPlayCloseSound(reason))
        {
            PlayMenuSound(player, CloseSound);
        }

        if (player?.IsValid == true)
        {
            RestorePlayerAfterMenu(player, session);
        }

        Logger.LogInformation(
            "MENU_CLOSE slot={Slot} reason={Reason}; sending CP17 kill before entity cleanup.",
            slot,
            reason);

        BeginParticleRemoval(session.Header, $"session-close:{reason}");

        foreach (var item in session.Items)
        {
            BeginParticleRemoval(item.Particle, $"session-close:{reason}");
        }

        BeginParticleRemoval(session.Highlight, $"session-close:{reason}");
        BeginParticleRemoval(session.Panel, $"session-close:{reason}");

        if (notify)
        {
            if (player?.IsValid == true)
            {
                player.SendChat($"[ParticleMenu] Closed ({reason}).");
            }
        }
    }

    private void PlayMenuSound(IPlayer player, string soundPath)
    {
        try
        {
            player.ExecuteCommand($"play {soundPath}");
        }
        catch (Exception ex)
        {
            Logger.LogDebug(ex, "Failed to play menu sound {SoundPath} for slot {Slot}", soundPath, player.Slot);
        }
    }

    private static bool ShouldPlayCloseSound(string reason)
    {
        return reason is "command" or "button" or "cancelselect" or "lastinv" or "selected" ||
            reason.StartsWith("key:", StringComparison.OrdinalIgnoreCase);
    }

    private void FreezePlayerForMenu(IPlayer player, MenuSession session)
    {
        if (player.PlayerPawn?.IsValid != true)
            return;

        try
        {
            session.OriginalMoveType = player.PlayerPawn.MoveType;
            session.OriginalActualMoveType = player.PlayerPawn.ActualMoveType;
            session.MoveFrozen = true;

            Core.Scheduler.NextTick(() =>
            {
                if (!sessions.TryGetValue(session.Slot, out var activeSession) ||
                    !ReferenceEquals(activeSession, session) ||
                    player.PlayerPawn?.IsValid != true)
                {
                    return;
                }

                player.PlayerPawn.MoveType = MoveType_t.MOVETYPE_NONE;
                player.PlayerPawn.ActualMoveType = MoveType_t.MOVETYPE_NONE;
                player.PlayerPawn.MoveTypeUpdated();

                Logger.LogInformation(
                    "MENU_FREEZE slot={Slot} originalMove={MoveType} originalActualMove={ActualMoveType}.",
                    session.Slot,
                    session.OriginalMoveType,
                    session.OriginalActualMoveType);
            });
        }
        catch (Exception ex)
        {
            session.MoveFrozen = false;
            Logger.LogWarning(ex, "Failed to freeze player movement for menu; slot={Slot}.", session.Slot);
        }
    }

    private void RestorePlayerAfterMenu(IPlayer player, MenuSession session)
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

            Logger.LogInformation(
                "MENU_UNFREEZE slot={Slot} move={MoveType} actualMove={ActualMoveType}; reason restored.",
                session.Slot,
                moveType,
                actualMoveType);
        }
        catch (Exception ex)
        {
            Logger.LogWarning(ex, "Failed to restore player movement after menu; slot={Slot}.", session.Slot);
        }
        finally
        {
            session.MoveFrozen = false;
        }
    }

    private void TryDispatchParticle(int playerSlot, CBaseEntity? entity, string particleName)
    {
        if (entity?.IsValidEntity != true)
            return;

        try
        {
            Core.Engine.DispatchParticleEffect(
                particleName,
                ParticleAttachment_t.PATTACH_ABSORIGIN_FOLLOW,
                0,
                string.Empty,
                CRecipientFilter.FromSingle(playerSlot),
                false,
                0,
                entity);
        }
        catch (Exception ex)
        {
            Logger.LogDebug(ex, "Particle dispatch failed: {ParticleName}", particleName);
        }
    }

    private void ScheduleParticleRemoval(
        CParticleSystem particle,
        float delaySeconds,
        string reason)
    {
        var handle = Core.EntitySystem.GetRefEHandle(particle);
        var entityIndex = particle.Index;

        Core.Scheduler.DelayBySeconds(delaySeconds, () =>
        {
            if (!handle.IsValid)
            {
                Logger.LogInformation(
                    "Particle removal timer fired for entity {Index}, but the handle was already invalid; reason={Reason}.",
                    entityIndex,
                    reason);
                return;
            }

            Logger.LogInformation(
                "Particle removal timer fired for entity {Index}; beginning client-side kill; reason={Reason}.",
                entityIndex,
                reason);

            BeginParticleRemoval(handle.Value, reason);
        });
    }

    private void BeginParticleRemoval(
        CParticleSystem? particle,
        string reason)
    {
        if (particle?.IsValidEntity != true)
            return;

        var entityIndex = particle.Index;
        var cp17Slot = -1;

        for (var i = 0; i < 4; i++)
        {
            if (particle.ServerControlPointAssignments[i] == 17)
            {
                cp17Slot = i;
                break;
            }
        }

        if (cp17Slot >= 0)
        {
            // CP17 layout used by the matching VPCF:
            // X = particle lifetime, Y = alpha, Z = self illumination.
            //
            // Setting lifetime and alpha to zero makes the client particle
            // disappear and lets C_OP_Decay kill the emitted particle locally.
            particle.ServerControlPoints[cp17Slot] = Vector.Zero;
            particle.ServerControlPointsUpdated();

            Logger.LogInformation(
                "Sent client-side kill to particle {Index}: CP17=(0,0,0); reason={Reason}.",
                entityIndex,
                reason);
        }
        else
        {
            Logger.LogWarning(
                "Could not find CP17 assignment for particle {Index}; falling back to delayed entity cleanup; reason={Reason}.",
                entityIndex,
                reason);
        }

        // Keep the entity alive briefly so the CP17 network update reaches the
        // client before the server entity is removed.
        var handle = Core.EntitySystem.GetRefEHandle(particle);
        Core.Scheduler.DelayBySeconds(0.35f, () =>
        {
            if (!handle.IsValid)
            {
                Logger.LogInformation(
                    "Final cleanup skipped for particle {Index}; handle already invalid; reason={Reason}.",
                    entityIndex,
                    reason);
                return;
            }

            DespawnEntity(handle.Value, reason);
        });
    }

    private void DespawnEntity(
        CEntityInstance? entity,
        string reason = "unspecified")
    {
        if (entity?.IsValidEntity != true)
            return;

        var entityIndex = entity.Index;

        try
        {
            if (entity is CParticleSystem particle)
            {
                particle.AcceptInput<string>("Stop", string.Empty);
                particle.Active = false;
                particle.ActiveUpdated();
            }

            entity.Despawn();

            Logger.LogInformation(
                "Removed particle entity {Index} after client-side kill; reason={Reason}.",
                entityIndex,
                reason);
        }
        catch (Exception ex)
        {
            Logger.LogWarning(
                ex,
                "Failed to remove particle entity {Index}; reason={Reason}.",
                entityIndex,
                reason);
        }
    }

    private static MenuPose BuildMenuPose(
        Vector eye,
        QAngle viewAngles,
        MenuFollowMode followMode,
        ParticleMenuPluginConfig settings)
    {
        viewAngles.ToDirectionVectors(out var forward, out var right, out var up);
        forward = NormalizeOr(forward, new Vector(1f, 0f, 0f));
        right = NormalizeOr(right, new Vector(0f, -1f, 0f));
        up = NormalizeOr(up, new Vector(0f, 0f, 1f));

        var distance = followMode == MenuFollowMode.FollowView
            ? settings.World.ScreenDistance
            : settings.World.WorldDistance;
        var center = eye + (forward * distance);
        var spriteAngles = forward.ToQAngles();
        return new MenuPose(center, forward, right, up, spriteAngles);
    }

    private static bool TryGetViewPose(IPlayer player, out Vector eye, out QAngle viewAngles)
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

    private static Vector NormalizeOr(Vector value, Vector fallback)
    {
        return value.LengthSquared() < 0.0001f ? fallback : value.Normalized();
    }

    private static bool HasButton(GameButtonFlags flags, GameButtonFlags flag)
    {
        return (flags & flag) != 0;
    }

    private static float GetHeaderLocalY(ParticleMenuPluginConfig settings)
    {
        return ((ItemCount - 1) * settings.World.ItemSpacing * 0.5f) + settings.World.ItemSpacing;
    }

    private void InstallSlotBindShim(IPlayer player, string reason)
    {
        ExecuteClientCommands(player, ClientSlotBindShimCommands, "install-slot-bind-shim", reason);
    }

    private void RestoreDefaultSlotBinds(IPlayer player, string reason)
    {
        ExecuteClientCommands(player, DefaultClientSlotBindCommands, "restore-default-slot-binds", reason);
    }

    private void ExecuteClientCommands(IPlayer player, IReadOnlyList<string> commands, string action, string reason)
    {
        foreach (var command in commands)
        {
            try
            {
                player.ExecuteCommand(command);
            }
            catch (Exception ex)
            {
                Logger.LogWarning(
                    ex,
                    "Failed to execute client command for slot {Slot}; action={Action}; reason={Reason}; command={Command}.",
                    player.Slot,
                    action,
                    reason,
                    command);
                return;
            }
        }

        Logger.LogInformation(
            "MENU_CLIENT_BINDS slot={Slot} action={Action} reason={Reason}.",
            player.Slot,
            action,
            reason);
    }

    private static string FirstToken(string commandLine)
    {
        return commandLine
            .Split(' ', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries)
            .FirstOrDefault()?
            .ToLowerInvariant() ?? string.Empty;
    }

    private static bool IsOpenChatAlias(string command)
    {
        return command is "!pmenu" or ".pmenu" or "pmenu" or "!swift_particle_menu" or ".swift_particle_menu";
    }

    private static int KeyKindToMenuIndex(KeyKind key)
    {
        return key switch
        {
            KeyKind.Weapon1 => 0,
            KeyKind.Weapon2 => 1,
            KeyKind.Grenade1 => 3,
            KeyKind.Grenade2 => 5,
            _ => -1
        };
    }

    private static int PressedButtonSlotToMenuIndex(GameButtonFlags pressed)
    {
        if (HasButton(pressed, GameButtonFlags.UnknownKeyWeapon1))
            return 0;

        if (HasButton(pressed, GameButtonFlags.UnknownKeyWeapon2))
            return 1;

        if (HasButton(pressed, GameButtonFlags.UnknownKeyBullrush))
            return 2;

        if (HasButton(pressed, GameButtonFlags.UnknownKeyGrenade1))
            return 3;

        if (HasButton(pressed, GameButtonFlags.UnknownKeyGrenade2))
            return 4;

        if (HasButton(pressed, GameButtonFlags.UnknownKeyLookspin))
            return 5;

        return -1;
    }

    private void LogUnmappedMenuCandidateButtons(MenuSession session, GameButtonFlags pressed)
    {
        var candidateBits = (ulong)pressed & MenuCandidateButtonBits;
        if (candidateBits == 0)
            return;

        var now = Environment.TickCount64;
        if (candidateBits == session.LastCandidateButtonBits &&
            now - session.LastCandidateButtonLogAtMs < 200)
        {
            return;
        }

        session.LastCandidateButtonBits = candidateBits;
        session.LastCandidateButtonLogAtMs = now;

        Logger.LogInformation(
            "MENU_UNMAPPED_BUTTONFLAGS slot={Slot} pressed=0x{Pressed:X16} candidate=0x{Candidate:X16} hover={Hover}.",
            session.Slot,
            (ulong)pressed,
            candidateBits,
            session.HoverIndex);
    }

    private static int WeaponSelectToMenuIndex(IPlayer player, int weaponSelect)
    {
        if (weaponSelect >= 1 && weaponSelect <= ItemCount)
            return weaponSelect - 1;

        try
        {
            var weapons = player.PlayerPawn?.WeaponServices?.MyValidWeapons;
            if (weapons is null)
                return -1;

            foreach (var weapon in weapons)
            {
                if (weapon?.IsValidEntity != true || weapon.Index != weaponSelect)
                    continue;

                var className = weapon.DesignerName;
                if (string.IsNullOrWhiteSpace(className))
                    return -1;

                if (PrimaryWeaponClassNames.Contains(className))
                    return 0;

                if (SecondaryWeaponClassNames.Contains(className))
                    return 1;

                if (className.Contains("knife", StringComparison.OrdinalIgnoreCase) ||
                    className.Equals("weapon_bayonet", StringComparison.OrdinalIgnoreCase))
                    return 2;

                if (UtilityWeaponClassNames.Contains(className))
                    return 3;

                if (className.Equals("weapon_c4", StringComparison.OrdinalIgnoreCase))
                    return 4;

                if (className.Equals("weapon_hegrenade", StringComparison.OrdinalIgnoreCase))
                    return 5;

                return -1;
            }
        }
        catch
        {
            return -1;
        }

        return -1;
    }

    private static int SlotCommandToIndex(string command)
    {
        return command switch
        {
            "slot1" => 0,
            "slot2" => 1,
            "slot3" => 2,
            "slot4" => 3,
            "slot5" => 4,
            "slot6" => 5,
            _ => -1
        };
    }

    private static string GetModeLabel(MenuFollowMode followMode)
    {
        return followMode switch
        {
            MenuFollowMode.FollowView => "ScreenLocked",
            MenuFollowMode.FollowPosition => "FollowPosition",
            MenuFollowMode.Fixed => "Fixed",
            _ => followMode.ToString()
        };
    }

    private enum MenuFollowMode
    {
        Fixed,
        FollowPosition,
        FollowView
    }

    private sealed class MenuSession(
        int slot,
        MenuPose pose,
        bool usesCustomMaterials,
        MenuFollowMode followMode,
        ParticleMenuPluginConfig settings)
    {
        public int Slot { get; } = slot;
        public MenuPose Pose { get; set; } = pose;
        public bool UsesCustomMaterials { get; } = usesCustomMaterials;
        public MenuFollowMode FollowMode { get; } = followMode;
        public ParticleMenuPluginConfig Settings { get; } = settings;
        public bool UseHudOverlay =>
            UsesCustomMaterials && FollowMode == MenuFollowMode.FollowView;
        public CParticleSystem? Header { get; set; }
        public CParticleSystem? Panel { get; set; }
        public int HudSelection { get; set; } = -1;
        public List<MenuItem> Items { get; } = [];
        public CParticleSystem? Highlight { get; set; }
        public bool HighlightStarted { get; set; }
        public int HoverIndex { get; set; } = -1;
        public QAngle LastViewAngles { get; set; }
        public float HudCursorX { get; set; }
        public float HudCursorRowPosition { get; set; }
        public float SentHudCursorX { get; set; } = float.NaN;
        public float SentHudCursorRowPosition { get; set; } = float.NaN;
        public long LastHudCursorSyncAtMs { get; set; }
        public long LastTransmitRefreshAtMs { get; set; }
        public GameButtonFlags LastButtons { get; set; }
        public bool Closing { get; set; }
        public int LastWeaponSelectValue { get; set; }
        public long LastWeaponSelectLogAtMs { get; set; }
        public ulong LastCandidateButtonBits { get; set; }
        public long LastCandidateButtonLogAtMs { get; set; }
        public bool MoveFrozen { get; set; }
        public MoveType_t? OriginalMoveType { get; set; }
        public MoveType_t? OriginalActualMoveType { get; set; }
    }

    private sealed class MenuItem(
        int index,
        string label,
        CParticleSystem? particle,
        float localY,
        Vector worldPosition,
        float hudX,
        float hudY)
    {
        public int Index { get; } = index;
        public string Label { get; } = label;
        public CParticleSystem? Particle { get; } = particle;
        public float LocalY { get; } = localY;
        public Vector WorldPosition { get; set; } = worldPosition;
        public float HudX { get; } = hudX;
        public float HudY { get; } = hudY;
        public int HudFrame { get; set; }
    }

    private sealed record HudParticleLayout(
        float X,
        float Y,
        float Scale,
        Vector Color,
        int? Frame = null,
        float CursorX = 0f,
        float CursorY = 0f);

    private sealed record MenuPose(
        Vector Center,
        Vector Normal,
        Vector Right,
        Vector Up,
        QAngle SpriteAngles);
}
