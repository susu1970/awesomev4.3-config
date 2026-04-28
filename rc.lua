-- If LuaRocks is installed, make sure that packages installed through it are
-- found (e.g. lgi). If LuaRocks is not installed, do nothing.
pcall(require, "luarocks.loader")

-- Standard awesome library
local gears = require("gears")
local awful = require("awful")
require("awful.autofocus")
-- Widget and layout library
local wibox = require("wibox")
local vicious = require("vicious")
-- Theme handling library
local beautiful = require("beautiful")
-- Notification library
local naughty = require("naughty")
local menubar = require("menubar")
local hotkeys_popup = require("awful.hotkeys_popup")
local json = require("json")
-- Enable hotkeys help widget for VIM and other apps
-- when client with a matching name is opened:
require("awful.hotkeys_popup.keys")

-- Load Debian menu entries
local debian = require("debian.menu")
local has_fdo, freedesktop = pcall(require, "freedesktop")
local brightness_widget = require("awesome-wm-widgets.brightness-widget.brightness")

-- 3rd-party widget start
local battery_widget = require("awesome-wm-widgets.battery-widget.battery")
local batteryarc_widget = require("awesome-wm-widgets.batteryarc-widget.batteryarc")
local gerrit_widget = require("awesome-wm-widgets.gerrit-widget.gerrit")
local net_speed_widget = require("awesome-wm-widgets.net-speed-widget.net-speed")
local volume_widget = require('awesome-wm-widgets.volume-widget.volume')
local net_widgets = require("net_widgets")

-- 3rd party widget end

-- {{{ Error handling
-- Check if awesome encountered an error during startup and fell back to
-- another config (This code will only ever execute for the fallback config)
if awesome.startup_errors then
    naughty.notify({
        preset = naughty.config.presets.critical,
        title = "Oops, there were errors during startup!",
        text = awesome.startup_errors
    })
end

-- Handle runtime errors after startup
do
    local in_error = false
    awesome.connect_signal("debug::error", function(err)
        -- Make sure we don't go into an endless error loop
        if in_error then return end
        in_error = true

        naughty.notify({
            preset = naughty.config.presets.critical,
            title = "Oops, an error happened!",
            text = tostring(err)
        })
        in_error = false
    end)
end
-- }}}

-- {{{ Variable definitions
-- Themes define colours, icons, font and wallpapers.
beautiful.init(gears.filesystem.get_themes_dir() .. "default/theme.lua")
-- This is used later as the default terminal and editor to run.
-- terminal = "x-terminal-emulator"
terminal = "wezterm"
editor = os.getenv("EDITOR") or "editor"
editor = "emacs"
editor_cmd = terminal .. " -e " .. editor

-- Default modkey.
-- Usually, Mod4 is the key with a logo between Control and Alt.
-- If you do not like this or do not have such a key,
-- I suggest you to remap Mod4 to another key using xmodmap or other tools.
-- However, you can use another modifier like Mod1, but it may interact with others.
modkey = "Mod4"
--modkey = "Alt"
-- Table of layouts to cover with awful.layout.inc, order matters.
awful.layout.layouts = {


    awful.layout.suit.fair.horizontal,
    awful.layout.suit.floating,
    awful.layout.suit.tile,
    awful.layout.suit.tile.left,
    awful.layout.suit.tile.bottom,
    awful.layout.suit.tile.top,
    awful.layout.suit.fair,

    awful.layout.suit.spiral,
    awful.layout.suit.spiral.dwindle,
    awful.layout.suit.max,
    awful.layout.suit.max.fullscreen,
    awful.layout.suit.magnifier,
    awful.layout.suit.corner.nw,
    awful.layout.suit.corner.ne,
    awful.layout.suit.corner.sw,
    awful.layout.suit.corner.se,
}
-- }}}

-- {{{ Menu
-- Create a launcher widget and a main menu
myawesomemenu = {
    { "hotkeys",     function() hotkeys_popup.show_help(nil, awful.screen.focused()) end },
    { "manual",      terminal .. " -e man awesome" },
    { "edit config", editor_cmd .. " " .. awesome.conffile },
    { "restart",     awesome.restart },
    { "quit",        function() awesome.quit() end },
}

local menu_awesome = { "awesome", myawesomemenu, beautiful.awesome_icon }
local menu_terminal = { "open terminal", terminal }

if has_fdo then
    mymainmenu = freedesktop.menu.build({
        before = { menu_awesome },
        after = { menu_terminal }
    })
else
    mymainmenu = awful.menu({
        items = {
            menu_awesome,
            { "Debian", debian.menu.Debian_menu.Debian },
            menu_terminal,
        }
    })
end


mylauncher = awful.widget.launcher({
    image = beautiful.awesome_icon,
    menu = mymainmenu
})

-- Menubar configuration
menubar.utils.terminal = terminal -- Set the terminal for applications that require it
-- }}}

