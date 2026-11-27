local Ui = require("./UiConstants.luau")
local Caption = require("./SharedWidgetCaption.luau")
local Layout = require("./SharedWidgetLayout.luau")
local Hint = require("./FooterShortcutHint.luau")
local SettingsMenu = {}

local function row(key, title, description, callback, color, fill)
    return ui.column({ key = key, gap = 2, padding = 8, radius = 0, fill = fill or "#00000000", onClick = callback }, {
        ui.label({ text = title, fontSize = Ui.title, fontWeight = "bold", color = color or "on_surface", maxLines = 1 }),
        ui.label({ text = description, fontSize = Ui.body, color = "on_surface_variant", maxLines = 1 }),
    })
end

function SettingsMenu.render(controller)
    local form = controller.view.form
    return ui.column({ key = "settings-menu", gap = 4 }, {
        Caption.render("SETTINGS"),
        row("settings-open", "Open settings file", "Edit icon and Web UI preferences", function() controller:cancel(); controller:openSettingsFile() end, nil,
            -- Omarchy starts with the first row selected.
            not controller.view.actionCursor and "on_surface/0.18" or nil),
        row("settings-window", "Open Noctalia settings", "All preferences, including the connection", function() controller:cancel(); controller.host.openSettings() end),
        row("settings-webui", "Web UI and service", "Review the Web UI and login state", function()
            form.page = "webui"; controller:save()
        end),
        row("settings-removal", "Cleanly remove Syncthing plugin", "Remove owned Web UI profiles and leave other themes", function()
            form.page = "removal"; controller:save()
        end, "error"),
        Layout.separator(),
        -- The menu is driven by keys too: say how, beside the way back.
        ui.column({ key = "settings-back", gap = 2, padding = 8, radius = 0, fill = "#00000000", onClick = function() controller:cancel() end }, {
            ui.label({ text = "Back [q]", fontSize = Ui.title, fontWeight = "bold", color = "on_surface", maxLines = 1 }),
            ui.row({ gap = 8, align = "center" }, {
                ui.label({ text = "Return to Syncthing", fontSize = Ui.body, color = "on_surface_variant", maxLines = 1, flexGrow = 1 }),
                Hint.shortcut("hjkl", " move"), Hint.shortcut("space", " open"),
            }),
        }),
    })
end

return SettingsMenu
