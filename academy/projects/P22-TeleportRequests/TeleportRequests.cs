// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
// TeleportRequests - player-to-player teleport requests (/tpr, /tpa, /tpd).
// Framework: Oxide RustPlugin style (Carbon loads Oxide-style plugins; not verified by this project).
// Status: source-reviewed only. Not compiled, not executed on a Rust server.
// WildCat Studio is unofficial and is not affiliated with Facepunch, Oxide or Carbon.
using System;
using System.Collections.Generic;
using Newtonsoft.Json;
using UnityEngine;

namespace Oxide.Plugins
{
    [Info("TeleportRequests", "WildCat Studio", "1.0.0")]
    [Description("Teleport requests between players with timeouts, cooldowns and safety checks.")]
    public class TeleportRequests : RustPlugin
    {
        #region Constants and state

        // Permission names must start with the lower-case plugin name and a dot.
        private const string PermUse = "teleportrequests.use";
        private const string PermBypass = "teleportrequests.bypass"; // skips the cooldown

        private ConfigData _config;

        // One pending request. Both ids are SteamIDs (ulong), never BasePlayer references,
        // because a BasePlayer object can become invalid when a player disconnects.
        private class Request
        {
            public ulong From;
            public ulong To;
            public Timer Expire;
        }

        // Pending requests keyed by the TARGET (the player who must answer).
        private readonly Dictionary<ulong, Request> _byTarget = new Dictionary<ulong, Request>();
        // Requester id -> target id, so a requester can only have one open request.
        private readonly Dictionary<ulong, ulong> _byRequester = new Dictionary<ulong, ulong>();
        // Requester id -> running warmup timer (after /tpa, before the teleport).
        private readonly Dictionary<ulong, Timer> _warmups = new Dictionary<ulong, Timer>();
        // Requester id -> Time.realtimeSinceStartup when the cooldown ends.
        private readonly Dictionary<ulong, float> _cooldownUntil = new Dictionary<ulong, float>();
        // Requester id -> time of the last request, to stop request spam.
        private readonly Dictionary<ulong, float> _lastRequest = new Dictionary<ulong, float>();

        #endregion

        #region Configuration

        private class ConfigData
        {
            // CUSTOMIZE: every value below can be changed in oxide/config/TeleportRequests.json.
            [JsonProperty("Request timeout (seconds)")]
            public int RequestTimeoutSeconds = 30;

            [JsonProperty("Teleport warmup (seconds)")]
            public int WarmupSeconds = 5;

            [JsonProperty("Cooldown after teleport (seconds)")]
            public int CooldownSeconds = 300;

            [JsonProperty("Minimum seconds between requests")]
            public int MinSecondsBetweenRequests = 10;

            [JsonProperty("Maximum distance in meters (0 = unlimited)")]
            public int MaxDistanceMeters = 0;

            [JsonProperty("Arrival height offset (meters)")]
            public float ArrivalHeightOffset = 0.5f;
        }

        protected override void LoadDefaultConfig()
        {
            _config = new ConfigData();
        }

        protected override void SaveConfig()
        {
            Config.WriteObject(_config, true);
        }

        private void LoadSettings()
        {
            bool parsed = true;
            try
            {
                _config = Config.ReadObject<ConfigData>();
            }
            catch (Exception ex)
            {
                // Malformed JSON throws, so recover with defaults and do NOT overwrite the file.
                parsed = false;
                _config = null;
                PrintWarning("Could not read the config file: " + ex.GetType().Name);
                PrintWarning("To fix it: check the plugin configuration file with a JSON validator (look for a missing comma, quote or bracket), then reload the plugin.");
            }

            if (_config == null)
            {
                _config = new ConfigData();
                parsed = false;
            }

            // Clamp values so a typo in the file cannot create a broken or abusable setup.
            _config.RequestTimeoutSeconds = Mathf.Clamp(_config.RequestTimeoutSeconds, 5, 600);
            _config.WarmupSeconds = Mathf.Clamp(_config.WarmupSeconds, 0, 60);
            _config.CooldownSeconds = Mathf.Clamp(_config.CooldownSeconds, 0, 86400);
            _config.MinSecondsBetweenRequests = Mathf.Clamp(_config.MinSecondsBetweenRequests, 0, 600);
            _config.MaxDistanceMeters = Mathf.Clamp(_config.MaxDistanceMeters, 0, 20000);
            _config.ArrivalHeightOffset = Mathf.Clamp(_config.ArrivalHeightOffset, 0f, 5f);

            if (parsed)
            {
                SaveConfig(); // writes new keys and corrected values back to the file
            }
        }

        #endregion

        #region Localization

