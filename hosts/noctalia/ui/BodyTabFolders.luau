local Ui = require("./UiConstants.luau")
local Selector = require("./BodyTabFoldersSelector.luau")
local Card = require("./BodyTabFoldersCard.luau")
local Model = require("../models/PanelModel.luau")
local IconButton = require("./SharedWidgetIconButton.luau")
local Toolbar = require("./SharedWidgetToolbar.luau")
local Palette = require("../controllers/ThemePaletteController.luau")
local BusyIcon = require("./SharedWidgetBusyIcon.luau")
local BodyTabFolders = {}

function BodyTabFolders.render(controller)
    local folders = controller.snapshot.folders or {}
    local folder = Model.find(folders, controller.view.folderId)
    local online = (controller.snapshot.connection or {}).online == true
    local enabled = online and not controller:busy()
    local toolbar = {}
    if #folders > 0 then
        table.insert(toolbar, Selector.render(controller))
    else
        table.insert(toolbar, ui.label({ text = online and "No folders configured."
            or "Folder status is unavailable.", color = "on_surface_variant", fontSize = Ui.bodySmall, flexGrow = 1 }))
    end
    table.insert(toolbar, IconButton.render("Add folder", "plus", function()
        controller:openForm("addFolder")
    end, enabled, nil, "Add folder (locally)"))
    if #folders > 0 then
        table.insert(toolbar, IconButton.render("Sharing", "share", function()
            controller:openForm("sharing", folder)
        end, enabled and folder ~= nil, nil, "Share folder\n(other device)"))
        -- Omarchy swaps this icon for a spinner while its own action runs.
        local pending = controller.view.pending
        local linking = folder and pending and (pending.action == "folder.pause" or pending.action == "folder.resume")
            and (pending.args or {}).folderId == folder.id
        local linkRole = folder and folder.paused and Palette.roles.success or "error"
        table.insert(toolbar, IconButton.render(folder and folder.paused and "Link" or "Unlink",
            linking and BusyIcon.spin(controller, "loader", linkRole, "loader-2", Ui.title) or (folder and folder.paused and "link" or "x"), function()
                controller:confirm(folder.paused
                    and ("Link folder: " .. Model.folderLabel(folder) .. " (folder ID: " .. folder.id .. ")?\n\nSyncthing will resume synchronization for this folder.")
                    or ("Unlink folder: " .. Model.folderLabel(folder) .. " (folder ID: " .. folder.id .. ")?\n\nSyncthing will pause synchronization. Its configuration and local files remain."),
                    folder.paused and "folder.resume" or "folder.pause", { folderId = folder.id })
            end, enabled and folder ~= nil, nil,
            folder and (folder.paused and "Link folder" or "Unlink folder (locally)") or "Select a folder", nil,
            linkRole, "on_surface/0.5"))
    end
    local children = { Toolbar.render("folder-toolbar", toolbar) }
    if controller.dropdownList then table.insert(children, controller.dropdownList)
    elseif #folders > 0 then table.insert(children, Card.render(controller, folder)) end
    return ui.column({ key = "folders", gap = 8 }, children)
end

return BodyTabFolders
