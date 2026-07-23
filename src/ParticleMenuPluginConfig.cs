namespace SwiftParticleMenuDemo;

public sealed class ParticleMenuPluginConfig
{
    public HudMenuConfig Hud { get; set; } = new();
    public WorldMenuConfig World { get; set; } = new();
    public ParticleMenuInputConfig Input { get; set; } = new();
    public ParticleMenuNetworkConfig Network { get; set; } = new();

    internal static ParticleMenuPluginConfig Normalize(ParticleMenuPluginConfig? source)
    {
        source ??= new ParticleMenuPluginConfig();
        var hud = source.Hud ?? new HudMenuConfig();
        var world = source.World ?? new WorldMenuConfig();
        var input = source.Input ?? new ParticleMenuInputConfig();
        var network = source.Network ?? new ParticleMenuNetworkConfig();

        var normalizedWorld = new WorldMenuConfig
        {
            ScreenDistance = Math.Clamp(world.ScreenDistance, 16f, 512f),
            WorldDistance = Math.Clamp(world.WorldDistance, 16f, 512f),
            ItemHalfWidth = Math.Clamp(world.ItemHalfWidth, 1f, 256f),
            ItemHalfHeight = Math.Clamp(world.ItemHalfHeight, 0.1f, 64f),
            ItemSpacing = Math.Clamp(world.ItemSpacing, 0.1f, 128f),
            HighlightDepthOffset = Math.Clamp(world.HighlightDepthOffset, 0f, 16f),
            MaxInteractDistance = Math.Clamp(world.MaxInteractDistance, 32f, 2048f)
        };
        normalizedWorld.MaxInteractDistance = Math.Max(
            normalizedWorld.MaxInteractDistance,
            Math.Max(normalizedWorld.ScreenDistance, normalizedWorld.WorldDistance));

        var preset = ResolveHudPositionPreset(hud.PositionPreset);
        return new ParticleMenuPluginConfig
        {
            Hud = new HudMenuConfig
            {
                ItemScale = Math.Clamp(hud.ItemScale, 0.02f, 2f),
                HighlightScale = Math.Clamp(hud.HighlightScale, 0.02f, 2f),
                PositionPreset = preset.Name,
                ItemX = preset.X ?? Math.Clamp(hud.ItemX, -5f, 5f),
                TopY = Math.Clamp(hud.TopY, -5f, 5f),
                PanelY = preset.Y ?? Math.Clamp(hud.PanelY, -5f, 5f),
                PanelScale = Math.Clamp(hud.PanelScale, 0.02f, 2f),
                ItemSpacing = Math.Clamp(hud.ItemSpacing, 0.05f, 3f),
                HighlightYOffset = Math.Clamp(hud.HighlightYOffset, -3f, 3f),
                CursorSensitivityX = Math.Clamp(hud.CursorSensitivityX, 0.001f, 0.25f),
                CursorRowsPerPitchDegree = Math.Clamp(hud.CursorRowsPerPitchDegree, 0.01f, 1f),
                CursorXLimit = Math.Clamp(hud.CursorXLimit, 0.05f, 2f)
            },
            World = normalizedWorld,
            Input = new ParticleMenuInputConfig
            {
                EnableWsNavigation = input.EnableWsNavigation
            },
            Network = new ParticleMenuNetworkConfig
            {
                CursorXStep = Math.Clamp(network.CursorXStep, 0.0001f, 0.1f),
                CursorRowStep = Math.Clamp(network.CursorRowStep, 0.001f, 0.5f),
                CursorSyncIntervalMs = Math.Clamp(network.CursorSyncIntervalMs, 5L, 250L),
                TransmitRefreshIntervalMs = Math.Clamp(network.TransmitRefreshIntervalMs, 100L, 10_000L)
            }
        };
    }

    private static (string Name, float? X, float? Y) ResolveHudPositionPreset(string? value) =>
        value?.Trim().ToLowerInvariant() switch
        {
            "topleft" or "top_left" => ("TopLeft", -0.70f, 0.62f),
            "topright" or "top_right" => ("TopRight", 0.70f, 0.62f),
            "bottomleft" or "bottom_left" => ("BottomLeft", -0.70f, -0.62f),
            "bottomright" or "bottom_right" => ("BottomRight", 0.70f, -0.62f),
            "left" or "leftcenter" or "left_center" => ("LeftCenter", -0.70f, 0.10f),
            "right" or "rightcenter" or "right_center" => ("RightCenter", 0.70f, 0.10f),
            "center" => ("Center", 0f, 0.10f),
            _ => ("Custom", null, null)
        };
}

public sealed class ParticleMenuInputConfig
{
    public bool EnableWsNavigation { get; set; } = false;
}

public sealed class HudMenuConfig
{
    /// <summary>Custom, TopLeft, TopRight, BottomLeft, BottomRight, Center, LeftCenter, or RightCenter.</summary>
    public string PositionPreset { get; set; } = "Center";
    public float ItemScale { get; set; } = 0.18f;
    public float HighlightScale { get; set; } = 0.18f;
    public float ItemX { get; set; } = 0f;
    public float TopY { get; set; } = 1.35f;
    public float PanelY { get; set; } = 0.10f;
    public float PanelScale { get; set; } = 0.44f;
    public float ItemSpacing { get; set; } = 0.54f;
    public float HighlightYOffset { get; set; } = 0f;
    public float CursorSensitivityX { get; set; } = 0.042f;
    public float CursorRowsPerPitchDegree { get; set; } = 0.20f;
    public float CursorXLimit { get; set; } = 0.66f;
}

public sealed class WorldMenuConfig
{
    public float ScreenDistance { get; set; } = 72f;
    public float WorldDistance { get; set; } = 115f;
    public float ItemHalfWidth { get; set; } = 32f;
    public float ItemHalfHeight { get; set; } = 4.2f;
    public float ItemSpacing { get; set; } = 8.2f;
    public float HighlightDepthOffset { get; set; } = 0.65f;
    public float MaxInteractDistance { get; set; } = 260f;
}

public sealed class ParticleMenuNetworkConfig
{
    public float CursorXStep { get; set; } = 0.004f;
    public float CursorRowStep { get; set; } = 0.02f;
    public long CursorSyncIntervalMs { get; set; } = 15;
    public long TransmitRefreshIntervalMs { get; set; } = 1000;
}
