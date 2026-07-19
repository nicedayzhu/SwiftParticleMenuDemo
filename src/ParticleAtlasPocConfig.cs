namespace SwiftParticleMenuDemo;

internal sealed class ParticleAtlasPocConfig
{
    public float X { get; set; } = 0.0f;
    public float Y { get; set; } = 0.0f;
    public float Scale { get; set; } = 0.45f;

    internal static ParticleAtlasPocConfig Normalize(
        ParticleAtlasPocConfig? source)
    {
        source ??= new ParticleAtlasPocConfig();
        return new ParticleAtlasPocConfig
        {
            X = Math.Clamp(source.X, -5f, 5f),
            Y = Math.Clamp(source.Y, -5f, 5f),
            Scale = Math.Clamp(source.Scale, 0.05f, 2f)
        };
    }

    internal ParticleAtlasPocConfig Copy()
    {
        return Normalize(this);
    }
}
