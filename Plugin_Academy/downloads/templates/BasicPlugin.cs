// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
// BasicPlugin.cs - starter template from the WildCat Studio Plugin Development Academy.
//
// What this is: the smallest useful plugin. It shows the file shape, the lifecycle methods
// (Init, OnServerInitialized, Unload), one player hook and one chat command.
// Framework:    Oxide-style RustPlugin. Carbon also loads Oxide-style source plugins,
//               but this project has not verified that.
// Status:       source-reviewed only. Not compiled, not executed on a Rust server, not
//               runtime-qualified.
// UNVERIFIED: game members such as BasePlayer.UserIDString, ChatMessage and displayName come from the game's own
// assemblies, not from Oxide or Carbon documentation. Confirm names and signatures in your IDE.
// WildCat Studio is an independent, unofficial resource. It is not affiliated with or
// endorsed by Facepunch, Oxide, uMod or Carbon.
//
// How to use it: copy this file, rename the file AND the class (they must match exactly),
// then search for "CUSTOMIZE:" to find every place you are expected to change.
// Put the file in oxide/plugins (Oxide) or carbon/plugins (Carbon). The server compiles it
// automatically and reloads it whenever you save the file.

using System;
using Oxide.Core;

// The block-style namespace is required by the Oxide loader's line scan. Do not change it.
namespace Oxide.Plugins
{
    // CUSTOMIZE: title, author and version. The version must look like major.minor.patch.
    [Info("BasicPlugin", "WildCat Studio", "1.0.0")]
    // CUSTOMIZE: one sentence that says what the plugin does.
    [Description("Starter template: greets players when they connect and answers /basic.")]
    // The class declaration must stay on ONE line, and the class name must equal the file name.
    // The main class must not have a constructor; use Init() instead.
    public class BasicPlugin : RustPlugin
    {
        // CUSTOMIZE: the text sent to a player who joins. Keep messages short.
        private const string WelcomeText = "Welcome to the server!";

        // Init() runs first. Use it for cheap setup. Configuration and language files may not be
        // loaded yet, so do not read them here.
        private void Init()
        {
            Puts("BasicPlugin is starting."); // Puts writes a line to the server console and log.
        }

        // OnServerInitialized() runs when the server has finished starting. It also runs when you
        // reload the plugin on a server that is already running.
        private void OnServerInitialized()
        {
            Puts("Server is ready. Players online: " + BasePlayer.activePlayerList.Count);
        }

        // Unload() runs when the plugin is unloaded or reloaded. Undo everything you started:
        // timers, user interface, stored references. This template starts nothing, so it only logs.
        private void Unload()
        {
            Puts("BasicPlugin is unloading.");
        }

        // OnPlayerConnected is an Oxide hook. Oxide calls a method with this exact name and
        // parameters when a player connects. The hook has no return value that matters.
        private void OnPlayerConnected(BasePlayer player)
        {
            // Always check for null: a hook can be called for a player who is already gone.
            if (player == null || !player.IsConnected) return;

            // CUSTOMIZE: change what happens when a player joins.
            player.ChatMessage(WelcomeText);
        }

        // [ChatCommand("basic")] makes this method run when a player types /basic in chat.
        // CUSTOMIZE: command names are lowercase letters, digits and underscores.
        [ChatCommand("basic")]
        private void BasicCommand(BasePlayer player, string command, string[] args)
        {
            if (player == null) return;

            // args holds the words typed after the command. It is never null, but it can be empty.
            // Players can type anything, so never trust it blindly.
            if (args.Length > 0 && args[0].Equals("online", StringComparison.OrdinalIgnoreCase))
            {
                player.ChatMessage("Players online: " + BasePlayer.activePlayerList.Count);
                return;
            }

            // CUSTOMIZE: the reply to /basic with no argument.
            player.ChatMessage("Hello, " + player.displayName + "! Try /basic online.");
        }
    }
}
