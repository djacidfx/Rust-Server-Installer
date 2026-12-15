/* Plugin Development Academy: client-side C# template generator.
 * Pure text generation. It never runs the code it writes and sends nothing anywhere.
 * Generated source is an educational starting point: source-reviewed only, not compiled, not runtime-qualified. */
(function (root) {
  'use strict';
  var RESERVED = ('abstract as base bool break byte case catch char checked class const continue decimal default delegate do double else enum event explicit extern false ' +
    'finally fixed float for foreach goto if implicit in int interface internal is lock long namespace new null object operator out override params private protected public ' +
    'readonly ref return sbyte sealed short sizeof stackalloc static string struct switch this throw true try typeof uint ulong unchecked unsafe ushort using virtual void ' +
    'volatile while var dynamic async await record init when where yield value get set partial nameof').split(' ');
  // Names the generated plugin class must not take: framework types, types the generated code uses, and the
  // names of members the generator writes (a member may not share its enclosing class name).
  var RESERVED_CLASSES = ['RustPlugin', 'CovalencePlugin', 'CarbonPlugin', 'Plugin', 'Oxide', 'Carbon', 'Object', 'String', 'Timer', 'Config', 'BasePlayer', 'Item', 'Interface', 'Info', 'Description',
    'System', 'Math', 'Convert', 'Enum', 'Console', 'Exception', 'DateTime', 'Action', 'Func', 'Dictionary', 'List', 'Permission', 'Lang', 'JsonProperty', 'JsonConvert', 'Newtonsoft', 'UnityEngine',
    'CuiHelper', 'CuiPanel', 'CuiLabel', 'CuiButton', 'CuiElementContainer', 'TextAnchor', 'ConsoleSystem', 'ChatCommand', 'ConsoleCommand',
    'ConfigData', 'StoredData', 'PlayerRecord', 'Init', 'Loaded', 'Unload', 'Shutdown', 'LoadData', 'SaveData', 'ShowPanel', 'LoadConfig', 'SaveConfig', 'LoadDefaultConfig', 'LoadDefaultMessages',
    'OnServerInitialized', 'OnServerSave', 'OnPlayerConnected', 'OnPlayerDisconnected', 'OnTimerTick', 'PanelName', 'Puts', 'PrintWarning', 'PrintToChat'];

  function csString(text) {
    // Besides quotes and backslashes, C# ends a line at U+0085, U+2028 and U+2029, so those are written as escapes too.
    return String(text).replace(/\\/g, '\\\\').replace(/"/g, '\\"').replace(/\r/g, '').replace(/\n/g, ' ')
      .replace(/[\u0000-\u001f\u007f-\u009f\u2028\u2029]/g, function (c) { return '\\u' + ('0000' + c.charCodeAt(0).toString(16)).slice(-4); });
  }
  function pascal(text) {
    return String(text).split(/[^A-Za-z0-9]+/).filter(Boolean).map(function (w) { return w.charAt(0).toUpperCase() + w.slice(1); }).join('');
  }
  function parseLines(text) {
    return String(text || '').split(/\r?\n/).map(function (s) { return s.trim(); }).filter(Boolean);
  }

  function validate(o) {
    var errors = {}, seen = {}, ids = {}, i, line, name, perm, id, chat = [], cons = [], perms = [], lines, parts;
    var BAD = /[\u0000-\u001f\u007f-\u009f\u2028\u2029]/;
    if (!/^[A-Z][A-Za-z0-9]{1,39}$/.test(o.name || '')) errors.name = 'Use PascalCase letters and digits, starting with a capital letter (2 to 40 characters), for example WelcomeHelper.';
    else if (RESERVED.indexOf(o.name) >= 0 || RESERVED.indexOf(o.name.toLowerCase()) >= 0 || RESERVED_CLASSES.indexOf(o.name) >= 0) errors.name = 'That name is reserved by C#, by the plugin framework or by the generated code. Choose another.';
    if (!o.author || BAD.test(o.author) || o.author.length > 60) errors.author = 'Enter an author name of up to 60 characters, on one line.';
    if (!/^\d{1,4}\.\d{1,4}\.\d{1,4}$/.test(o.version || '')) errors.version = 'Use the form major.minor.patch, for example 1.0.0.';
    if ((o.description || '').length > 200 || BAD.test(o.description || '')) errors.description = 'Keep the description on one line, up to 200 characters.';
    lines = parseLines(o.chatCommands);
    for (i = 0; i < lines.length; i++) {
      parts = lines[i].split(':'); name = parts[0].trim(); perm = (parts[1] || '').trim();
      if (parts.length > 2) { errors.chatCommands = 'Line "' + lines[i] + '": use only one colon, between the command and its permission.'; break; }
      if (!/^[a-z][a-z0-9_]{0,31}$/.test(name)) { errors.chatCommands = 'Chat command "' + name + '": use lowercase letters, digits and underscores, starting with a letter (up to 32 characters).'; break; }
      if (seen['c:' + name]) { errors.chatCommands = 'Chat command "' + name + '" is listed twice.'; break; }
      seen['c:' + name] = 1;
      id = pascal(name);
      if (ids['c:' + id]) { errors.chatCommands = 'Chat command "' + name + '" is too similar to another one (the generated method names would clash). Differ by more than underscores.'; break; }
      ids['c:' + id] = 1;
      if (perm && !/^[a-z][a-z0-9_]{0,31}$/.test(perm)) { errors.chatCommands = 'Permission "' + perm + '" after the colon must be lowercase letters, digits and underscores.'; break; }
      chat.push({ name: name, perm: perm });
    }
    lines = parseLines(o.consoleCommands);
    for (i = 0; i < lines.length; i++) {
      parts = lines[i].split(':'); name = parts[0].trim(); perm = (parts[1] || '').trim();
      if (parts.length > 2) { errors.consoleCommands = 'Line "' + lines[i] + '": use only one colon, between the command and its permission.'; break; }
      if (!/^[a-z][a-z0-9_]{0,31}(\.[a-z0-9_]{1,31}){0,2}$/.test(name)) { errors.consoleCommands = 'Console command "' + name + '": use lowercase letters, digits and underscores, with single dots between parts, for example ' + (o.name || 'plugin').toLowerCase() + '.status.'; break; }
      if (seen['x:' + name]) { errors.consoleCommands = 'Console command "' + name + '" is listed twice.'; break; }
      seen['x:' + name] = 1;
      id = pascal(name);
      if (ids['x:' + id] || (o.cui && name === (o.name || '').toLowerCase() + '.close')) { errors.consoleCommands = 'Console command "' + name + '" clashes with another command or with the close button command of the interface scaffold. Choose a different name.'; break; }
      ids['x:' + id] = 1;
      if (perm && !/^[a-z][a-z0-9_]{0,31}$/.test(perm)) { errors.consoleCommands = 'Permission "' + perm + '" after the colon must be lowercase letters, digits and underscores.'; break; }
      cons.push({ name: name, perm: perm });
    }
    lines = parseLines(o.permissions);
    for (i = 0; i < lines.length; i++) {
      perm = lines[i];
      if (!/^[a-z][a-z0-9_]{0,31}$/.test(perm)) { errors.permissions = 'Permission "' + perm + '": write only the part after the dot, in lowercase letters, digits and underscores.'; break; }
      if (perms.indexOf(perm) < 0) perms.push(perm);
    }
    chat.concat(cons).forEach(function (c) { if (c.perm && perms.indexOf(c.perm) < 0) perms.push(c.perm); });
    if (!errors.permissions) {
      perms.forEach(function (p) {
        var pid = pascal(p);
        if (ids['p:' + pid] && !errors.permissions) errors.permissions = 'Permission "' + p + '" is too similar to another one (the generated constant names would clash). Differ by more than underscores.';
        ids['p:' + pid] = 1;
      });
    }
    if (chat.length + cons.length > 12) errors.chatCommands = (errors.chatCommands ? errors.chatCommands + ' ' : '') + 'At most 12 commands in total.';
    if (perms.length > 12) errors.permissions = 'At most 12 permissions.';
    return { errors: errors, ok: Object.keys(errors).length === 0, chat: chat, cons: cons, perms: perms };
  }

  function generate(o) {
    var v = validate(o);
    if (!v.ok) return { ok: false, errors: v.errors };
    var carbon = o.framework === 'carbon';
    var lower = o.name.toLowerCase();
    var P = v.perms, hooks = o.hooks || {};
    var usings = ['System', 'System.Collections.Generic', 'Oxide.Core'];
    if (o.config || o.data) usings.push('Newtonsoft.Json');
    if (o.cui) usings.push('Oxide.Game.Rust.Cui', 'UnityEngine');
    usings.sort();
    var L = [];
    function add(s) { L.push(s === undefined ? '' : s); }
    add('// ' + o.name + ' ' + o.version + ' - generated by the WildCat Studio Plugin Development Academy template generator.');
    add('// Educational starting point. Source-reviewed only: not compiled, not executed, not runtime-qualified.');
    add('// Copyright (c) 2026 WildCat Studio - https://wildcatstudio.us/');
    if (o.framework === 'carbon') {
      add('// Licence: GPL-3.0-only. This Carbon-native output is outside the separate MIT licence until the Carbon licensing question is resolved.');
    } else {
      add('// SPDX-License-Identifier: MIT (full text in LICENSING.txt in the Academy download and in the Academy licence register).');
    }
    add('// UNVERIFIED: game members such as BasePlayer.UserIDString, ChatMessage and displayName come from the game\'s own assemblies.');
    add('// Confirm names and signatures in your IDE after referencing your server\'s assemblies.');
    add('// WildCat Studio is an independent, unofficial resource, not endorsed by Facepunch, Oxide, uMod or Carbon.');
    add('// Search for CUSTOMIZE to find every place you are expected to change.');
    if (carbon) {
      add('// UNVERIFIED on Carbon: this project has not confirmed that the Oxide-style members used below exist there.');
      add('// Check each in your IDE and in Carbon\'s own documentation: the permission, timer, lang and Config members,');
      add('// Interface.Oxide.DataFileSystem ReadObject/WriteObject, and the OnServerSave hook.');
    }
    add('// Framework: ' + (carbon ? 'Carbon-native (CarbonPlugin). Does not load on Oxide.' : 'Oxide style RustPlugin (Carbon also loads Oxide-style source plugins).'));
    add();
    usings.forEach(function (u) { add('using ' + u + ';'); });
    add();
    add('namespace ' + (carbon ? 'Carbon.Plugins' : 'Oxide.Plugins'));
    add('{');
    add('    [Info("' + csString(o.name) + '", "' + csString(o.author) + '", "' + o.version + '")]');
    if (o.description) add('    [Description("' + csString(o.description) + '")]');
    add('    public class ' + o.name + ' : ' + (carbon ? 'CarbonPlugin' : 'RustPlugin'));
    add('    {');
    if (P.length) {
      add('        #region Permissions');
      add();
      P.forEach(function (p) { add('        private const string Perm' + pascal(p) + ' = "' + lower + '.' + p + '";'); });
      add();
      add('        #endregion');
      add();
    }
    if (o.config) {
      add('        #region Configuration');
      add();
      add('        private ConfigData config;');
      add();
      add('        private class ConfigData');
      add('        {');
      add('            // CUSTOMIZE: add your own settings here. Each field becomes a key in the JSON file.');
      add('            [JsonProperty("Enabled")]');
      add('            public bool Enabled = true;');
      add();
      add('            [JsonProperty("Chat prefix")]');
      add('            public string ChatPrefix = "[' + csString(o.name) + ']";');
      add('        }');
      add();
      add('        protected override void LoadDefaultConfig()');
      add('        {');
      add('            config = new ConfigData();');
      add('        }');
      add();
      add('        protected override void LoadConfig()');
      add('        {');
      add('            base.LoadConfig();');
      add('            try');
      add('            {');
      add('                config = Config.ReadObject<ConfigData>();');
      add('                if (config == null) throw new Exception("The configuration file is empty.");');
      add('            }');
      add('            catch (Exception ex)');
      add('            {');
      add('                PrintWarning("Configuration could not be read (" + ex.GetType().Name + "). Using defaults.");');
      add('                PrintWarning("To fix it: check the plugin configuration file with a JSON validator (look for a missing comma, quote or bracket), then reload the plugin.");');
      add('                LoadDefaultConfig();');
      add('            }');
      add('            SaveConfig();');
      add('        }');
      add();
      add('        protected override void SaveConfig()');
      add('        {');
      add('            Config.WriteObject(config, true);');
      add('        }');
      add();
      add('        #endregion');
      add();
    }
    if (o.data) {
      add('        #region Stored data');
      add();
      add('        private StoredData stored;');
      add();
      add('        private class PlayerRecord');
      add('        {');
      add('            // CUSTOMIZE: the facts you want to remember about one player.');
      add('            public int Visits;');
      add('            public string LastSeenUtc;');
      add('        }');
      add();
      add('        private class StoredData');
      add('        {');
      add('            public int SchemaVersion = 1;');
      add('            public Dictionary<string, PlayerRecord> Players = new Dictionary<string, PlayerRecord>();');
      add('        }');
      add();
      add('        private void LoadData()');
      add('        {');
      add('            try');
      add('            {');
      add('                stored = Interface.Oxide.DataFileSystem.ReadObject<StoredData>(Name);');
      add('            }');
      add('            catch (Exception ex)');
      add('            {');
      add('                PrintWarning("Stored data could not be read (" + ex.GetType().Name + "). Starting empty. Back up the damaged file before the next save replaces it.");');
      add('            }');
      add('            if (stored == null) stored = new StoredData();');
      add('            if (stored.Players == null) stored.Players = new Dictionary<string, PlayerRecord>();');
      add('        }');
      add();
      add('        private void SaveData()');
      add('        {');
      add('            if (stored != null) Interface.Oxide.DataFileSystem.WriteObject(Name, stored);');
      add('        }');
      add();
      add('        #endregion');
      add();
    }
    if (o.lang) {
      add('        #region Localization');
      add();
      add('        protected override void LoadDefaultMessages()');
      add('        {');
      add('            lang.RegisterMessages(new Dictionary<string, string>');
      add('            {');
      add('                // CUSTOMIZE: add one entry per message. {0}, {1} are filled in by Lang().');
      add('                ["NoPermission"] = "You do not have permission to use this command.",');
      add('                ["Hello"] = "Hello, {0}!"');
      add('            }, this, "en");');
      add('        }');
      add();
      add('        private string Lang(string key, string userId = null, params object[] args)');
      add('        {');
      add('            return string.Format(lang.GetMessage(key, this, userId), args);');
      add('        }');
      add();
      add('        #endregion');
      add();
    }
    if (o.timers) { add('        private Timer repeatingTimer;'); add(); }
    if (o.cui) { add('        private const string PanelName = "' + o.name + '.Panel";'); add(); }
    add('        #region Lifecycle');
    add();
    if (P.length || hooks.Init) {
      add('        private void Init()');
      add('        {');
      P.forEach(function (p) { add('            permission.RegisterPermission(Perm' + pascal(p) + ', this);'); });
      if (hooks.Init) add('            // CUSTOMIZE: earliest startup code. Configuration and language files may not be loaded yet.');
      add('        }');
      add();
    }
    if (hooks.Loaded || o.data) {
      add('        private void Loaded()');
      add('        {');
      if (o.data) add('            LoadData();');
      if (hooks.Loaded) add('            // CUSTOMIZE: runs after configuration and language files have loaded.');
      add('        }');
      add();
    }
    if (hooks.OnServerInitialized || o.timers) {
      add('        private void OnServerInitialized()');
      add('        {');
      if (hooks.OnServerInitialized) add('            // CUSTOMIZE: runs when the server has finished starting (also after a plugin reload).');
      if (o.timers) {
        add('            // CUSTOMIZE: the delay in seconds between runs (300 = every five minutes).');
        add('            repeatingTimer = timer.Every(300f, OnTimerTick);');
      }
      add('        }');
      add();
    }
    if (hooks.Unload || o.timers || o.cui || o.data) {
      add('        private void Unload()');
      add('        {');
      if (o.timers) add('            repeatingTimer?.Destroy();');
      if (o.cui) {
        add('            foreach (var player in BasePlayer.activePlayerList)');
        add('                if (player != null) CuiHelper.DestroyUi(player, PanelName);');
      }
      if (o.data) add('            SaveData();');
      if (hooks.Unload) add('            // CUSTOMIZE: any other cleanup.');
      add('        }');
      add();
    }
    if (hooks.OnServerSave || o.data) {
      add('        private void OnServerSave()');
      add('        {');
      if (o.data) add('            SaveData();');
      if (hooks.OnServerSave) add('            // CUSTOMIZE: runs whenever the server saves its world.');
      add('        }');
      add();
    }
    if (hooks.OnPlayerConnected || o.data) {
      add('        private void OnPlayerConnected(BasePlayer player)');
      add('        {');
      add('            if (player == null) return;');
      if (o.data) {
        add('            PlayerRecord record;');
        add('            if (!stored.Players.TryGetValue(player.UserIDString, out record))');
        add('            {');
        add('                record = new PlayerRecord();');
        add('                stored.Players[player.UserIDString] = record;');
        add('            }');
        add('            record.Visits++;');
        add('            record.LastSeenUtc = DateTime.UtcNow.ToString("o");');
      }
      if (hooks.OnPlayerConnected) add('            // CUSTOMIZE: runs when a player connects.');
      add('        }');
      add();
    }
    if (hooks.OnPlayerDisconnected || o.cui) {
      add('        private void OnPlayerDisconnected(BasePlayer player, string reason)');
      add('        {');
      add('            if (player == null) return;');
      if (o.cui) add('            CuiHelper.DestroyUi(player, PanelName);');
      if (hooks.OnPlayerDisconnected) add('            // CUSTOMIZE: runs when a player leaves. "reason" is the disconnect text.');
      add('        }');
      add();
    }
    add('        #endregion');
    add();
    if (v.chat.length || v.cons.length) { add('        #region Commands'); add(); }
    v.chat.forEach(function (c) {
      add('        [ChatCommand("' + c.name + '")]');
      add('        private void ChatCmd' + pascal(c.name) + '(BasePlayer player, string command, string[] args)');
      add('        {');
      add('            if (player == null) return;');
      if (o.config) add('            if (!config.Enabled) return;');
      if (c.perm) {
        add('            if (!permission.UserHasPermission(player.UserIDString, Perm' + pascal(c.perm) + '))');
        add('            {');
        add('                player.ChatMessage(' + (o.lang ? 'Lang("NoPermission", player.UserIDString)' : '"You do not have permission to use this command."') + ');');
        add('                return;');
        add('            }');
      }
      add('            // CUSTOMIZE: validate "args" before using it. Players can type anything.');
      add('            player.ChatMessage(' + (o.lang ? 'Lang("Hello", player.UserIDString, player.displayName)' : '"Hello, " + player.displayName + "!"') + ');');
      add('        }');
      add();
    });
    v.cons.forEach(function (c) {
      add('        [ConsoleCommand("' + c.name + '")]');
      add('        private void ConsoleCmd' + pascal(c.name) + '(ConsoleSystem.Arg arg)');
      add('        {');
      if (c.perm) {
        add('            // arg.Player() is expected to be null when the command is typed in the server console. Confirm in your IDE.');
        add('            var caller = arg.Player();');
        add('            if (caller == null)');
        add('            {');
        add('                // An unidentified caller (server console, RCON or anything unexpected) is never trusted.');
        add('                arg.ReplyWith("This command needs an identified caller.");');
        add('                return;');
        add('            }');
        add('');
        add('            if (!permission.UserHasPermission(caller.UserIDString, Perm' + pascal(c.perm) + '))');
        add('            {');
        add('                arg.ReplyWith("You do not have permission to use this command.");');
        add('                return;');
        add('            }');
      }
      add('            // CUSTOMIZE: validate arg.Args before using it. Callers can type anything.');
      add('            arg.ReplyWith("OK");');
      add('        }');
      add();
    });
    if (v.chat.length || v.cons.length) { add('        #endregion'); add(); }
    if (o.timers) {
      add('        #region Timers');
      add();
      add('        private void OnTimerTick()');
      add('        {');
      add('            // CUSTOMIZE: work done on every tick. Keep it short: it runs on the main server thread.');
      add('        }');
      add();
      add('        #endregion');
      add();
    }
    if (o.cui) {
      add('        #region User interface');
      add();
      add('        // CUSTOMIZE: nothing calls ShowPanel yet. Call it from one of your commands or hooks, after checking permission.');
      add('        private void ShowPanel(BasePlayer player)');
      add('        {');
      add('            CuiHelper.DestroyUi(player, PanelName);');
      add('            var container = new CuiElementContainer();');
      add('            container.Add(new CuiPanel');
      add('            {');
      add('                Image = { Color = "0.1 0.1 0.12 0.92" },');
      add('                RectTransform = { AnchorMin = "0.3 0.3", AnchorMax = "0.7 0.7" },');
      add('                CursorEnabled = true');
      add('            }, "Overlay", PanelName);');
      add('            container.Add(new CuiLabel');
      add('            {');
      add('                Text = { Text = "' + csString(o.name) + '", FontSize = 20, Align = TextAnchor.MiddleCenter },');
      add('                RectTransform = { AnchorMin = "0 0.8", AnchorMax = "1 1" }');
      add('            }, PanelName);');
      add('            container.Add(new CuiButton');
      add('            {');
      add('                Button = { Command = "' + lower + '.close", Color = "0.55 0.2 0.2 1" },');
      add('                RectTransform = { AnchorMin = "0.35 0.05", AnchorMax = "0.65 0.2" },');
      add('                Text = { Text = "Close", FontSize = 14, Align = TextAnchor.MiddleCenter }');
      add('            }, PanelName);');
      add('            CuiHelper.AddUi(player, container);');
      add('        }');
      add();
      add('        [ConsoleCommand("' + lower + '.close")]');
      add('        private void PanelCloseHandler(ConsoleSystem.Arg arg)');
      add('        {');
      add('            // Button presses arrive as console commands that any client can also type by hand.');
      add('            // CUSTOMIZE: re-check permissions and validate arguments in every callback.');
      add('            var player = arg.Player();');
      add('            if (player == null) return;');
      add('            CuiHelper.DestroyUi(player, PanelName);');
      add('        }');
      add();
      add('        #endregion');
    }
    while (L.length && L[L.length - 1] === '') L.pop();
    add('    }');
    add('}');
    return { ok: true, source: L.join('\n') + '\n', fileName: o.name + '.cs' };
  }

  var api = { validate: validate, generate: generate, csString: csString };
  if (typeof module !== 'undefined' && module.exports) module.exports = api;
  root.AcademyGenerator = api;

  if (typeof document === 'undefined') return;
  function start() {
    var form = document.getElementById('gen-form');
    if (!form) return;
    var out = document.getElementById('gen-out'), status = document.getElementById('gen-status');
    var btnCopy = document.getElementById('gen-copy'), btnDl = document.getElementById('gen-download');
    var statusTimer = null;
    document.getElementById('gen-nojs').hidden = true;
    form.hidden = false;
    document.getElementById('gen-result').hidden = false;
    function read() {
      var f = form.elements, hooks = {};
      ['Init', 'Loaded', 'OnServerInitialized', 'Unload', 'OnServerSave', 'OnPlayerConnected', 'OnPlayerDisconnected'].forEach(function (h) { hooks[h] = f['hook-' + h].checked; });
      return { name: f.name.value.trim(), author: f.author.value.trim(), version: f.version.value.trim(), description: f.description.value.trim(),
        framework: f.framework.value, chatCommands: f.chat.value, consoleCommands: f.cons.value, permissions: f.perms.value, hooks: hooks,
        config: f.config.checked, data: f.data.checked, lang: f.lang.checked, timers: f.timers.checked, cui: f.cui.checked };
    }
    var map = { name: 'name', author: 'author', version: 'version', description: 'description', chatCommands: 'chat', consoleCommands: 'cons', permissions: 'perms' };
    var fieldIds = { name: 'g-name', author: 'g-author', version: 'g-version', description: 'g-desc', chatCommands: 'g-chat', consoleCommands: 'g-cons', permissions: 'g-perms' };
    // Show or clear one error. The text is only rewritten when it changes, so a screen reader is not told the same error again on every keystroke.
    function setError(key, message) {
      var box = document.getElementById('err-' + map[key]), field = document.getElementById(fieldIds[key]);
      if (box.textContent !== message) box.textContent = message;
      if (message) { field.setAttribute('aria-invalid', 'true'); field.setAttribute('aria-describedby', box.id); }
      else { field.removeAttribute('aria-invalid'); field.removeAttribute('aria-describedby'); }
    }
    // The status line is polite and is updated after a short pause, so typing is not interrupted by announcements.
    function setStatus(text, now) {
      clearTimeout(statusTimer);
      if (now) { status.textContent = text; return; }
      statusTimer = setTimeout(function () { status.textContent = text; }, 700);
    }
    function update() {
      var r = generate(read());
      Object.keys(map).forEach(function (k) { setError(k, r.ok ? '' : (r.errors[k] || '')); });
      if (!r.ok) {
        out.textContent = '// Fix the fields that show a message to see the generated source.';
        btnCopy.disabled = btnDl.disabled = true;
        setStatus('There are problems in the form. Read the messages under the fields.');
        return;
      }
      out.textContent = r.source;
      btnCopy.disabled = btnDl.disabled = false;
      btnDl.setAttribute('data-name', r.fileName);
      setStatus('Source updated: ' + r.source.split('\n').length + ' lines for ' + r.fileName + '.');
    }
    function selectOutput() {
      var range = document.createRange(); range.selectNodeContents(out);
      var sel = window.getSelection(); sel.removeAllRanges(); sel.addRange(range);
      setStatus('Selected. Press Ctrl+C to copy.', true);
    }
    form.addEventListener('input', update);
    form.addEventListener('change', update);
    form.addEventListener('submit', function (e) { e.preventDefault(); });
    btnCopy.addEventListener('click', function () {
      if (navigator.clipboard && navigator.clipboard.writeText) {
        navigator.clipboard.writeText(out.textContent).then(function () { setStatus('Copied to the clipboard.', true); }, selectOutput);
      } else selectOutput();
    });
    btnDl.addEventListener('click', function () {
      var blob = new Blob([out.textContent], { type: 'text/plain;charset=utf-8' });
      var a = document.createElement('a');
      a.href = URL.createObjectURL(blob);
      a.download = btnDl.getAttribute('data-name') || 'Plugin.cs';
      document.body.appendChild(a); a.click(); a.remove();
      setTimeout(function () { URL.revokeObjectURL(a.href); }, 1000);
    });
    update();
  }
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', start); else start();
})(typeof window !== 'undefined' ? window : globalThis);
