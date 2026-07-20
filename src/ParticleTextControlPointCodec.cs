using SwiftlyS2.Shared.Misc;
using SwiftlyS2.Shared.Natives;
using SwiftlyS2.Shared.SchemaDefinitions;

namespace SwiftParticleMenuDemo;

/// <summary>
/// Writes fixed-slot glyph and HUD layout data into replicated control points.
/// </summary>
public static class ParticleTextControlPointCodec
{
    private const float PersistentLifetime = 1000000000f;
    private const float VisibleAlpha = 1f;

    public static void SetPanelLayout(
        CParticleSystem particle,
        float x,
        float y,
        float scale)
    {
        SetControlPoints(
            particle,
            [0, 0, 0, 0, 0, 0, 0],
            PersistentLifetime,
            x,
            y,
            scale);
    }

    public static void SetSegment(
        CParticleSystem particle,
        IReadOnlyList<int> sequences,
        float x,
        float y,
        float scale)
    {
        SetControlPoints(
            particle,
            sequences,
            // Segment roots and their child glyphs use CP17.x as an
            // activation marker. Their VPCFs convert exactly 1 to a long
            // lifetime; passing the panel's 1e9 lifetime kills them instead.
            1f,
            x,
            y,
            scale);
    }

    private static void SetControlPoints(
        CParticleSystem particle,
        IReadOnlyList<int> sequences,
        float lifetimeOrParticleCount,
        float x,
        float y,
        float scale)
    {
        ArgumentNullException.ThrowIfNull(particle);
        ArgumentNullException.ThrowIfNull(sequences);
        if (sequences.Count != 7)
        {
            throw new ArgumentException(
                "A CP-backed particle text segment must contain exactly seven sequences.",
                nameof(sequences));
        }
        if (sequences.Any(sequence => sequence < 0))
        {
            throw new ArgumentOutOfRangeException(
                nameof(sequences),
                "Particle text glyph sequences cannot be negative.");
        }
        if (!particle.IsValidEntity)
        {
            throw new InvalidOperationException(
                "Cannot update particle text because the particle entity is invalid.");
        }
        if (!float.IsFinite(x) ||
            !float.IsFinite(y) ||
            !float.IsFinite(scale) ||
            scale <= 0f)
        {
            throw new ArgumentOutOfRangeException(
                nameof(scale),
                "Particle text X/Y must be finite and Scale must be positive.");
        }

        particle.ServerControlPointAssignments[0] = 16;
        particle.ServerControlPoints[0] = new Vector(
            sequences[0],
            sequences[1],
            sequences[2]);

        // Panel resources interpret CP17.x as lifetime. Segment-root children
        // interpret 1 as persistent emission. A negative value remains the
        // shared close signal for the panel and its segment roots.
        particle.ServerControlPointAssignments[1] = 17;
        particle.ServerControlPoints[1] = new Vector(
            lifetimeOrParticleCount,
            VisibleAlpha,
            sequences[3]);

        particle.ServerControlPointAssignments[2] = 33;
        particle.ServerControlPoints[2] = new Vector(
            x,
            y,
            sequences[4]);

        particle.ServerControlPointAssignments[3] = 34;
        particle.ServerControlPoints[3] = new Vector(
            scale,
            sequences[5],
            sequences[6]);

        particle.ServerControlPointAssignmentsUpdated();
        particle.ServerControlPointsUpdated();
    }
}
