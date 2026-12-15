using Oxide.Game.Rust.Cui;
using UnityEngine;

namespace Oxide.Plugins
{
    [Info("CuiInspector", "Academy", "1.0.0")]
    [Description("Builds a small interface description and prints it to the server console")]
    public class CuiInspector : RustPlugin
    {
        private const string PermUse = "cuiinspector.use";
        private const string PanelName = "CuiInspector_Panel";

        void Init()
        {
            permission.RegisterPermission(PermUse, this);
        }

        private CuiElementContainer BuildContainer()
        {
            CuiElementContainer container = new CuiElementContainer();

            container.Add(new CuiPanel
            {
                Image = new CuiImageComponent { Color = "0 0 0 0.8" },
                RectTransform = new CuiRectTransformComponent
                {
                    AnchorMin = "0.35 0.4",
                    AnchorMax = "0.65 0.6"
                }
            }, "Overlay", PanelName);

            container.Add(new CuiLabel
            {
                Text = new CuiTextComponent
                {
                    Text = "Hello from the CUI",
                    FontSize = 18,
                    Align = TextAnchor.MiddleCenter,
                    Color = "1 1 1 1"
                },
                RectTransform = new CuiRectTransformComponent
                {
                    AnchorMin = "0 0",
                    AnchorMax = "1 1"
                }
            }, PanelName);

            return container;
        }

        [ChatCommand("cuidump")]
        void CmdDump(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, PermUse))
            {
                player.ChatMessage("You do not have permission to use this command.");
                return;
            }

            CuiElementContainer container = BuildContainer();
            string json = CuiHelper.ToJson(container, true);

            Puts("Interface description with " + container.Count + " elements:");
            Puts(json);
            player.ChatMessage("The interface description was written to the server console.");
        }
    }
}
