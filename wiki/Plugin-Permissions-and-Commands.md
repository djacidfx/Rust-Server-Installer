# Plugin permissions, roles, and administration

[← Plugin installation](Installing-and-Configuring-Plugins) · [Security →](Security-and-Administrators)

## Two different permission systems

**Rust server ownership/moderation** is managed using Rust's server console and SteamID64. **Plugin permissions** are controlled by the selected framework and plugin. Being a server owner does not guarantee that every custom plugin command is configured correctly.

### Rust owner example

```text
ownerid 12345678901234567 "Admin Name"
writecfg
```

Replace the example with your real SteamID64. Verify after reconnecting.

## Oxide/uMod-style permission examples

Many Oxide-compatible plugins register permission strings such as `exampleplugin.use`. **These are illustrative, not a real plugin's documented permission names.**

From a console that supports the Oxide permission commands, the conventional patterns are:

```text
oxide.grant user 7656119XXXXXXXXXX exampleplugin.use
oxide.grant group moderator exampleplugin.use
oxide.revoke user 7656119XXXXXXXXXX exampleplugin.use
```

Use the **actual** permission name from the plugin's documentation and a valid SteamID64. Carbon may provide compatibility or different administrative commands; consult its current documentation.

## Principle of least privilege

1. Create roles based on duties (player, helper, moderator, administrator).
2. Give each role only the plugin permissions required.
3. Avoid granting every permission to the default player group.
4. Test commands with a non-admin account.
5. Audit permission grants after plugin updates or staff changes.
6. Remove staff permissions promptly when access is no longer needed.

## Commands and aliases

Some plugins register chat commands (often beginning with `/`) and console commands. Commands can conflict with other plugins, may be restricted to certain groups, and may differ by plugin version. Keep a local command inventory listing syntax, purpose, required permission, and expected effect.

## Security checklist

- Never paste real RCON credentials into issue trackers or screenshots.
- Avoid granting remote administration to plugins that do not require it.
- Review plugins that call external URLs, write files, or connect to databases.
- Use trusted, maintained plugins and inspect update notes.
- Preserve configuration and data before modifying permissions or replacing plugins.

If a permissions command fails, confirm the plugin loaded and registered the permission **before** changing global server access controls.
