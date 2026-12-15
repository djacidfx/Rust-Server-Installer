using System.Collections.Generic;

namespace Oxide.Plugins
{
    [Info("Death Notices", "Academy", "1.0.0")]
    [Description("Announces deaths in chat (throttled) and tells players how many times they died when they respawn.")]
    public class DeathNotices : RustPlugin
    {
        private const float BroadcastCooldownSeconds = 3f;
        private const int MaxNameLength = 24;

        private readonly Dictionary<ulong, int> deathCounts = new Dictionary<ulong, int>();
        private float lastBroadcast = -1000f;

        private object OnPlayerDeath(BasePlayer player, HitInfo info)
        {
            if (player == null || !player.IsConnected)
            {
                return null;
            }

            int count;
            deathCounts.TryGetValue(player.userID, out count);
            deathCounts[player.userID] = count + 1;

            string victim = ShortName(player.displayName);
            BasePlayer killer = info != null ? info.InitiatorPlayer : null;
            string message;

            if (killer != null && killer != player)
            {
                message = $"{victim} was killed by {ShortName(killer.displayName)}.";
            }
            else
            {
                message = $"{victim} died.";
            }

            Puts(message);

            float now = UnityEngine.Time.realtimeSinceStartup;
            if (now - lastBroadcast >= BroadcastCooldownSeconds)
            {
                lastBroadcast = now;
                PrintToChat(message);
            }

            return null;
        }

        private void OnPlayerRespawned(BasePlayer player)
        {
            if (player == null || !player.IsConnected)
            {
                return;
            }

            int count;
            deathCounts.TryGetValue(player.userID, out count);
            player.ChatMessage($"You have respawned. Deaths this session: {count}.");
        }

        private void OnPlayerDisconnected(BasePlayer player, string reason)
        {
            if (player != null)
            {
                deathCounts.Remove(player.userID);
            }
        }

        private void Unload()
        {
            deathCounts.Clear();
        }

        private static string ShortName(string name)
        {
            if (string.IsNullOrEmpty(name))
            {
                return "someone";
            }

            return name.Length <= MaxNameLength ? name : name.Substring(0, MaxNameLength);
        }
    }
}