        protected override void LoadDefaultMessages()
        {
            lang.RegisterMessages(new Dictionary<string, string>
            {
                ["NoPermission"] = "You do not have permission to use this command.",
                ["UsageTpr"] = "Usage: /tpr <player name>",
                ["NotFound"] = "No online player matches '{0}'.",
                ["Ambiguous"] = "More than one player matches '{0}'. Type more of the name.",
                ["Self"] = "You cannot send a request to yourself.",
                ["NotAllowedNow"] = "A teleport is not possible right now (dead, asleep or disconnected).",
                ["Cooldown"] = "Teleport cooldown: wait {0} more seconds.",
                ["TooFast"] = "Please wait {0} seconds before sending another request.",
                ["AlreadyPending"] = "You already have a pending request. Use /tpd to cancel it.",
                ["TargetBusy"] = "{0} already has a pending request. Try again later.",
                ["TooFar"] = "That player is farther away than the {0} m limit.",
                ["RequestSent"] = "Request sent to {0}. It expires in {1} seconds.",
                ["RequestReceived"] = "{0} wants to teleport to you. Type /tpa to accept or /tpd to decline ({1} seconds).",
                ["NothingPending"] = "You have no pending teleport request.",
                ["Accepted"] = "Request accepted. Teleporting in {0} seconds.",
                ["AcceptedNotify"] = "{0} accepted your request. Teleporting in {1} seconds.",
                ["Denied"] = "{0} declined your request.",
                ["DeniedSelf"] = "Request declined.",
                ["Cancelled"] = "Your teleport request was cancelled.",
                ["Expired"] = "The teleport request expired.",
                ["Failed"] = "The teleport was cancelled because it is no longer safe or possible.",
                ["Done"] = "You have been teleported."
            }, this, "en");
        }

        private string Msg(BasePlayer player, string key, params object[] args)
        {
            string text = lang.GetMessage(key, this, player != null ? player.UserIDString : null);
            return args != null && args.Length > 0 ? string.Format(text, args) : text;
        }

        #endregion

        #region Lifecycle

        private void Init()
        {
            permission.RegisterPermission(PermUse, this);
            permission.RegisterPermission(PermBypass, this);
        }

        // Config and lang files load asynchronously, so read settings in Loaded(), not Init().
        private void Loaded()
        {
            LoadSettings();
        }

        private void Unload()
        {
            // Destroy every timer we created so nothing runs after the plugin is gone.
            foreach (Request request in _byTarget.Values)
            {
                if (request.Expire != null) request.Expire.Destroy();
            }
            foreach (Timer warmup in _warmups.Values)
            {
                if (warmup != null) warmup.Destroy();
            }
            _byTarget.Clear();
            _byRequester.Clear();
            _warmups.Clear();
            _cooldownUntil.Clear();
            _lastRequest.Clear();
        }

        // Documented Oxide hook: void OnPlayerDisconnected(BasePlayer basePlayer, string strReason)
        private void OnPlayerDisconnected(BasePlayer player, string reason)
        {
            if (player == null) return;
            ulong id = player.userID;
            CancelEverythingFor(id);
            _lastRequest.Remove(id);
        }

        #endregion

        #region Commands

        [ChatCommand("tpr")]
        private void CmdRequest(BasePlayer player, string command, string[] args)
        {
            if (player == null) return;
            if (!permission.UserHasPermission(player.UserIDString, PermUse))
            {
                Say(player, Msg(player, "NoPermission"));
                return;
            }
            if (args == null || args.Length != 1 || string.IsNullOrWhiteSpace(args[0]) || args[0].Length > 32)
            {
                Say(player, Msg(player, "UsageTpr"));
                return;
            }

            BasePlayer target;
            string findError = FindOnline(args[0], out target);
            if (findError != null)
            {
                Say(player, Msg(player, findError, args[0]));
                return;
            }
            if (target.userID == player.userID)
            {
                Say(player, Msg(player, "Self"));
                return;
            }
            if (!IsEligible(player) || !IsEligible(target))
            {
                Say(player, Msg(player, "NotAllowedNow"));
                return;
            }

            float now = Time.realtimeSinceStartup;
            float until;
            if (!permission.UserHasPermission(player.UserIDString, PermBypass)
                && _cooldownUntil.TryGetValue(player.userID, out until) && until > now)
            {
                Say(player, Msg(player, "Cooldown", Mathf.CeilToInt(until - now)));
                return;
            }
            float last;
            if (_lastRequest.TryGetValue(player.userID, out last)
                && now - last < _config.MinSecondsBetweenRequests)
            {
                Say(player, Msg(player, "TooFast", Mathf.CeilToInt(_config.MinSecondsBetweenRequests - (now - last))));
                return;
            }
            if (_byRequester.ContainsKey(player.userID) || _warmups.ContainsKey(player.userID))
            {
                Say(player, Msg(player, "AlreadyPending"));
                return;
            }
            if (_byTarget.ContainsKey(target.userID))
            {
                Say(player, Msg(player, "TargetBusy", target.displayName));
                return;
            }
            if (_config.MaxDistanceMeters > 0
                && Vector3.Distance(PositionOf(player), PositionOf(target)) > _config.MaxDistanceMeters)
            {
                Say(player, Msg(player, "TooFar", _config.MaxDistanceMeters));
                return;
            }

            ulong targetId = target.userID;
            var request = new Request { From = player.userID, To = targetId };
            // The timer callback captures only the target id, not a BasePlayer.
            request.Expire = timer.Once(_config.RequestTimeoutSeconds, () => ExpireRequest(targetId));
            _byTarget[targetId] = request;
            _byRequester[player.userID] = targetId;
            _lastRequest[player.userID] = now;

            Say(player, Msg(player, "RequestSent", target.displayName, _config.RequestTimeoutSeconds));
            Say(target, Msg(target, "RequestReceived", player.displayName, _config.RequestTimeoutSeconds));
        }

