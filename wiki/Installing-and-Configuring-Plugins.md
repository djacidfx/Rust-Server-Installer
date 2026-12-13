# Install, configure, update, and remove plugins

[← Sources](Plugin-Marketplaces) · [Permissions →](Plugin-Permissions-and-Commands)

## Identify the framework and plugin type first

Rust plugins are not all installed in the same way. Common Oxide/uMod plugins are C# `.cs` files placed in the framework's plugin directory (commonly `oxide/plugins/`). Carbon may support compatible plugins and also has its own directories and loader conventions; **follow your installed Carbon version's official instructions**. Binary extensions, maps, and external services have different installation procedures.

Never rename an arbitrary `.zip`, `.dll`, or map file to `.cs` and expect magic.

## Basic plugin installation workflow

1. Verify Rust build and framework version; read the plugin's installation and dependency instructions.
2. Download from the publisher's listing. Check the file type, checksum/signature if supplied, and license.
3. Back up the server identity, existing plugin file, and related configuration/data before replacing anything.
4. Stop the server for invasive updates or whenever the plugin author requires it. For a simple compatible script plugin, the framework may support hot loading; consult its docs.
5. Place the plugin in the **correct framework plugin directory**. Example for a conventional Oxide layout: `oxide/plugins/ExamplePlugin.cs`. Your installation may differ.
6. Start/reload the plugin using your framework's documented mechanism.
7. Inspect server console/logs for compilation, missing dependency, API, and permission errors.
8. Locate the generated plugin configuration file, often in a framework-specific `config` directory. Do not assume a config exists until the plugin has loaded successfully.
9. Edit configuration using the documented keys and valid JSON or other required format. Keep a backup of the last known-good configuration.
10. Reload or restart according to the author's instructions; test from a non-admin player account as well as an administrator.
11. Record plugin name, version, source, license, dependencies, configuration changes, and rollback steps.

## Example directory layout — illustrative only

```text
RustServer/
  RustDedicated[.exe]
  server/
    myserver/
      cfg/
      [world and player data]
  oxide/                 # Conventional Oxide layout, if installed
    plugins/
      ExamplePlugin.cs
    config/
      ExamplePlugin.json
    data/
      [plugin persistent data]
    logs/
```

**Do not create or overwrite these paths blindly.** Carbon, custom frameworks, host panels, and different server builds may use other locations.

## Configuration: avoid the classic mistakes

- Read the plugin's **own documentation** for every key.
- JSON requires correct quotes, commas, brackets, and data types.
- Keep secrets out of screenshots and public issues.
- A plugin's data directory is not disposable cache unless its author says so.
- Do not edit live data while the plugin is writing to it.
- Use consistent server identity and filesystem ownership.
- Confirm changes after reload; some plugins regenerate invalid configs using defaults.

## Updating a plugin

1. Read changelog and compatibility notes.
2. Back up plugin source/binary, config, data, and relevant world state.
3. Review any configuration migrations.
4. Replace only the plugin files the author instructs you to replace.
5. Reload/restart, inspect logs, and test behavior.
6. Roll back if needed; beware of irreversible data migrations.

## Removing a plugin

Disable/unload it using the framework's documented command, then remove its executable/source file. **Do not automatically delete its config or persistent data.** Keep an archive until you're certain you won't reinstall it. Remove permission grants only after reviewing whether other plugins use them.

## Debugging

**Plugin not loading:** Wrong framework, unsupported build, incorrect directory, missing dependency, malformed source, or insufficient file permissions.  
**Plugin loads but commands fail:** Missing permission grant, incorrect command syntax, command conflict, or wrong player identity.  
**Settings reset:** Invalid JSON, wrong config file, or plugin migration behavior.  
**Performance worsens:** Disable recently added plugins individually in a test environment; inspect logs and server metrics.

See [permissions and commands](Plugin-Permissions-and-Commands) and [troubleshooting](Troubleshooting).
