using System.Collections.Generic;

namespace Oxide.Plugins
{
    [Info("Item Watch", "Academy", "1.0.0")]
    [Description("Logs watched items entering containers and blocks pickup of banned items.")]
    public class ItemWatch : RustPlugin
    {
        // Short names of items we want to hear about. Confirm names in game.
        private readonly HashSet<string> watched = new HashSet<string>
        {
            "rifle.ak",
            "explosive.timed"
        };

        // Items that players may not pick up from the ground.
        private readonly HashSet<string> blockedPickups = new HashSet<string>
        {
            "explosive.timed"
        };

        // After hook: runs every time an item is inserted into any container.
        private void OnItemAddedToContainer(ItemContainer container, Item item, BasePlayer sourcePlayer)
        {
            // Hot hook: leave as early as possible.
            if (item == null || item.info == null)
            {
                return;
            }

            if (!watched.Contains(item.info.shortname))
            {
                return;
            }

            string who = sourcePlayer != null ? sourcePlayer.displayName : "the server";
            Puts($"Watched item {item.info.shortname} x{item.amount} entered a container (source: {who}).");
        }

        // Before hook: a non-null return cancels the pickup.
        private object OnItemPickup(Item item, BasePlayer player, WorldItem instance)
        {
            if (item == null || item.info == null || player == null)
            {
                return null;
            }

            if (!blockedPickups.Contains(item.info.shortname))
            {
                return null;
            }

            player.ChatMessage("You are not allowed to pick that item up.");
            Puts($"Blocked pickup of {item.info.shortname} by {player.displayName}.");
            return false;
        }
    }
}