-- {{{ Session restore
local session_file = gears.filesystem.get_cache_dir() .. (os.getenv("AWESOME_SESSION_FILE") or "session.json")

-- Optional restart settings.  Commands from /proc/<pid>/cmdline are used by
-- default; command overrides are only for apps that need a cleaner entrypoint.
local session_restore_apps = {
    Firefox = { command = "firefox", once = true },
    firefox = { command = "firefox", once = true },
    ["Google-chrome"] = { command = "google-chrome --restore-last-session --disable-session-crashed-bubble", once = true },
    ["google-chrome"] = { command = "google-chrome --restore-last-session --disable-session-crashed-bubble", once = true },
    ["Google-chrome-stable"] = { command = "google-chrome-stable --restore-last-session --disable-session-crashed-bubble", once = true },
    ["google-chrome-stable"] = { command = "google-chrome-stable --restore-last-session --disable-session-crashed-bubble", once = true },
    Chromium = { command = "chromium --restore-last-session --disable-session-crashed-bubble", once = true },
    chromium = { command = "chromium --restore-last-session --disable-session-crashed-bubble", once = true },
    Emacs = { restore_delay = 5 },
    emacs = { restore_delay = 5 },
    ["org.wezfurlong.wezterm"] = { dedupe_by_pid = false },
}

local session_state = nil
local session_pending_clients = {}
local session_restore_active = false

local function session_read_process_cmdline(pid)
    if not pid then
        return nil
    end

    local file = io.open("/proc/" .. tostring(pid) .. "/cmdline", "rb")
    if not file then
        return nil
    end

    local content = file:read("*a")
    file:close()

    local argv = {}
    for arg in content:gmatch("([^%z]+)") do
        table.insert(argv, arg)
    end

    if #argv > 0 then
        return argv
    end

    return nil
end

local function session_read()
    local file = io.open(session_file, "r")
    if not file then
        return nil
    end

    local content = file:read("*a")
    file:close()

    local ok, state = pcall(json.decode, content)
    if ok and type(state) == "table" then
        return state
    end

    return nil
end

local function session_write(state)
    local ok, content = pcall(json.encode, state)
    if not ok then
        return
    end

    local file = io.open(session_file, "w")
    if not file then
        return
    end

    file:write(content)
    file:close()
end

local function session_find_tag(screen_obj, name)
    if not screen_obj or not name then
        return nil
    end

    for _, t in ipairs(screen_obj.tags) do
        if t.name == name then
            return t
        end
    end

    return nil
end

local function session_layout_by_name(name)
    if not name then
        return nil
    end

    for _, layout in ipairs(awful.layout.layouts) do
        if layout.name == name then
            return layout
        end
    end

    return nil
end

local function session_app_for_snapshot(snapshot)
    if snapshot.class and session_restore_apps[snapshot.class] then
        return session_restore_apps[snapshot.class]
    end
    if snapshot.instance and session_restore_apps[snapshot.instance] then
        return session_restore_apps[snapshot.instance]
    end

    return nil
end

local function session_command_for_snapshot(snapshot)
    local app = session_app_for_snapshot(snapshot)
    if app and app.command then
        return app.command, app.once, app.dedupe_by_pid ~= false
    end

    if type(snapshot.command) == "table" and #snapshot.command > 0 then
        return snapshot.command, false, not (app and app.dedupe_by_pid == false)
    end

    return nil, false, not (app and app.dedupe_by_pid == false)
end

local function session_command_key(command)
    if type(command) == "table" then
        return table.concat(command, "\0")
    end

    return command
end

local function session_is_chromium_command(command)
    local executable = command
    if type(command) == "table" then
        executable = command[1]
    end
    if type(executable) ~= "string" then
        return false
    end

    return executable:match("google%-chrome")
        or executable:match("chromium")
end

local function session_fix_chromium_preferences(command)
    if not session_is_chromium_command(command) then
        return
    end

    local home = os.getenv("HOME")
    if not home then
        return
    end
    local chrome_user_data_dir = os.getenv("CHROME_USER_DATA_DIR") or home .. "/.config/google-chrome"
    local chromium_user_data_dir = os.getenv("CHROMIUM_USER_DATA_DIR") or home .. "/.config/chromium"
    local profile_roots = {}
    if chrome_user_data_dir then
        table.insert(profile_roots, chrome_user_data_dir)
    end
    if chromium_user_data_dir then
        table.insert(profile_roots, chromium_user_data_dir)
    end

    for _, root in ipairs(profile_roots) do
        local handle = io.popen("find " .. root .. " -mindepth 2 -maxdepth 2 -name Preferences -type f 2>/dev/null")
        if handle then
            for path in handle:lines() do
                local file = io.open(path, "r")
                if file then
                    local content = file:read("*a")
                    file:close()

                    local ok, preferences = pcall(json.decode, content)
                    if ok and type(preferences) == "table" then
                        preferences.profile = preferences.profile or {}
                        preferences.session = preferences.session or {}

                        preferences.profile.exit_type = "Normal"
                        preferences.profile.exited_cleanly = true
                        preferences.session.restore_on_startup = 1

                        local encode_ok, updated = pcall(json.encode, preferences)
                        if encode_ok then
                            local write_file = io.open(path, "w")
                            if write_file then
                                write_file:write(updated)
                                write_file:close()
                            end
                        end
                    end
                end
            end
            handle:close()
        end
    end
end

local function session_spawn_command(command)
    session_fix_chromium_preferences(command)

    if type(command) == "table" then
        awful.spawn(command)
    else
        awful.spawn.with_shell(command)
    end
end

local function session_client_matches_snapshot(c, snapshot)
    local score = 0

    if snapshot.class and c.class == snapshot.class then
        score = score + 100
    elseif snapshot.class then
        return 0
    end

    if snapshot.instance and c.instance == snapshot.instance then
        score = score + 30
    end
    if snapshot.name and c.name == snapshot.name then
        score = score + 10
    end
    if snapshot.role and c.role == snapshot.role then
        score = score + 5
    end
    if snapshot.type and c.type == snapshot.type then
        score = score + 5
    end

    return score
end

local function session_apply_snapshot(c, snapshot)
    if not c.valid then
        return
    end

    local target_screen = screen[snapshot.screen or 1] or c.screen
    local target_tags = {}

    for _, tag_name in ipairs(snapshot.tags or {}) do
        local t = session_find_tag(target_screen, tag_name)
        if t then
            table.insert(target_tags, t)
        end
    end

    if #target_tags > 0 then
        c:tags(target_tags)
    end

    if snapshot.floating ~= nil then
        c.floating = snapshot.floating
    end
    if snapshot.ontop ~= nil then
        c.ontop = snapshot.ontop
    end
    if snapshot.sticky ~= nil then
        c.sticky = snapshot.sticky
    end
    if snapshot.minimized ~= nil then
        c.minimized = snapshot.minimized
    end
    if snapshot.fullscreen ~= nil then
        c.fullscreen = snapshot.fullscreen
    end
    if snapshot.maximized ~= nil then
        c.maximized = snapshot.maximized
    end
    if snapshot.maximized_horizontal ~= nil then
        c.maximized_horizontal = snapshot.maximized_horizontal
    end
    if snapshot.maximized_vertical ~= nil then
        c.maximized_vertical = snapshot.maximized_vertical
    end
    if snapshot.geometry and snapshot.floating then
        c:geometry(snapshot.geometry)
        awful.placement.no_offscreen(c)
    end
end

local function session_restore_client(c)
    if not session_restore_active then
        return
    end

    local best_index = nil
    local best_score = 0

    for index, snapshot in ipairs(session_pending_clients) do
        local score = session_client_matches_snapshot(c, snapshot)
        if score > best_score then
            best_index = index
            best_score = score
        end
    end

    if not best_index then
        return
    end

    local snapshot = table.remove(session_pending_clients, best_index)
    local app = session_app_for_snapshot(snapshot)
    local restore_delay = app and app.restore_delay or 0

    if restore_delay > 0 then
        gears.timer.start_new(restore_delay, function()
            session_apply_snapshot(c, snapshot)
            return false
        end)
    else
        session_apply_snapshot(c, snapshot)
    end

    if #session_pending_clients == 0 then
        session_restore_active = false
    end
end

local function session_restore_tags(state)
    for _, tag_snapshot in ipairs(state.tags or {}) do
        local s = screen[tag_snapshot.screen]
        local t = session_find_tag(s, tag_snapshot.name)
        if t then
            local layout = session_layout_by_name(tag_snapshot.layout)
            if layout then
                t.layout = layout
            end
            if tag_snapshot.master_width_factor then
                t.master_width_factor = tag_snapshot.master_width_factor
            end
            if tag_snapshot.master_count then
                t.master_count = tag_snapshot.master_count
            end
            if tag_snapshot.column_count then
                t.column_count = tag_snapshot.column_count
            end
        end
    end

    for _, tag_snapshot in ipairs(state.tags or {}) do
        if tag_snapshot.selected then
            local s = screen[tag_snapshot.screen]
            local t = session_find_tag(s, tag_snapshot.name)
            if t then
                t:view_only()
            end
        end
    end
end

local function session_spawn_missing_clients()
    if not session_state then
        return
    end

    local groups = {}
    for _, snapshot in ipairs(session_state.clients or {}) do
        local command, once, dedupe_by_pid = session_command_for_snapshot(snapshot)
        if command then
            local key = session_command_key(command)
            local group = groups[key]
            if not group then
                group = {
                    command = command,
                    desired = 0,
                    classes = {},
                    pids = {},
                    once = once,
                    dedupe_by_pid = dedupe_by_pid,
                }
                groups[key] = group
            end

            if once then
                group.desired = 1
            elseif group.dedupe_by_pid and snapshot.pid then
                if not group.pids[snapshot.pid] then
                    group.pids[snapshot.pid] = true
                    group.desired = group.desired + 1
                end
            else
                group.desired = group.desired + 1
            end

            if snapshot.class then
                group.classes[snapshot.class] = true
            end
            if snapshot.instance then
                group.classes[snapshot.instance] = true
            end
        end
    end

    for _, group in pairs(groups) do
        local current = 0
        for _, c in ipairs(client.get()) do
            if (c.class and group.classes[c.class])
                or (c.instance and group.classes[c.instance]) then
                current = current + 1
            end
        end

        for _ = current + 1, group.desired do
            session_spawn_command(group.command)
        end
    end
end

local function session_restore_startup()
    session_state = session_read()
    if not session_state then
        return
    end

    session_restore_tags(session_state)
    session_pending_clients = gears.table.clone(session_state.clients or {})
    session_restore_active = true

    for _, c in ipairs(client.get()) do
        session_restore_client(c)
    end

    gears.timer.start_new(2, function()
        session_spawn_missing_clients()
        return false
    end)

    gears.timer.start_new(20, function()
        session_pending_clients = {}
        session_restore_active = false
        return false
    end)
end

local function session_save()
    local state = { tags = {}, clients = {} }

    for s in screen do
        for _, t in ipairs(s.tags) do
            table.insert(state.tags, {
                screen = s.index,
                name = t.name,
                selected = t.selected,
                layout = t.layout and t.layout.name or nil,
                master_width_factor = t.master_width_factor,
                master_count = t.master_count,
                column_count = t.column_count,
            })
        end
    end

    for _, c in ipairs(client.get()) do
        if c.valid and c.type ~= "dock" and c.type ~= "desktop" then
            local tags = {}
            for _, t in ipairs(c:tags()) do
                table.insert(tags, t.name)
            end

            local geometry = c:geometry()
            table.insert(state.clients, {
                screen = c.screen and c.screen.index or 1,
                tags = tags,
                pid = c.pid,
                command = session_read_process_cmdline(c.pid),
                class = c.class,
                instance = c.instance,
                name = c.name,
                role = c.role,
                type = c.type,
                floating = c.floating,
                ontop = c.ontop,
                sticky = c.sticky,
                minimized = c.minimized,
                fullscreen = c.fullscreen,
                maximized = c.maximized,
                maximized_horizontal = c.maximized_horizontal,
                maximized_vertical = c.maximized_vertical,
                geometry = geometry,
            })
        end
    end

    session_write(state)
end

awesome.connect_signal("exit", session_save)
-- }}}

