# Workshop Deployment

[Chinese](workshop-deployment_CN.md)

This guide separates the recommended production distribution from the repository's local override-VPK test path.

## Choose the Correct Workflow

| Goal | Resource delivery | Modify `gameinfo.gi` for this menu? |
| --- | --- | --- |
| Production/community server | Publish with CS2 Workshop Tools and mount with [SwiftlyS2 AddonsManager](https://github.com/SwiftlyS2-Plugins/AddonsManager) | No |
| Local or direct override test | Build `swift_particle_menu_demo.vpk` and mount it from `csgo/overrides` | Yes, only for the test environment |
| Browser-only appearance review | Run `tools/build_menu.ps1` or `tools/preview_menu.ps1` | No |

Do not add an override SearchPath merely to deploy a production server. Workshop delivery keeps clients and the dedicated server on the same Workshop item and avoids maintaining a custom resource line in both installations.

## Production Workflow: Workshop + AddonsManager

### 1. Generate and Compile the Resources

Generate the menu and compile the Source 2 addon:

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\tools\build_menu.ps1 -NoOpen
pwsh -NoProfile -ExecutionPolicy Bypass -File .\tools\build_source2_assets.ps1
```

The build script synchronizes source files to:

```text
<CS2>\content\csgo_addons\swift_particle_menu_demo
```

Compiled files are written to:

```text
<CS2>\game\csgo_addons\swift_particle_menu_demo
```

The SwiftlyS2 plugin is separate from the Workshop resources. Publish it and install the resulting `SwiftParticleMenuDemo` directory on the server under `game/csgo/addons/swiftlys2/plugins/`:

```powershell
dotnet publish -c Release /p:SkipZip=true
```

### 2. Publish the Resource Addon

1. Launch Counter-Strike 2 Workshop Tools from Steam.
2. Open the `swift_particle_menu_demo` addon.
3. Open **Workshop Manager** from the Asset Browser toolbar.
4. Create a new addon entry, or edit the existing entry when publishing an update.
5. Complete the title, description, preview, visibility, and change notes, then publish.
6. Record the numeric Workshop item ID. Update the existing item for later releases so the ID remains stable.

Valve's Workshop Manager is the Source 2 tool used to create, update, and manage custom-game Workshop items. The Workshop package contains the generated particle/material resources; it does not replace the server-side C# plugin.

### 3. Install and Configure AddonsManager

Install [SwiftlyS2-Plugins/AddonsManager](https://github.com/SwiftlyS2-Plugins/AddonsManager) into the server's SwiftlyS2 plugins directory. Start the server once so its configuration is created, then edit:

```text
game/csgo/addons/swiftlys2/configs/plugins/AddonsManager/config.jsonc
```

Add the Workshop ID as a string under `Main.Addons`:

```jsonc
{
  "Main": {
    "Addons": [
      "YOUR_WORKSHOP_ITEM_ID"
    ]
  }
}
```

Restart or reload as required by the server deployment. AddonsManager downloads and mounts the Workshop addon on the server and includes the addon in the client connection flow.

Useful AddonsManager server-console commands:

```text
sw_downloadaddon <workshop_id>
sw_searchpath
```

`sw_downloadaddon` forces a Workshop addon download. `sw_searchpath` prints the active VPK search paths and is useful when diagnosing invisible resources.

### 4. Update the Menu

For a resource-only update:

1. Regenerate and compile the addon.
2. Edit and publish the existing Workshop item through Workshop Manager.
3. Keep the same Workshop ID in `Main.Addons`.
4. Restart/reload the server or change the map as required so the updated addon is downloaded and mounted.

If `src/MenuActions.cs` or other C# code changed, deploy the updated SwiftlyS2 plugin as well. Workshop publishing distributes Source 2 resources, not the plugin DLL or `menu_config.json` used by the plugin at runtime.

## `gameinfo.gi`: Exactly What the Local Script Changes

`tools/install_gameinfo_override.ps1` modifies:

```text
<CS2>\game\csgo\gameinfo.gi
```

When called for the dedicated server, it modifies:

```text
<SERVER>\game\csgo\gameinfo.gi
```

It inserts this SearchPath immediately before the existing `Game csgo` line:

```text
Game    csgo/overrides/swift_particle_menu_demo.vpk
```

The script also creates a timestamped `gameinfo.gi.bak.*` backup. This line is only for the repository's local/direct override-VPK workflow. For Workshop + AddonsManager deployment:

- Do not run `tools/install_gameinfo_override.ps1`.
- Do not add the `csgo/overrides/swift_particle_menu_demo.vpk` line to either client or server `gameinfo.gi`.
- Do not manually copy the override VPK to the production client/server.
- If the line remains from an earlier local test, remove it before validating Workshop delivery so a stale local VPK cannot shadow the Workshop version.

This is distinct from the following SwiftlyS2 loader SearchPath:

```text
Game    csgo/addons/swiftlys2
```

The server still needs the SwiftlyS2 loader entry according to the normal SwiftlyS2 installation. Do not remove that entry when switching this menu's resources to Workshop delivery.

## Safe Use of `build_and_deploy.ps1`

Running `build_and_deploy.ps1` with no switches is the local override workflow: it builds/copies the override VPK and calls the client and server `gameinfo.gi` installer.

For Workshop-oriented development, skip every override-VPK and menu-specific `gameinfo.gi` step:

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\build_and_deploy.ps1 `
  -SkipLocalVpk `
  -SkipGameInfo `
  -SkipServerVpk `
  -SkipServerGameInfo
```

This still publishes the plugin, copies it to the configured server root, and compiles the addon for Workshop publishing. If the production server is remote, use `dotnet publish` and transfer the plugin publish directory through the server's normal release process instead.

## Local Override Testing Only

Use the default deployment only when you intentionally need an in-game test before Workshop publishing:

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\build_and_deploy.ps1
```

This path installs `game/csgo/overrides/swift_particle_menu_demo.vpk` on the configured client and server and adds the override SearchPath to both `gameinfo.gi` files. Restart both processes after changing those files. Remove the menu-specific override line/VPK when returning to Workshop validation.

## Production Checklist

- The current resources were published by editing the existing Workshop item.
- `Main.Addons` contains the correct Workshop item ID as a string.
- `sw_searchpath` shows the Workshop addon after it is mounted.
- The server has the matching `SwiftParticleMenuDemo` plugin build and `menu_config.json`.
- No menu-specific `Game csgo/overrides/swift_particle_menu_demo.vpk` line remains in production `gameinfo.gi`.
- The required `Game csgo/addons/swiftlys2` loader entry remains installed on the server.
- A clean client can join, download the addon, open `!pmenu`, and see the same resources as the server.
