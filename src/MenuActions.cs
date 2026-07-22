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
    private readonly Dictionary<string, Action<IPlayer, MenuActionContext>> menuActions =
        new(StringComparer.OrdinalIgnoreCase);

    /// <summary>
    /// Registers a leaf-menu callback. Call this from <see cref="RegisterMenuHandlers"/>
    /// or from the Load method of a plugin that owns this menu instance.
    /// </summary>
    public void RegisterMenuAction(string id, Action<IPlayer, MenuActionContext> handler)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(id);
        ArgumentNullException.ThrowIfNull(handler);
        menuActions[id] = handler;
    }

    /// <summary>
    /// The one author-edit point for the demo. Generated stubs call
    /// <see cref="RegisterMenuAction"/> so a menu definition and its behavior
    /// stay separate. A submenu is handled by the generated navigation target
    /// and never needs a callback here.
    /// </summary>
    private void RegisterMenuHandlers()
    {
        RegisterMenuAction("help", (player, action) =>
            player.SendChat("[ParticleMenu] Edit RegisterMenuHandlers in src/MenuActions.cs to attach your own behavior."));
    }

    private void HandleMenuAction(IPlayer player, MenuActionContext action)
    {
        if (menuActions.TryGetValue(action.Id, out var handler))
        {
            handler(player, action);
            return;
        }

        player.SendChat(
            $"[ParticleMenu] Selected '{action.Label}' ({action.Id}); register its callback in src/MenuActions.cs.");
    }
}