-- Keyboard map indicator and switcher
mykeyboardlayout = awful.widget.keyboardlayout()

-- {{{ Wibar
-- Create a textclock widget
mytextclock = wibox.widget.textclock("%Y-%m-%d %A %H:%M:%S", 1)

-- Create a wibox for each screen and add it
local taglist_buttons = gears.table.join(
    awful.button({}, 1, function(t) t:view_only() end),
    awful.button({ modkey }, 1, function(t)
        if client.focus then
            client.focus:move_to_tag(t)
        end
    end),
    awful.button({}, 3, awful.tag.viewtoggle),
    awful.button({ modkey }, 3, function(t)
        if client.focus then
            client.focus:toggle_tag(t)
        end
    end),
    awful.button({}, 4, function(t) awful.tag.viewnext(t.screen) end),
    awful.button({}, 5, function(t) awful.tag.viewprev(t.screen) end)
)

local tasklist_buttons = gears.table.join(
    awful.button({}, 1, function(c)
        if c == client.focus then
            c.minimized = true
        else
            c:emit_signal(
                "request::activate",
                "tasklist",
                { raise = true }
            )
        end
    end),
    awful.button({}, 3, function()
        awful.menu.client_list({ theme = { width = 250 } })
    end),
    awful.button({}, 4, function()
        awful.client.focus.byidx(1)
    end),
    awful.button({}, 5, function()
        awful.client.focus.byidx(-1)
    end))

local function set_wallpaper(s)
    -- Wallpaper
    if beautiful.wallpaper then
        local wallpaper = beautiful.wallpaper
        -- If wallpaper is a function, call it with the screen
        if type(wallpaper) == "function" then
            wallpaper = wallpaper(s)
        end
        gears.wallpaper.maximized(wallpaper, s, true)
    end
end

cpuwidget = wibox.widget.textbox()
vicious.cache(vicious.widgets.cpu)
vicious.register(cpuwidget, vicious.widgets.cpu, "CPU: <span foreground='#20B2AA'> $1% </span>", 3)
memwidget = wibox.widget.textbox()
vicious.cache(vicious.widgets.mem)
vicious.register(memwidget, vicious.widgets.mem, "MEM: <span foreground='#20B2AA'> $1% </span>", 3)

-- Re-set wallpaper when a screen's geometry changes (e.g. different resolution)
screen.connect_signal("property::geometry", set_wallpaper)
awful.screen.connect_for_each_screen(function(s)
    -- Wallpaper
    set_wallpaper(s)

    -- Each screen has its own tag table.
    awful.tag({ "1", "2", "3", "4", "5", "6", "7", "8", "9", "openclaw", "background" }, s, awful.layout.layouts[1])

    -- Create a promptbox for each screen
    s.mypromptbox = awful.widget.prompt()
    -- Create an imagebox widget which will contain an icon indicating which layout we're using.
    -- We need one layoutbox per screen.
    s.mylayoutbox = awful.widget.layoutbox(s)
    s.mylayoutbox:buttons(gears.table.join(
        awful.button({}, 1, function() awful.layout.inc(1) end),
        awful.button({}, 3, function() awful.layout.inc(-1) end),
        awful.button({}, 4, function() awful.layout.inc(1) end),
        awful.button({}, 5, function() awful.layout.inc(-1) end)))
    -- Create a taglist widget
    s.mytaglist = awful.widget.taglist {
        screen  = s,
        filter  = awful.widget.taglist.filter.all,
        buttons = taglist_buttons
    }


    -- Create a tasklist widget
    s.mytasklist = awful.widget.tasklist {
        screen  = s,
        filter  = awful.widget.tasklist.filter.currenttags,
        buttons = tasklist_buttons,
    }

    -- Create the wibox
    s.mywibox = awful.wibar({ position = "top", screen = s })

    -- Add widgets to the wibox
    s.mywibox:setup {
        layout = wibox.layout.align.horizontal,
        { -- Left widgets

            layout = wibox.layout.fixed.horizontal,
            --            mylauncher,
            s.mytaglist,
            s.mypromptbox,
        },

        s.mytasklist, -- Middle widget
        {             -- Right widgets
            mytextclock,
            -- cpuwidget,
            -- memwidget,
            layout = wibox.layout.fixed.horizontal,



            --wibox.widget.systray(),
            --mykeyboardlayout,

            net_speed_widget({
                timeout = 1.5,
            }),
            volume_widget {
            },
            s.mylayoutbox,
        },
    }
end)
-- }}}

