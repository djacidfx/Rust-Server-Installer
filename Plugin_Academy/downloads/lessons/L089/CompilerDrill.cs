using System.Collections.Generic;

namespace Oxide.Plugins
{
    [Info("CompilerDrill", "Academy", "1.0.0")]
    [Description("A small plugin used to practise reading compiler messages.")]
    public class CompilerDrill : RustPlugin
    {
        private readonly List<string> notes = new List<string>();

        private void Init()
        {
            notes.Add("Plugin initialised");
            Puts("CompilerDrill started with {0} note(s).", notes.Count);
        }

        [ChatCommand("drill")]
        private void CmdDrill(BasePlayer player, string command, string[] args)
        {
            player.ChatMessage("Compiler drill is loaded. Notes recorded: " + notes.Count);
        }
    }
}
