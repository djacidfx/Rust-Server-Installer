namespace Oxide.Plugins
{
    [Info("EditorCheck", "YourName", "1.0.0")]
    [Description("Prints one line when the server has started, to check the editor setup.")]
    public class EditorCheck : RustPlugin
    {
        private void OnServerInitialized()
        {
            Puts("EditorCheck: the server has finished starting.");
        }
    }
}