-- {{{ Mouse bindings
root.buttons(gears.table.join(
    awful.button({}, 3, function() mymainmenu:toggle() end),
    awful.button({}, 4, awful.tag.viewnext),
    awful.button({}, 5, awful.tag.viewprev)
))
-- }}}

-- {{{ Key bindings
globalkeys = gears.table.join(
    awful.key({}, "XF86AudioRaiseVolume", function() volume_widget:inc(5) end),
    awful.key({}, "XF86AudioLowerVolume", function() volume_widget:dec(5) end),
    awful.key({}, "XF86AudioMute", function() volume_widget:toggle() end),
    awful.key({}, "XF86MonBrightnessUp", function() brightness_widget:inc() end,
        { description = "increase brightness", group = "custom" }),
    awful.key({}, "XF86MonBrightnessDown", function() brightness_widget:dec() end,
        { description = "decrease brightness", group = "custom" }),
    awful.key({ modkey, }, "s", hotkeys_popup.show_help,
        { description = "show help", group = "awesome" }),
    awful.key({ modkey, }, "Left", awful.tag.viewprev,
        { description = "view previous", group = "tag" }),
    awful.key({ modkey, }, "Right", awful.tag.viewnext,
        { description = "view next", group = "tag" }),
    awful.key({ modkey, }, "Escape", awful.tag.history.restore,
        { description = "go back", group = "tag" }),

    awful.key({ modkey, }, "j",
        function()
            awful.client.focus.byidx(1)
        end,
        { description = "focus next by index", group = "client" }
    ),
    awful.key({ modkey, }, "k",
        function()
            awful.client.focus.byidx(-1)
        end,
        { description = "focus previous by index", group = "client" }
    ),
    awful.key({ modkey, }, "w", function() mymainmenu:show() end,
        { description = "show main menu", group = "awesome" }),

    -- Layout manipulation
    awful.key({ modkey, "Shift" }, "j", function() awful.client.swap.byidx(1) end,
        { description = "swap with next client by index", group = "client" }),
    awful.key({ modkey, "Shift" }, "k", function() awful.client.swap.byidx(-1) end,
        { description = "swap with previous client by index", group = "client" }),
    awful.key({ modkey, "Control" }, "j", function() awful.screen.focus_relative(1) end,
        { description = "focus the next screen", group = "screen" }),
    awful.key({ modkey, "Control" }, "k", function() awful.screen.focus_relative(-1) end,
        { description = "focus the previous screen", group = "screen" }),
    awful.key({ modkey, }, "u", awful.client.urgent.jumpto,
        { description = "jump to urgent client", group = "client" }),
    awful.key({ modkey, }, "Tab",
        function()
            awful.client.focus.history.previous()
            if client.focus then
                client.focus:raise()
            end
        end,
        { description = "go back", group = "client" }),

    -- Standard program
    awful.key({ modkey, }, "Return", function() awful.spawn(terminal) end,
        { description = "open a terminal", group = "launcher" }),
    awful.key({ modkey, "Control" }, "r", awesome.restart,
        { description = "reload awesome", group = "awesome" }),
    awful.key({ modkey, "Shift" }, "q", awesome.quit,
        { description = "quit awesome", group = "awesome" }),
    awful.key({ modkey, }, "l", function() awful.tag.incmwfact(0.05) end,
        { description = "increase master width factor", group = "layout" }),
    awful.key({ modkey, }, "h", function() awful.tag.incmwfact(-0.05) end,
        { description = "decrease master width factor", group = "layout" }),
    awful.key({ modkey, "Shift" }, "h", function() awful.tag.incnmaster(1, nil, true) end,
        { description = "increase the number of master clients", group = "layout" }),
    awful.key({ modkey, "Shift" }, "l", function() awful.tag.incnmaster(-1, nil, true) end,
        { description = "decrease the number of master clients", group = "layout" }),
    awful.key({ modkey, "Control" }, "h", function() awful.tag.incncol(1, nil, true) end,
        { description = "increase the number of columns", group = "layout" }),
    awful.key({ modkey, "Control" }, "l", function() awful.tag.incncol(-1, nil, true) end,
        { description = "decrease the number of columns", group = "layout" }),
    awful.key({ modkey, }, "space", function() awful.layout.inc(1) end,
        { description = "select next", group = "layout" }),
    awful.key({ modkey, "Shift" }, "space", function() awful.layout.inc(-1) end,
        { description = "select previous", group = "layout" }),

    awful.key({ modkey, "Control" }, "n",
        function()
            local c = awful.client.restore()
            -- Focus restored client
            if c then
                c:emit_signal(
                    "request::activate", "key.unminimize", { raise = true }
                )
            end
        end,
        { description = "restore minimized", group = "client" }),

    -- Prompt
    awful.key({ modkey }, "r", function() awful.screen.focused().mypromptbox:run() end,
        { description = "run prompt", group = "launcher" }),

    awful.key({ modkey }, "x",
        function()
            awful.prompt.run {
                prompt       = "Run Lua code: ",
                textbox      = awful.screen.focused().mypromptbox.widget,
                exe_callback = awful.util.eval,
                history_path = awful.util.get_cache_dir() .. "/history_eval"
            }
        end,
        { description = "lua execute prompt", group = "awesome" }),
    -- Menubar
    awful.key({ modkey }, "p", function() menubar.show() end,
        { description = "show the menubar", group = "launcher" })
)

clientkeys = gears.table.join(
    awful.key({ modkey, }, "f",
        function(c)
            c.fullscreen = not c.fullscreen
            c:raise()
        end,
        { description = "toggle fullscreen", group = "client" }),
    awful.key({ modkey, "Shift" }, "c", function(c) c:kill() end,
        { description = "close", group = "client" }),
    awful.key({ modkey, "Control" }, "space", awful.client.floating.toggle,
        { description = "toggle floating", group = "client" }),
    awful.key({ modkey, "Control" }, "Return", function(c) c:swap(awful.client.getmaster()) end,
        { description = "move to master", group = "client" }),
    awful.key({ modkey, }, "o", function(c) c:move_to_screen() end,
        { description = "move to screen", group = "client" }),
    awful.key({ modkey, }, "t", function(c) c.ontop = not c.ontop end,
        { description = "toggle keep on top", group = "client" }),
    awful.key({ modkey, }, "n",
        function(c)
            -- The client currently has the input focus, so it cannot be
            -- minimized, since minimized clients can't have the focus.
            c.minimized = true
        end,
        { description = "minimize", group = "client" }),
    awful.key({ modkey, }, "m",
        function(c)
            c.maximized = not c.maximized
            c:raise()
        end,
        { description = "(un)maximize", group = "client" }),
    awful.key({ modkey, "Control" }, "m",
        function(c)
            c.maximized_vertical = not c.maximized_vertical
            c:raise()
        end,
        { description = "(un)maximize vertically", group = "client" }),
    awful.key({ modkey, "Shift" }, "m",
        function(c)
            c.maximized_horizontal = not c.maximized_horizontal
            c:raise()
        end,
        { description = "(un)maximize horizontally", group = "client" })

)

-- Bind all key numbers to tags.
-- Be careful: we use keycodes to make it works on any keyboard layout.
-- This should map on the top row of your keyboard, usually 1 to 9.
for i = 1, 10 do
    globalkeys = awful.util.table.join(globalkeys,
        awful.key({ modkey }, "#" .. i + 9,
            function()
                local screen = mouse.screen
                local tag = awful.tag.gettags(screen)[i]
                if tag then
                    awful.tag.viewonly(tag)
                end
            end),
        awful.key({ modkey, "Control" }, "#" .. i + 9,
            function()
                local screen = mouse.screen
                local tag = awful.tag.gettags(screen)[i]
                if tag then
                    awful.tag.viewtoggle(tag)
                end
            end),
        awful.key({ modkey, "Shift" }, "#" .. i + 9,
            function()
                local tag = awful.tag.gettags(client.focus.screen)[i]
                if client.focus and tag then
                    awful.client.movetotag(tag)
                end
            end),
        awful.key({ modkey, "Control", "Shift" }, "#" .. i + 9,
            function()
                local tag = awful.tag.gettags(client.focus.screen)[i]
                if client.focus and tag then
                    awful.client.toggletag(tag)
                end
            end))
end

clientbuttons = gears.table.join(
    awful.button({}, 1, function(c)
        c:emit_signal("request::activate", "mouse_click", { raise = true })
    end),
    awful.button({ modkey }, 1, function(c)
        c:emit_signal("request::activate", "mouse_click", { raise = true })
        awful.mouse.client.move(c)
    end),
    awful.button({ modkey }, 3, function(c)
        c:emit_signal("request::activate", "mouse_click", { raise = true })
        awful.mouse.client.resize(c)
    end)
)

-- Set keys
root.keys(globalkeys)
-- }}}

