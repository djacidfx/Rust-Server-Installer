// ---- WildCat Studio notice (managed by the Academy build; edit academy/licence.json) ----
// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/
// Educational example from the WildCat Studio Plugin Development Academy. Source-reviewed only: not compiled or run on a Rust server.
// SPDX-License-Identifier: MIT
// The full MIT licence text is in LICENSING.txt in the Academy download and in the Academy licence register.
// ---- end notice ----
using System;
using System.IO;
using Newtonsoft.Json;

namespace Oxide.Plugins
{
    [Info("SafeConfigLoader", "WildCat Studio", "1.0.0")]
    [Description("Recovers from a malformed configuration file without losing the original.")]
    public class SafeConfigLoader : RustPlugin
    {
#if CARBON
        private const string ConfigFolder = "carbon/configs";
#else
        private const string ConfigFolder = "oxide/config";
#endif
        private const string AdminPermission = "safeconfigloader.admin";
        private const float MaxDelay = 60f;
        private const string DefaultMessage = "Welcome to the server, {player}!";

        private Configuration config;
        private string recoveryNotice;

        private class Configuration
        {
            [JsonProperty("Message delay in seconds")]
            public float DelaySeconds = 3f;

            [JsonProperty("Welcome message ({player} is replaced by the name)")]
            public string Message = DefaultMessage;
        }

        private void Init()
        {
            permission.RegisterPermission(AdminPermission, this);
        }

        protected override void LoadDefaultConfig()
        {
            config = new Configuration();
        }

        protected override void LoadConfig()
        {
            base.LoadConfig();

            try
            {
                config = Config.ReadObject<Configuration>();
                if (config == null)
                {
                    throw new InvalidDataException("The configuration file is empty or contains only null.");
                }
            }
            catch (Exception ex)
            {
                RecoverFromBadConfig(ex);
            }

            FixValues();
        }

        protected override void SaveConfig()
        {
            Config.WriteObject(config);
        }

        private void RecoverFromBadConfig(Exception ex)
        {
            string where = Describe(ex);
            string backup = BackupBadFile();

            // Start with defaults in every case so the plugin can run.
            config = new Configuration();

            if (backup != null)
            {
                SaveConfig();
                recoveryNotice = "SafeConfigLoader: the configuration file was unreadable (" + where
                    + "). A copy was kept as " + backup + " and defaults were loaded.";
                PrintError(recoveryNotice);
            }
            else
            {
                recoveryNotice = "SafeConfigLoader: the configuration file was unreadable (" + where
                    + "). No backup could be made, so the file was left untouched. Defaults are used until it is fixed.";
                PrintError(recoveryNotice);
            }
        }

        private string BackupBadFile()
        {
            try
            {
                string source = Path.Combine(ConfigFolder, Name + ".json");
                if (!File.Exists(source))
                {
                    return null;
                }

                string stamp = DateTime.UtcNow.ToString("yyyyMMdd-HHmmssfff");
                string target = Path.Combine(ConfigFolder, Name + ".json." + stamp + ".bad");
                File.Copy(source, target, false);
                return target;
            }
            catch (Exception ex)
            {
                PrintWarning("Backup of the bad configuration failed (" + ex.GetType().Name + ").");
                return null;
            }
        }

        private static string Describe(Exception ex)
        {
            JsonReaderException reader = ex as JsonReaderException;
            if (reader != null)
            {
                return ex.GetType().Name + ", line " + reader.LineNumber + ", position " + reader.LinePosition;
            }
            return ex.GetType().Name;
        }

        private void FixValues()
        {
            bool changed = false;

            if (float.IsNaN(config.DelaySeconds) || config.DelaySeconds < 0f || config.DelaySeconds > MaxDelay)
            {
                PrintWarning("'Message delay in seconds' was outside 0 to " + MaxDelay + "; set to 3.");
                config.DelaySeconds = 3f;
                changed = true;
            }

            if (string.IsNullOrWhiteSpace(config.Message))
            {
                PrintWarning("'Welcome message' was empty; the default text was restored.");
                config.Message = DefaultMessage;
                changed = true;
            }

            if (changed)
            {
                SaveConfig();
            }
        }

        private void OnPlayerConnected(BasePlayer player)
        {
            if (recoveryNotice != null && permission.UserHasPermission(player.UserIDString, AdminPermission))
            {
                player.ChatMessage(recoveryNotice);
            }

            timer.Once(config.DelaySeconds, () =>
            {
                if (player != null && player.IsConnected)
                {
                    player.ChatMessage(config.Message.Replace("{player}", player.displayName));
                }
            });
        }
    }
}