        [ChatCommand("tpa")]
        private void CmdAccept(BasePlayer player, string command, string[] args)
        {
            if (player == null) return;
            if (!permission.UserHasPermission(player.UserIDString, PermUse))
            {
                Say(player, Msg(player, "NoPermission"));
                return;
            }

            Request request;
            if (!_byTarget.TryGetValue(player.userID, out request))
            {
                Say(player, Msg(player, "NothingPending"));
                return;
            }

            ulong requesterId = request.From;
            RemoveRequest(player.userID);

            BasePlayer requester = FindOnlineById(requesterId);
            if (requester == null || !IsEligible(requester) || !IsEligible(player))
            {
                Say(player, Msg(player, "Failed"));
                return;
            }

            ulong targetId = player.userID;
            int warmup = _config.WarmupSeconds;
            Say(player, Msg(player, "Accepted", warmup));
            Say(requester, Msg(requester, "AcceptedNotify", player.displayName, warmup));

            if (warmup <= 0)
            {
                CompleteTeleport(requesterId, targetId);
                return;
            }
            _warmups[requesterId] = timer.Once(warmup, () => CompleteTeleport(requesterId, targetId));
        }

        // /tpd works for both sides: the target declines, the requester cancels.
        [ChatCommand("tpd")]
        private void CmdDeny(BasePlayer player, string command, string[] args)
        {
            if (player == null) return;
            if (!permission.UserHasPermission(player.UserIDString, PermUse))
            {
                Say(player, Msg(player, "NoPermission"));
                return;
            }

            Request request;
            if (_byTarget.TryGetValue(player.userID, out request))
            {
                ulong requesterId = request.From;
                RemoveRequest(player.userID);
                Say(player, Msg(player, "DeniedSelf"));
                BasePlayer requester = FindOnlineById(requesterId);
                if (requester != null) Say(requester, Msg(requester, "Denied", player.displayName));
                return;
            }

            ulong targetId;
            if (_byRequester.TryGetValue(player.userID, out targetId))
            {
                RemoveRequest(targetId);
                Say(player, Msg(player, "Cancelled"));
                return;
            }

            Timer warmup;
            if (_warmups.TryGetValue(player.userID, out warmup))
            {
                if (warmup != null) warmup.Destroy();
                _warmups.Remove(player.userID);
                Say(player, Msg(player, "Cancelled"));
                return;
            }

            Say(player, Msg(player, "NothingPending"));
        }

        #endregion

        #region Request handling

        private void ExpireRequest(ulong targetId)
        {
            Request request;
            if (!_byTarget.TryGetValue(targetId, out request)) return;

            ulong requesterId = request.From;
            RemoveRequest(targetId, false); // the timer that called us is already finished

            BasePlayer requester = FindOnlineById(requesterId);
            BasePlayer target = FindOnlineById(targetId);
            if (requester != null) Say(requester, Msg(requester, "Expired"));
            if (target != null) Say(target, Msg(target, "Expired"));
        }

        // Removes the pending request for a target and clears both lookup tables.
        private void RemoveRequest(ulong targetId, bool destroyTimer = true)
        {
            Request request;
            if (!_byTarget.TryGetValue(targetId, out request)) return;
            if (destroyTimer && request.Expire != null) request.Expire.Destroy();
            _byTarget.Remove(targetId);
            _byRequester.Remove(request.From);
        }