-- {{{ Rules
-- Rules to apply to new clients (through the "manage" signal).
awful.rules.rules = {
    -- All clients will match this rule.
    {
        rule = {},
        properties = {
            border_width = beautiful.border_width,
            border_color = beautiful.border_normal,
            focus = awful.client.focus.filter,
            raise = true,
            keys = clientkeys,
            buttons = clientbuttons,
            screen = awful.screen.preferred,
            placement = awful.placement.no_overlap + awful.placement.no_offscreen
        }
    },

    -- Floating clients.
    {
        rule_any = {
            instance = {
                "DTA",   -- Firefox addon DownThemAll.
                "copyq", -- Includes session name in class.
                "pinentry",
            },
            class = {
                "Arandr",
                "Blueman-manager",
                "Gpick",
                "Kruler",
                "MessageWin",  -- kalarm.
                "Sxiv",
                "Tor Browser", -- Needs a fixed window size to avoid fingerprinting by screen size.
                "Wpa_gui",
                "veromix",
                "xtightvncviewer" },

            -- Note that the name property shown in xprop might be set slightly after creation of the client
            -- and the name shown there might not match defined rules here.
            name = {
                "Event Tester", -- xev.
            },
            role = {
                "AlarmWindow",   -- Thunderbird's calendar.
                "ConfigManager", -- Thunderbird's about:config.
                "pop-up",        -- e.g. Google Chrome's (detached) Developer Tools.
            }
        },
        properties = { floating = true }
    },

    -- Add titlebars to normal clients and dialogs
    {
        rule_any = { type = { "normal", "dialog" }
        },
        properties = { titlebars_enabled = false }
    },

    -- Set Firefox to always map on the tag named "2" on screen 1.
    -- { rule = { class = "Firefox" },
    --   properties = { screen = 1, tag = "2" } },
}
-- }}}

