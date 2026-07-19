using SwiftlyS2.Shared.Players;

namespace SwiftParticleMenuDemo;

public sealed partial class SwiftParticleMenuDemoPlugin
{
    // This is the only method ordinary plugin customization needs to change.
    // Presentation, row segmentation, particle entities, and CP writes remain
    // owned by the generated manifest and ParticleTextDemo runtime.
    private static string? BuildCustomParticleTextRowValue(
        IPlayer player,
        string rowId)
    {
        return rowId switch
        {
            // Example:
            // "level" => ReadLevelFromYourPlugin(player).ToString(
            //     System.Globalization.CultureInfo.InvariantCulture),
            _ => null
        };
    }
}
