using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Primitives;
using System.Text.Json;
using SwiftlyS2.Shared;
using SwiftlyS2.Shared.Commands;
using SwiftlyS2.Shared.EntitySystem;
using SwiftlyS2.Shared.Events;
using SwiftlyS2.Shared.Misc;
using SwiftlyS2.Shared.Natives;
using SwiftlyS2.Shared.Players;
using SwiftlyS2.Shared.Plugins;
using SwiftlyS2.Shared.SchemaDefinitions;

namespace SwiftParticleMenuDemo;

[PluginMetadata(
    Id = "swift_particle_menu_demo",
    Version = "1.35.0-smb-pixel-carriers",
    Name = "Swift Particle Menu + Game Demos",
    Author = "SkinTools",
    Description = "Particle HUD, dynamic text, blackjack, and Super Mario Bros. demos.",
    MinimumAPIVersion = "1.1.0"
)]
public sealed partial class SwiftParticleMenuDemoPlugin(ISwiftlyCore core) : BasePlugin(core)
{
    private const int ItemCount = 6;
    // Cursor input lives in logical row space. Rendering converts it once to
    // Source 2's normalized center-offset coordinates from the same 1024px
    // canvas constants used by the asset generator.
    private const float HudCanvasHalfSize = 512f;
    private const float HudFirstRowCenterTextureY = 301f;
    private const float HudRowTextureSpacing = 90f;
    private const float HudRowRendererSpacing = -(HudRowTextureSpacing / HudCanvasHalfSize);
    private const float HudCursorRowMin = -0.5f;
    private const float HudCursorRowMax = ItemCount + 0.5f;
    private const int PreviousPageHover = ItemCount;
    private const int NextPageHover = ItemCount + 1;
    private const int CloseMenuHover = ItemCount + 2;
    private const float PreviousPageCursorMaxX = -0.28f;
    private const float NextPageCursorMinX = -0.24f;
    private const float NextPageCursorMaxX = 0.24f;
    private const float CloseMenuCursorMinX = 0.28f;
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
    private const string CustomRootParticle = "particles/swift_particle_menu/menu_hud_root.vpcf";
    private const string CustomShellParticle = "particles/swift_particle_menu/menu_shell.vpcf";
    private const string CustomPageTotalParticle = "particles/swift_particle_menu/menu_page_total.vpcf";
    private const string CustomHighlightParticle = "particles/swift_particle_menu/menu_highlight.vpcf";
    private const string CustomCursorParticle = "particles/swift_particle_menu/menu_cursor.vpcf";
    private const string PreviewParticle = "particles/swift_particle_menu/menu_item_1_preview.vpcf";
    private const string OverlayTestParticle = "particles/swift_particle_menu/menu_item_1.vpcf";