-- {{{ Signals
-- Signal function to execute when a new client appears.
client.connect_signal("manage", function(c)
    session_restore_client(c)

    -- Set the windows at the slave,
    -- i.e. put it at the end of others instead of setting it master.
    -- if not awesome.startup then awful.client.setslave(c) end

    if awesome.startup
        and not c.size_hints.user_position
        and not c.size_hints.program_position then
        -- Prevent clients from being unreachable after screen count changes.
        awful.placement.no_offscreen(c)
    end
end)

session_restore_startup()

-- Add a titlebar if titlebars_enabled is set to true in the rules.
client.connect_signal("request::titlebars", function(c)
    -- buttons for the titlebar
    local buttons = gears.table.join(
        awful.button({}, 1, function()
            c:emit_signal("request::activate", "titlebar", { raise = true })
            awful.mouse.client.move(c)
        end),
        awful.button({}, 3, function()
            c:emit_signal("request::activate", "titlebar", { raise = true })
            awful.mouse.client.resize(c)
        end)
    )

    awful.titlebar(c):setup {
        { -- Left
            awful.titlebar.widget.iconwidget(c),
            buttons = buttons,
            layout  = wibox.layout.fixed.horizontal
        },
        {     -- Middle
            { -- Title
                align  = "center",
                widget = awful.titlebar.widget.titlewidget(c)
            },
            buttons = buttons,
            layout  = wibox.layout.flex.horizontal
        },
        { -- Right
            awful.titlebar.widget.floatingbutton(c),
            awful.titlebar.widget.maximizedbutton(c),
            awful.titlebar.widget.stickybutton(c),
            awful.titlebar.widget.ontopbutton(c),
            awful.titlebar.widget.closebutton(c),
            layout = wibox.layout.fixed.horizontal()
        },
        layout = wibox.layout.align.horizontal
    }
end)

-- Enable sloppy focus, so that focus follows mouse.
client.connect_signal("mouse::enter", function(c)
    c:emit_signal("request::activate", "mouse_enter", { raise = false })
end)

client.connect_signal("focus", function(c) c.border_color = beautiful.border_focus end)
client.connect_signal("unfocus", function(c) c.border_color = beautiful.border_normal end)
-- }}}