        private void CancelEverythingFor(ulong id)
        {
            // Requests where this player is the target.
            RemoveRequest(id);

            // Requests where this player is the requester.
            ulong targetId;
            if (_byRequester.TryGetValue(id, out targetId)) RemoveRequest(targetId);

            // A warmup this player started. (A warmup heading to a player who left is handled by the
            // re-check in CompleteTeleport.)
            var stale = new List<ulong>();
            foreach (KeyValuePair<ulong, Timer> pair in _warmups)
            {
                if (pair.Key == id) stale.Add(pair.Key);
            }
            foreach (ulong key in stale)
            {
                Timer warmup = _warmups[key];
                if (warmup != null) warmup.Destroy();
                _warmups.Remove(key);
            }
        }

        // Runs after the warmup. Everything is re-checked because time has passed.
        private void CompleteTeleport(ulong requesterId, ulong targetId)
        {
            _warmups.Remove(requesterId);

            BasePlayer requester = FindOnlineById(requesterId);
            BasePlayer target = FindOnlineById(targetId);
            if (requester == null) return; // the requester left: nothing to do

            if (target == null || !IsEligible(requester) || !IsEligible(target))
            {
                Say(requester, Msg(requester, "Failed"));
                return;
            }
            if (_config.MaxDistanceMeters > 0
                && Vector3.Distance(PositionOf(requester), PositionOf(target)) > _config.MaxDistanceMeters)
            {
                Say(requester, Msg(requester, "TooFar", _config.MaxDistanceMeters));
                return;
            }

            Vector3 destination = PositionOf(target) + Vector3.up * _config.ArrivalHeightOffset;
            if (!TryTeleport(requester, destination))
            {
                Say(requester, Msg(requester, "Failed"));
                return;
            }

            _cooldownUntil[requesterId] = Time.realtimeSinceStartup + _config.CooldownSeconds;
            Say(requester, Msg(requester, "Done"));
        }

        #endregion

        #region Helpers

        // A player is eligible when connected, alive and awake.
        // UNVERIFIED: IsAlive() and IsConnected appear in Oxide's own source; IsSleeping() is widely
        // used but comes from the game assembly. Confirm all three in your IDE.
        private bool IsEligible(BasePlayer player)
        {
            return player != null && player.IsConnected && player.IsAlive() && !player.IsSleeping();
        }

        // UNVERIFIED: reading the world position through player.transform.position uses the Unity
        // Transform of the game object. Confirm in your IDE that BasePlayer exposes it (some
        // plugins use a server-side position property instead).
        private Vector3 PositionOf(BasePlayer player)
        {
            return player.transform.position;
        }

        // UNVERIFIED: Oxide's own Rust player library has a Teleport that checks the player is alive
        // and not spectating, dismounts, unparents and moves the player. The plugin base class
        // exposes a field named Player, but the exact overload Player.Teleport(BasePlayer, Vector3)
        // is not confirmed here. Confirm the signature in your IDE.
        // All teleport logic is isolated here so only this method changes if it differs.
        private bool TryTeleport(BasePlayer player, Vector3 destination)
        {
            try
            {
                Player.Teleport(player, destination);
                return true;
            }
            catch (Exception ex)
            {
                PrintWarning("Teleport failed: " + ex.GetType().Name);
                PrintWarning("Check that the destination is valid and that this teleport method exists on your server build.");
                return false;
            }
        }

        // UNVERIFIED: BasePlayer.ChatMessage(string) is widely used but is not confirmed by the
        // Oxide or Carbon documentation. Replace with the chat call your server supports.
        private void Say(BasePlayer player, string text)
        {
            if (player == null || !player.IsConnected) return;
            player.ChatMessage(text);
        }

        // Finds one online player by name: exact match first, then partial match.
        // Returns null on success, or the lang key of the error.
        private string FindOnline(string name, out BasePlayer found)
        {
            found = null;
            BasePlayer partial = null;
            int partialCount = 0;

            foreach (BasePlayer candidate in BasePlayer.activePlayerList)
            {
                if (candidate == null || string.IsNullOrEmpty(candidate.displayName)) continue;
                if (string.Equals(candidate.displayName, name, StringComparison.OrdinalIgnoreCase))
                {
                    found = candidate;
                    return null;
                }
                if (candidate.displayName.IndexOf(name, StringComparison.OrdinalIgnoreCase) >= 0)
                {
                    partial = candidate;
                    partialCount++;
                }
            }

            if (partialCount == 1)
            {
                found = partial;
                return null;
            }
            return partialCount == 0 ? "NotFound" : "Ambiguous";
        }

        private BasePlayer FindOnlineById(ulong id)
        {
            foreach (BasePlayer candidate in BasePlayer.activePlayerList)
            {
                if (candidate != null && candidate.userID == id) return candidate;
            }
            return null;
        }

        #endregion
    }
}