    private static readonly MenuPage[] DefaultMenuPages =
    [
        new(
            ["Inventory", "Loadout", "Market", "Craft", "Settings", "Help"],
            ["inventory", "loadout", "market", "craft", "settings", "help"],
            [true, true, true, true, true, true],
            [null, null, null, null, null, null],
            null,
            1,
            "root"),
        new(
            ["Profile", "Collection", "Favorites", "Trade Offers", "History", "About"],
            ["profile", "collection", "favorites", "trade_offers", "history", "about"],
            [true, true, true, true, true, true],
            [null, null, null, null, null, null],
            0,
            null,
            "root")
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

    private static readonly string[] CustomNavigationHighlightParticles =
    [
        "particles/swift_particle_menu/menu_navigation_highlight_1.vpcf",
        "particles/swift_particle_menu/menu_navigation_highlight_2.vpcf",
        "particles/swift_particle_menu/menu_navigation_highlight_3.vpcf"
    ];

    private static readonly string[] PrecacheResources =
    [
        PreviewParticle,
        CustomRootParticle,
        CustomShellParticle,
        CustomPageTotalParticle,
        ..CustomItemParticles,
        ..CustomNavigationHighlightParticles,
        CustomHighlightParticle,
        CustomCursorParticle,
        BuiltinItemParticle,
        BuiltinHighlightParticle,
        HoverParticle,
        SelectParticle,
        OpenParticle
    ];

    private readonly Dictionary<int, MenuSession> sessions = [];
    private readonly List<KeyValuePair<int, MenuSession>> sessionTickSnapshot = [];
    private readonly HashSet<CHandle<CParticleSystem>> pendingParticleRemovals = [];
    private readonly Dictionary<int, long> chatOpenAtMs = [];
    private Guid? clientChatHookId;
    private IDisposable? configReloadSubscription;
    private MenuPage[] menuPages = DefaultMenuPages;
    private volatile ParticleMenuPluginConfig runtimeConfig = ParticleMenuPluginConfig.Normalize(null);

    private ParticleMenuPluginConfig RuntimeConfig => runtimeConfig;

    private ILogger<SwiftParticleMenuDemoPlugin> Logger =>
        Core.LoggerFactory.CreateLogger<SwiftParticleMenuDemoPlugin>();

    public override void Load(bool hotReload)
    {
        RegisterMenuHandlers();
        InitializeRuntimeConfiguration();
        InitializeBoxSoundFeature();
        InitializeDynamicTextDemoConfiguration();
        InitializeParticleAtlasPocConfiguration();
        InitializeParticleTextRuntime();
        InitializeSmbRuntime();
        menuPages = LoadMenuPages();
        Core.Event.OnPrecacheResource += OnPrecacheResource;
        Core.Event.OnTick += OnTick;
        Core.Event.OnClientKeyStateChanged += OnClientKeyStateChanged;
        Core.Event.OnClientConnected += OnParticleTextClientConnected;
        Core.Event.OnClientConnected += OnBoxSoundClientConnected;
        Core.Event.OnClientConnected += OnBlackjackClientConnected;
        Core.Event.OnClientConnected += OnSmbClientConnected;
        Core.Event.OnClientDisconnected += OnParticleTextClientDisconnected;
        Core.Event.OnClientDisconnected += OnBoxSoundClientDisconnected;
        Core.Event.OnClientDisconnected += OnBlackjackClientDisconnected;
        Core.Event.OnClientDisconnected += OnSmbClientDisconnected;
        clientChatHookId = Core.Command.HookClientChat(OnClientChat);
        Logger.LogInformation(
            "SwiftParticleMenuDemo loaded. SMB: !smb, smb_core_test. Blackjack: !bj / !blackjack. Box sound: !box. Tests: swift_particle_menu_test, swift_particle_menu_overlay_test [x] [y] [scale]. Menu: swift_particle_menu, pmenu, swift_particle_menu_close. Dynamic info: pspeed, pspeed_layout [x y scale|reload]. Atlas PoC: patlas, patlas_layout [x y scale|reload]. Particle text: ptext, ptext_set <rowId> <text>, ptext_auto [rowId], ptext_layout [x y scale|reload].");
    }

    public override void Unload()
    {
        configReloadSubscription?.Dispose();
        configReloadSubscription = null;
        Core.Event.OnPrecacheResource -= OnPrecacheResource;
        Core.Event.OnTick -= OnTick;
        Core.Event.OnClientKeyStateChanged -= OnClientKeyStateChanged;
        Core.Event.OnClientConnected -= OnParticleTextClientConnected;
        Core.Event.OnClientConnected -= OnBoxSoundClientConnected;
        Core.Event.OnClientConnected -= OnBlackjackClientConnected;
        Core.Event.OnClientConnected -= OnSmbClientConnected;
        Core.Event.OnClientDisconnected -= OnParticleTextClientDisconnected;
        Core.Event.OnClientDisconnected -= OnBoxSoundClientDisconnected;
        Core.Event.OnClientDisconnected -= OnBlackjackClientDisconnected;
        Core.Event.OnClientDisconnected -= OnSmbClientDisconnected;

        if (clientChatHookId is { } chatHookId)
        {
            Core.Command.UnhookClientChat(chatHookId);
            clientChatHookId = null;
        }

        foreach (var slot in sessions.Keys.ToArray())
        {
            CloseSession(slot, notify: false, reason: "unload");
        }

        ShutdownBoxSoundFeature();
        CloseAllBlackjackDemos("unload");
        CloseAllSmbDemos("unload");
        CloseAllDynamicTextDemos("unload");
        CloseAllParticleAtlasPocs("unload");
        CloseAllParticleTextDemos("unload");
        FlushPendingParticleRemovals("unload");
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
                "Particle menu config loaded from {Path}: W/S navigation={WsNavigation}, cursor interval={CursorInterval}ms, X step={CursorXStep:F4}, row step={CursorRowStep:F3}.",
                Core.Configuration.GetConfigPath(RuntimeConfigFileName),
                normalized.Input.EnableWsNavigation,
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
        var resourceCount = 0;
        AddBoxSoundPrecacheResources(@event, ref resourceCount);
        AddBlackjackPrecacheResources(@event, ref resourceCount);
        AddSmbPrecacheResources(@event, ref resourceCount);
        foreach (var resource in PrecacheResources)
        {
            @event.AddItem(resource);
            resourceCount++;
        }

        PrecacheDynamicTextDemo(@event, ref resourceCount);
        PrecacheParticleAtlasPoc(@event, ref resourceCount);
        PrecacheParticleTextDemo(@event, ref resourceCount);

        for (var page = 1; page <= menuPages.Length; page++)
        {
            @event.AddItem($"particles/swift_particle_menu/menu_page_{page}_status.vpcf");
            resourceCount++;
            for (var item = 1; item <= ItemCount; item++)
            {
                @event.AddItem($"particles/swift_particle_menu/menu_page_{page}_item_{item}.vpcf");
                resourceCount++;
            }
        }

        Logger.LogInformation("SwiftParticleMenuDemo added {Count} resources to the precache manifest.", resourceCount);
    }

    private MenuPage[] LoadMenuPages()
    {
        var fallbackPages = DefaultMenuPages
            .Select(page => new MenuPage(
                page.Labels.ToArray(),
                page.ActionIds.ToArray(),
                page.Enabled.ToArray(),
                page.TargetPages.ToArray(),
                page.PreviousPage,
                page.NextPage,
                page.MenuId))
            .ToArray();
        var configPath = Path.Combine(Core.PluginPath, "menu_config.json");

        if (!File.Exists(configPath))
        {
            Logger.LogInformation("Menu config not found at {Path}; using built-in pages.", configPath);
            return fallbackPages;
        }

        try
        {
            using var document = JsonDocument.Parse(File.ReadAllText(configPath));
            if (document.RootElement.TryGetProperty("itemsPerPage", out var itemsPerPageElement) &&
                (!itemsPerPageElement.TryGetInt32(out var itemsPerPage) || itemsPerPage != ItemCount))
            {
                Logger.LogWarning(
                    "Menu config {Path} declares itemsPerPage={ConfiguredCount}, but this particle layout requires exactly {ItemCount}; using built-in pages.",
                    configPath,
                    itemsPerPageElement.ToString(),
                    ItemCount);
                return fallbackPages;
            }

            var pages = new List<MenuPage>();
            if (document.RootElement.TryGetProperty("pages", out var pagesElement) &&
                pagesElement.ValueKind == JsonValueKind.Array)
            {
                foreach (var pageElement in pagesElement.EnumerateArray())
                {
                    var pageIndex = pages.Count;
                    if (!pageElement.TryGetProperty("items", out var itemsElement) ||
                        !TryReadMenuPage(itemsElement, pageIndex, out var page))
                    {
                        Logger.LogWarning(
                            "Menu config {Path} contains an invalid page; every page must contain exactly {Count} items and every enabled item must have a title.",
                            configPath,
                            ItemCount);
                        return fallbackPages;
                    }

                    if (!TryReadPageReference(pageElement, "previousPage", out var previousPage) ||
                        !TryReadPageReference(pageElement, "nextPage", out var nextPage))
                    {
                        Logger.LogWarning("Menu config {Path} contains an invalid page navigation reference.", configPath);
                        return fallbackPages;
                    }

                    pages.Add(page with
                    {
                        PreviousPage = previousPage,
                        NextPage = nextPage,
                        MenuId = pageElement.TryGetProperty("menuId", out var menuIdElement) &&
                            menuIdElement.ValueKind == JsonValueKind.String
                            ? menuIdElement.GetString()
                            : null
                    });
                }
            }
            else if (document.RootElement.TryGetProperty("items", out var legacyItemsElement) &&
                TryReadMenuPage(legacyItemsElement, 0, out var legacyPage))
            {
                pages.Add(legacyPage);
            }

            if (pages.Count == 0)
            {
                Logger.LogWarning("Menu config {Path} does not contain any valid pages; using built-in pages.", configPath);
                return fallbackPages;
            }

            if (pages.Any(page => !HasValidPageReferences(page, pages.Count)))
            {
                Logger.LogWarning("Menu config {Path} contains a navigation target outside its page range; using built-in pages.", configPath);
                return fallbackPages;
            }

            Logger.LogInformation(
                "Loaded {PageCount} menu pages with {ItemCount} items each from {Path}.",
                pages.Count,
                ItemCount,
                configPath);
            return pages.ToArray();
        }
        catch (Exception ex)
        {
            Logger.LogWarning(ex, "Failed to load menu pages from {Path}; using built-in pages.", configPath);
            return fallbackPages;
        }
    }

    private static bool TryReadMenuPage(JsonElement itemsElement, int pageIndex, out MenuPage page)
    {
        page = new MenuPage([], [], [], [], null, null, null);
        if (itemsElement.ValueKind != JsonValueKind.Array || itemsElement.GetArrayLength() != ItemCount)
            return false;

        var labels = new string[ItemCount];
        var actionIds = new string[ItemCount];
        var enabledItems = new bool[ItemCount];
        var targetPages = new int?[ItemCount];
        var index = 0;
        foreach (var itemElement in itemsElement.EnumerateArray())
        {
            var enabled = true;
            if (itemElement.TryGetProperty("enabled", out var enabledElement))
            {
                if (enabledElement.ValueKind is not (JsonValueKind.True or JsonValueKind.False))
                    return false;

                enabled = enabledElement.GetBoolean();
            }

            if (!itemElement.TryGetProperty("title", out var titleElement) ||
                titleElement.ValueKind != JsonValueKind.String ||
                (enabled && string.IsNullOrWhiteSpace(titleElement.GetString())))
            {
                return false;
            }

            var actionId = $"page_{pageIndex + 1}_item_{index + 1}";
            if (itemElement.TryGetProperty("id", out var idElement))
            {
                if (idElement.ValueKind != JsonValueKind.String ||
                    string.IsNullOrWhiteSpace(idElement.GetString()))
                {
                    return false;
                }

                actionId = idElement.GetString()!;
            }

            labels[index] = titleElement.GetString() ?? string.Empty;
            actionIds[index] = actionId;
            enabledItems[index] = enabled;
            if (itemElement.TryGetProperty("targetPage", out var targetPageElement))
            {
                if (targetPageElement.ValueKind != JsonValueKind.Null &&
                    (!targetPageElement.TryGetInt32(out var targetPage) || targetPage < 1))
                    return false;

                if (targetPageElement.ValueKind != JsonValueKind.Null)
                    targetPages[index] = targetPageElement.GetInt32() - 1;
            }
            index++;
        }

        page = new MenuPage(labels, actionIds, enabledItems, targetPages, null, null, null);
        return true;
    }

    private static bool TryReadPageReference(JsonElement pageElement, string propertyName, out int? pageIndex)
    {
        pageIndex = null;
        if (!pageElement.TryGetProperty(propertyName, out var element))
            return true;

        if (element.ValueKind == JsonValueKind.Null)
            return true;

        if (!element.TryGetInt32(out var page) || page < 1)
            return false;

        pageIndex = page - 1;
        return true;
    }

    private static bool HasValidPageReferences(MenuPage page, int pageCount) =>
        page.TargetPages.All(target => target is null || target.Value < pageCount) &&
        (page.PreviousPage is null || page.PreviousPage.Value < pageCount) &&
        (page.NextPage is null || page.NextPage.Value < pageCount);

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

        ActivateHoverTarget(session, "command");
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

    /// <summary>
    /// Opens the configured image-material menu for a player without routing a
    /// command or chat message. Call from the game thread.
    /// </summary>
    /// <remarks>
    /// Any existing menu session for the player is safely replaced. The method
    /// returns <see langword="false"/> when the player is invalid, dead, or a
    /// view pose cannot be obtained.
    /// </remarks>
    public bool TryOpenParticleMenu(IPlayer player)
    {
        ArgumentNullException.ThrowIfNull(player);
        if (!player.IsValid)
            return false;

        OpenMenuForPlayer(
            player,
            _ => { },
            useCustomMaterials: true,
            MenuFollowMode.FollowView,
            "api");
        return sessions.TryGetValue(player.Slot, out var session) && !session.Closing;
    }

    /// <summary>
    /// Closes an active configured menu without notifying the player. Call from
    /// the game thread.
    /// </summary>
    public bool TryCloseParticleMenu(int playerSlot)
    {
        if (!sessions.ContainsKey(playerSlot))
            return false;

        CloseSession(playerSlot, notify: false, reason: "api");
        return true;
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
        CloseBoxSoundMenu(player.Slot, notify: false, reason: "open-particle-menu");

        try
        {
            var settings = RuntimeConfig;
            var pose = BuildMenuPose(eye, viewAngles, followMode, settings);
            var session = new MenuSession(player.Slot, pose, useCustomMaterials, followMode, settings, menuPages)
            {
                LastButtons = player.PressedButtons,
                LastViewAngles = viewAngles,
                HudCursorX = settings.Hud.ItemX,
                HudCursorRowPosition = 0f
            };
            if (settings.Input.EnableWsNavigation)
            {
                FreezePlayerForMenu(player, session);
            }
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
                    CreateCompositeHudLayout(
                        settings,
                        selection: 1,
                        page: 0,
                        cursorX: session.HudCursorX,
                        cursorRowPosition: session.HudCursorRowPosition));
                session.HoverIndex = 0;
                session.HudSelection = 1;
                session.HudPage = 0;
                session.SentHudCursorX = session.HudCursorX;
                session.SentHudCursorRowPosition = session.HudCursorRowPosition;

                for (var i = 0; i < ItemCount; i++)
                {
                    var localY = ((ItemCount - 1) * settings.World.ItemSpacing * 0.5f) -
                        (i * settings.World.ItemSpacing);
                    var logicalPosition = pose.Center + (pose.Up * localY);
                    session.Items.Add(new MenuItem(
                        i,
                        session.Pages[0].Labels[i],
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
                        session.Pages[0].Labels[i],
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
                        session.Pages[0].Labels[i],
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
                ? settings.Input.EnableWsNavigation
                    ? "Move the mouse or use W/S to highlight; footer buttons change page or close; E/Mouse1 activates."
                    : "Move the mouse to highlight; footer buttons change page or close; E/Mouse1 activates."
                : "Aim to hover, Mouse1/E selects, R/Esc closes.";
            var modeLabel = GetModeLabel(followMode);

            Logger.LogInformation(
                "Particle menu opened for slot {Slot} via {Source}; mode={Mode}; hudOverlay={Hud}; pages={PageCount}; itemsPerPage={ItemCount}.",
                player.Slot,
                source,
                modeLabel,
                useHudOverlay,
                session.Pages.Count,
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
        // CP17 = (lifetime, alpha, current page + 1). Page zero therefore
        // preserves the historical Z=1 value used by fallback particles.
        // CP33 = (overlay X, overlay Y, virtual cursor X).
        // CP34 = (overlay scale, hover target, virtual cursor Y).
        particle.ServerControlPointAssignments[0] = 16;
        particle.ServerControlPoints[0] = layout.Color;

        particle.ServerControlPointAssignments[1] = 17;
        particle.ServerControlPoints[1] = new Vector(1000000000f, 1f, layout.Page + 1f);

        particle.ServerControlPointAssignments[2] = 33;
        particle.ServerControlPoints[2] = new Vector(layout.X, layout.Y, layout.CursorX);

        particle.ServerControlPointAssignments[3] = 34;
        particle.ServerControlPoints[3] = new Vector(layout.Scale, layout.Frame ?? 0f, layout.CursorY);

        particle.ServerControlPointAssignmentsUpdated();
        particle.ServerControlPointsUpdated();

        var logger = Logger;
        if (logger.IsEnabled(LogLevel.Debug))
        {
            logger.LogDebug(
                "Applied overlay CPs to entity {Index}: CP16=({R:F0},{G:F0},{B:F0}), CP17=(1e9,1,{Page}), CP33=({X:F3},{Y:F3},{CursorX:F3}), CP34=({Scale:F3},{Hover:F0},{CursorY:F3}).",
                particle.Index,
                layout.Color.X,
                layout.Color.Y,
                layout.Color.Z,
                layout.Page + 1,
                layout.X,
                layout.Y,
                layout.CursorX,
                layout.Scale,
                layout.Frame ?? 0,
                layout.CursorY);
        }
    }

    private HookResult OnClientChat(int playerId, string text, bool teamOnly)
    {
        var command = FirstToken(text.Trim());
        if (IsSmbChatAlias(command))
            return ToggleSmbFromChat(playerId, text, teamOnly);

        if (IsBlackjackChatAlias(command))
            return ToggleBlackjackFromChat(playerId, text, teamOnly);

        if (IsBoxSoundChatAlias(command))
            return OpenBoxSoundMenuFromChat(playerId, text, teamOnly);

        if (IsParticleTextDemoChatAlias(command))
            return ToggleParticleTextDemoFromChat(playerId, text, teamOnly);

        if (IsParticleAtlasPocChatAlias(command))
            return ToggleParticleAtlasPocFromChat(playerId, text, teamOnly);

        if (IsDynamicTextDemoChatAlias(command))
            return ToggleDynamicTextDemoFromChat(playerId, text, teamOnly);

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
        if (TryHandleSmbKeyEvent(@event))
            return;

        if (TryHandleBlackjackKeyEvent(@event))
            return;

        // The box menu is modal while open. Give it first refusal so E/Mouse1
        // selects its tile and R/Esc closes it even if an information demo is
        // also visible for the same player.
        if (TryHandleBoxSoundKeyEvent(@event))
            return;

        if (HandleParticleTextDemoKey(@event))
            return;

        if (HandleParticleAtlasPocKey(@event))
            return;

        if (HandleDynamicTextDemoKey(@event))
            return;

        if (!@event.Pressed ||
            !sessions.TryGetValue(@event.PlayerId, out var session) ||
            session.Closing)
        {
            return;
        }

        if (@event.Key == KeyKind.E || @event.Key == KeyKind.Mouse1)
        {
            ActivateHoverTarget(session, $"key:{@event.Key}");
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
        TickSmbDemos();
        TickBlackjackDemos();
        TickBoxSoundFeature();

        if (sessions.Count != 0)
        {
            sessionTickSnapshot.Clear();
            foreach (var entry in sessions)
            {
                sessionTickSnapshot.Add(entry);
            }

            foreach (var (slot, session) in sessionTickSnapshot)
            {
                if (!sessions.TryGetValue(slot, out var currentSession) ||
                    !ReferenceEquals(currentSession, session))
                {
                    continue;
                }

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

        TickDynamicTextDemos();
        TickParticleAtlasPocs();
        TickParticleTextDemos();
    }

    private void TickSession(int slot, MenuSession session)
    {
        var player = Core.PlayerManager.GetPlayer(slot);
        if (player?.IsValid != true || !player.IsAlive || player.PlayerPawn is null)
        {
            CloseSession(slot, notify: false, reason: "invalid-player");
            return;
        }

        SyncPlayerMovementForMenu(player, session);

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

        if (RuntimeConfig.Input.EnableWsNavigation)
        {
            // Read optional navigation from the raw button bitset. Some Swiftly
            // key-state event builds report W/S inconsistently; raw movement bits
            // preserve physical direction and edge semantics.
            var wPressed = HasButton(pressed, GameButtonFlags.W);
            var sPressed = HasButton(pressed, GameButtonFlags.S);
            if (wPressed != sPressed)
            {
                MoveHover(session, wPressed ? -1 : 1, wPressed ? "button:W" : "button:S");
                return;
            }
        }

        if (HasButton(pressed, GameButtonFlags.Mouse1) ||
            HasButton(pressed, GameButtonFlags.E))
        {
            ActivateHoverTarget(session, "button");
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

        var row = (int)MathF.Floor(session.HudCursorRowPosition + 0.5f);
        if (row >= 0 && row < session.Items.Count)
            return session.Pages[session.PageIndex].Enabled[row] ? row : -1;

        if (row != ItemCount || !session.UseHudOverlay)
            return -1;

        var cursorX = session.HudCursorX;
        if (cursorX <= PreviousPageCursorMaxX)
            return session.PageIndex > 0 ? PreviousPageHover : -1;

        if (cursorX >= NextPageCursorMinX && cursorX <= NextPageCursorMaxX)
            return session.PageIndex + 1 < session.Pages.Count ? NextPageHover : -1;

        return cursorX >= CloseMenuCursorMinX ? CloseMenuHover : -1;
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
                return session.Pages[session.PageIndex].Enabled[item.Index] ? item.Index : -1;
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
        var next = current >= 0 && current < session.Items.Count
            ? current
            : direction > 0 ? -1 : 0;
        var foundEnabledItem = false;
        for (var attempt = 0; attempt < session.Items.Count; attempt++)
        {
            next = (next + direction) % session.Items.Count;
            if (next < 0)
                next += session.Items.Count;

            if (!session.Pages[session.PageIndex].Enabled[next])
                continue;

            foundEnabledItem = true;
            break;
        }

        if (!foundEnabledItem)
            return;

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
            ? CreateCompositeHudLayout(
                session.Settings,
                selection: 0,
                page: session.PageIndex)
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

        var selection = session.HoverIndex >= 0 && session.HoverIndex <= CloseMenuHover
            ? session.HoverIndex + 1
            : 0;
        var selectionChanged = session.HudSelection != selection;
        var pageChanged = session.HudPage != session.PageIndex;
        var network = RuntimeConfig.Network;
        var cursorMoved = MathF.Abs(session.HudCursorX - session.SentHudCursorX) >= network.CursorXStep ||
            MathF.Abs(session.HudCursorRowPosition - session.SentHudCursorRowPosition) >= network.CursorRowStep;
        var now = Environment.TickCount64;
        if (!force && !selectionChanged && !pageChanged &&
            (!cursorMoved || now - session.LastHudCursorSyncAtMs < network.CursorSyncIntervalMs))
            return;

        ApplyHudLayout(
            session.Panel,
            CreateCompositeHudLayout(
                session.Settings,
                selection,
                session.PageIndex,
                session.HudCursorX,
                session.HudCursorRowPosition));
        session.HudSelection = selection;
        session.HudPage = session.PageIndex;
        session.SentHudCursorX = session.HudCursorX;
        session.SentHudCursorRowPosition = session.HudCursorRowPosition;
        session.LastHudCursorSyncAtMs = now;
    }

    private static HudParticleLayout CreateCompositeHudLayout(
        ParticleMenuPluginConfig settings,
        int selection,
        int page = 0,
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
            selection,
            cursorX ?? hud.ItemX,
            firstRowRendererY + (cursorRowPosition * HudRowRendererSpacing),
            page);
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

    private void ActivateHoverTarget(MenuSession session, string source)
    {
        var now = Environment.TickCount64;
        if (now < session.NextActivationAtMs)
        {
            Logger.LogDebug(
                "MENU_ACTIVATION_DEBOUNCED slot={Slot} source={Source}.",
                session.Slot,
                source);
            return;
        }

        // Both the raw button-edge poll and the key-state callback can report
        // the same physical press. A submenu changes the page synchronously,
        // so without this short gate that one press can activate the item at
        // the same cursor position on the child page as well.
        session.NextActivationAtMs = now + 180;
        switch (session.HoverIndex)
        {
            case PreviousPageHover:
                ChangePage(session, -1, source);
                break;
            case NextPageHover:
                ChangePage(session, 1, source);
                break;
            case CloseMenuHover:
                CloseSession(session.Slot, notify: true, reason: "navigation-close");
                break;
            default:
                SelectItem(session, session.HoverIndex, source);
                break;
        }
    }

    private void ChangePage(MenuSession session, int direction, string source)
    {
        if (!session.UseHudOverlay || direction == 0)
            return;

        var currentPage = session.Pages[session.PageIndex];
        var nextPage = direction < 0
            ? currentPage.PreviousPage ?? Math.Max(0, session.PageIndex - 1)
            : currentPage.NextPage ?? Math.Min(session.Pages.Count - 1, session.PageIndex + 1);
        if (nextPage == session.PageIndex)
            return;

        var previousPage = session.PageIndex;
        session.PageIndex = nextPage;
        SetHoverIndex(session, ComputeHudCursorHover(session));
        ApplyCompositeHudState(session, force: true);

        var player = Core.PlayerManager.GetPlayer(session.Slot);
        if (player?.IsValid == true)
        {
            PlayMenuSound(player, SelectSound);
        }

        Logger.LogInformation(
            "MENU_PAGE slot={Slot} source={Source} from={FromPage} to={ToPage} pages={PageCount}.",
            session.Slot,
            source,
            previousPage + 1,
            nextPage + 1,
            session.Pages.Count);
    }

    private void SelectItem(MenuSession session, int index, string source)
    {
        if (session.Closing)
            return;

        if (index < 0 || index >= session.Items.Count)
            return;

        var page = session.Pages[session.PageIndex];
        if (!page.Enabled[index])
            return;

        var item = session.Items[index];
        var label = page.Labels[index];
        SetHoverIndex(session, index);
        if (!session.UseHudOverlay)
        {
            TryDispatchParticle(session.Slot, session.Panel ?? item.Particle, SelectParticle);
        }

        var player = Core.PlayerManager.GetPlayer(session.Slot);
        if (player?.IsValid == true)
        {
            PlayMenuSound(player, SelectSound);
            if (page.TargetPages[index] is { } targetPage)
            {
                NavigateToPage(session, targetPage, source, label);
                return;
            }

            try
            {
                HandleMenuAction(
                    player,
                    new MenuActionContext(page.ActionIds[index], label, session.PageIndex, index, source));
            }
            catch (Exception ex)
            {
                Logger.LogError(
                    ex,
                    "Menu action {ActionId} failed for slot {Slot}.",
                    page.ActionIds[index],
                    session.Slot);
                player.SendChat($"[ParticleMenu] Action '{page.ActionIds[index]}' failed.");
            }
        }

        session.Closing = true;
        CloseSession(session.Slot, notify: false, reason: "selected");
    }

    private void NavigateToPage(MenuSession session, int targetPage, string source, string label)
    {
        if (targetPage < 0 || targetPage >= session.Pages.Count)
            return;

        var previousPage = session.PageIndex;
        session.PageIndex = targetPage;
        SetHoverIndex(session, ComputeHudCursorHover(session));
        ApplyCompositeHudState(session, force: true);
        Logger.LogInformation(
            "MENU_SUBMENU slot={Slot} source={Source} from={FromPage} to={ToPage} label={Label}.",
            session.Slot,
            source,
            previousPage + 1,
            targetPage + 1,
            label);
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
        return reason is "command" or "button" or "cancelselect" or "lastinv" or "selected" or "navigation-close" ||
            reason.StartsWith("key:", StringComparison.OrdinalIgnoreCase);
    }

    private void SyncPlayerMovementForMenu(IPlayer player, MenuSession session)
    {
        if (RuntimeConfig.Input.EnableWsNavigation)
        {
            FreezePlayerForMenu(player, session);
        }
        else
        {
            RestorePlayerAfterMenu(player, session);
        }
    }

    private void FreezePlayerForMenu(IPlayer player, MenuSession session)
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
                if (!sessions.TryGetValue(session.Slot, out var activeSession) ||
                    !ReferenceEquals(activeSession, session) ||
                    !session.MoveFrozen ||
                    !RuntimeConfig.Input.EnableWsNavigation ||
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
        pendingParticleRemovals.Add(handle);

        Core.Scheduler.DelayBySeconds(delaySeconds, () =>
        {
            if (!handle.IsValid)
            {
                pendingParticleRemovals.Remove(handle);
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
        string reason,
        bool requireKillControlPoint = true)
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
            // X = particle lifetime/kill channel, Y = resource-specific,
            // Z = current page + 1 or glyph sequence.
            //
            // Particle-text resources deliberately treat zero as persistent
            // and visible so they cannot die before CP replication. Negative
            // values remain a universal kill signal for both old and new VPCFs.
            // Keep the resource-specific Y channel at zero during removal.
            // Snapshot glyphs consume CP17.x as their decay signal; the
            // entity then remains briefly so that this update is replicated.
            particle.ServerControlPoints[cp17Slot] = new Vector(-1f, 0f, 0f);
            particle.ServerControlPointsUpdated();

            if (IsRoutineParticleTextRemoval(reason))
            {
                Logger.LogDebug(
                    "Sent client-side kill to particle {Index}: CP17=(-1,0,0); reason={Reason}.",
                    entityIndex,
                    reason);
            }
            else
            {
                Logger.LogInformation(
                    "Sent client-side kill to particle {Index}: CP17=(-1,0,0); reason={Reason}.",
                    entityIndex,
                    reason);
            }
        }
        else
        {
            if (requireKillControlPoint)
            {
                Logger.LogWarning(
                    "Could not find CP17 assignment for particle {Index}; falling back to delayed entity cleanup; reason={Reason}.",
                    entityIndex,
                    reason);
            }
            else
            {
                Logger.LogDebug(
                    "Particle {Index} uses fixed lifetime/alpha; using delayed entity cleanup; reason={Reason}.",
                    entityIndex,
                    reason);
            }
        }

        // Keep the entity alive briefly so either the CP17 kill update or the
        // StopPlayEndCap transition reaches the client before final removal.
        var handle = Core.EntitySystem.GetRefEHandle(particle);
        pendingParticleRemovals.Add(handle);
        Core.Scheduler.DelayBySeconds(0.05f, () =>
        {
            if (!handle.IsValid)
                return;

            var value = handle.Value;
            if (value?.IsValidEntity != true)
                return;

            value.AcceptInput<string>("StopPlayEndCap", string.Empty);
            value.Active = false;
            value.ActiveUpdated();
        });
        Core.Scheduler.DelayBySeconds(0.35f, () =>
        {
            if (!handle.IsValid)
            {
                pendingParticleRemovals.Remove(handle);
                Logger.LogInformation(
                    "Final cleanup skipped for particle {Index}; handle already invalid; reason={Reason}.",
                    entityIndex,
                    reason);
                return;
            }

            DespawnEntity(handle.Value, reason);
            pendingParticleRemovals.Remove(handle);
        });
    }

    private void FlushPendingParticleRemovals(string reason)
    {
        if (pendingParticleRemovals.Count == 0)
            return;

        var handles = pendingParticleRemovals.ToArray();
        pendingParticleRemovals.Clear();
        foreach (var handle in handles)
        {
            if (!handle.IsValid)
                continue;

            DespawnEntity(
                handle.Value,
                $"pending-particle-flush:{reason}");
        }

        Logger.LogInformation(
            "Flushed {Count} pending particle removal handle(s); reason={Reason}.",
            handles.Length,
            reason);
    }

    private void DespawnEntity(
        CEntityInstance? entity,
        string reason = "unspecified")
    {
        if (entity?.IsValidEntity != true)
            return;

        var entityIndex = entity.Index;

        if (entity is CParticleSystem particle)
        {
            try
            {
                particle.AcceptInput<string>(
                    "DestroyImmediately",
                    string.Empty);
                particle.Active = false;
                particle.ActiveUpdated();
            }
            catch (Exception ex)
            {
                Logger.LogDebug(
                    ex,
                    "Failed to stop particle entity {Index}; continuing with direct despawn; reason={Reason}.",
                    entityIndex,
                    reason);
            }
        }

        try
        {
            if (!entity.IsValidEntity)
            {
                Logger.LogDebug(
                    "Particle entity {Index} became invalid before direct despawn; reason={Reason}.",
                    entityIndex,
                    reason);
                return;
            }

            entity.Despawn();

            if (IsRoutineParticleTextRemoval(reason))
            {
                Logger.LogDebug(
                    "Removed particle entity {Index} after client-side kill; reason={Reason}.",
                    entityIndex,
                    reason);
            }
            else
            {
                Logger.LogInformation(
                    "Removed particle entity {Index} after client-side kill; reason={Reason}.",
                    entityIndex,
                    reason);
            }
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

    private static bool IsRoutineParticleTextRemoval(string reason) =>
        reason.StartsWith(
            "particle-text-",
            StringComparison.Ordinal);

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
        ParticleMenuPluginConfig settings,
        IReadOnlyList<MenuPage> pages)
    {
        public int Slot { get; } = slot;
        public MenuPose Pose { get; set; } = pose;
        public bool UsesCustomMaterials { get; } = usesCustomMaterials;
        public MenuFollowMode FollowMode { get; } = followMode;
        public ParticleMenuPluginConfig Settings { get; } = settings;
        public IReadOnlyList<MenuPage> Pages { get; } = pages;
        public bool UseHudOverlay =>
            UsesCustomMaterials && FollowMode == MenuFollowMode.FollowView;
        public CParticleSystem? Header { get; set; }
        public CParticleSystem? Panel { get; set; }
        public int HudSelection { get; set; } = -1;
        public int HudPage { get; set; } = -1;
        public int PageIndex { get; set; }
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
        public long NextActivationAtMs { get; set; }
        public GameButtonFlags LastButtons { get; set; }
        public bool Closing { get; set; }
        public bool MoveFrozen { get; set; }
        public MoveType_t? OriginalMoveType { get; set; }
        public MoveType_t? OriginalActualMoveType { get; set; }
    }

    private sealed record MenuPage(
        string[] Labels,
        string[] ActionIds,
        bool[] Enabled,
        int?[] TargetPages,
        int? PreviousPage,
        int? NextPage,
        string? MenuId);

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
        float CursorY = 0f,
        int Page = 0);

    private sealed record MenuPose(
        Vector Center,
        Vector Normal,
        Vector Right,
        Vector Up,
        QAngle SpriteAngles);
}
