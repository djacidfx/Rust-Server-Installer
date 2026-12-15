// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
using System.Collections.Generic;

namespace Oxide.Plugins
{
    [Info("KitBook", "WildCat Studio", "1.0.0")]
    [Description("Teaches classes, objects and inheritance with a list of kits.")]
    public class KitBook : RustPlugin
    {
        private const string UsePermission = "kitbook.use";

        // A helper class: the blueprint for every kit.
        private class Kit
        {
            public string Name;
            public int Price;

            public virtual string Describe()
            {
                return $"{Name}: {Price} scrap";
            }
        }

        // A derived class: a VipKit is a kind of Kit with a discount.
        private class VipKit : Kit
        {
            public int Discount;

            public override string Describe()
            {
                int finalPrice = Price - Discount;
                if (finalPrice < 0)
                {
                    finalPrice = 0;
                }

                return $"{Name} (VIP): {finalPrice} scrap instead of {Price}";
            }
        }

        private readonly List<Kit> kits = new List<Kit>();

        private void Init()
        {
            permission.RegisterPermission(UsePermission, this);

            // 'new' creates objects. The braces fill in their fields.
            kits.Add(new Kit { Name = "starter", Price = 10 });
            kits.Add(new Kit { Name = "builder", Price = 25 });
            kits.Add(new VipKit { Name = "raider", Price = 100, Discount = 30 });
        }

        [ChatCommand("kits")]
        private void KitsCommand(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, UsePermission))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            foreach (Kit kit in kits)
            {
                // Each object runs its own version of Describe().
                player.ChatMessage(kit.Describe());
            }
        }
    }
}
