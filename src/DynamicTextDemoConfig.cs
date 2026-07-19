namespace SwiftParticleMenuDemo;

internal sealed class DynamicTextDemoConfig
{
    public float X { get; set; } = 0.55f;
    public float Y { get; set; } = 0.55f;
    public float Scale { get; set; } = 0.45f;
    public long UpdateIntervalMs { get; set; } = 100;
    public int MaximumDisplayValue { get; set; } = 9999;

    internal static DynamicTextDemoConfig Normalize(DynamicTextDemoConfig? source)
    {
        source ??= new DynamicTextDemoConfig();
        return new DynamicTextDemoConfig
        {
            X = Math.Clamp(source.X, -5f, 5f),
            Y = Math.Clamp(source.Y, -5f, 5f),
            Scale = Math.Clamp(source.Scale, 0.05f, 2f),
            UpdateIntervalMs = Math.Clamp(source.UpdateIntervalMs, 50L, 1000L),
            MaximumDisplayValue = Math.Clamp(source.MaximumDisplayValue, 9, 9999)
        };
    }

    internal DynamicTextDemoConfig Copy()
    {
        return Normalize(this);
    }
}
