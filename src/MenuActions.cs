using SwiftlyS2.Shared.Players;

namespace SwiftParticleMenuDemo;

public sealed record MenuActionContext(
    string Id,
    string Label,
    int PageIndex,
    int ItemIndex,
    string Source);

public sealed partial class SwiftParticleMenuDemoPlugin
{
    // This is the only method most plugin authors need to edit. Run
    // tools/build_menu.ps1 to generate ready-to-paste switch cases for every
    // option declared in menu_definition.json.
    private void HandleMenuAction(IPlayer player, MenuActionContext action)
    {
        switch (action.Id)
        {
            // Add game/plugin behavior here. Example:
            // case "inventory":
            //     OpenInventory(player);
            //     break;

            default:
                player.SendChat(
                    $"[ParticleMenu] Selected '{action.Label}' ({action.Id}); add its handler in src/MenuActions.cs.");
                break;
        }
    }
}
