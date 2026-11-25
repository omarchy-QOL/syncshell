local Ui = require("./UiConstants.luau")
local BodyTabFoldersCardActivity = require("./BodyTabFoldersCardActivity.luau")
local Caption = require("./SharedWidgetCaption.luau")
local TextButton = require("./SharedWidgetTextButton.luau")
local StateChip = require("./SharedWidgetStateChip.luau")
local Model = require("../models/PanelModel.luau")
local Palette = require("../controllers/ThemePaletteController.luau")
local BusyIcon = require("./SharedWidgetBusyIcon.luau")
local IdCopyButton = require("./SharedWidgetIdCopyButton.luau")
local SharedWidgetCard = require("./SharedWidgetCard.luau")
local Card = {}

function Card.render(controller, folder)
    if not folder then return Caption.label("Select a folder. The previous selection may no longer exist.") end
    local online = (controller.snapshot.connection or {}).online == true
    local rescan = controller:rescanState()
    local state = Model.folderState(controller.snapshot, folder, controller.view, rescan)
    local scanning = Model.folderRescanning(controller.snapshot, folder, rescan)
    local enabled = online and not controller:busy()
    local problem = state == "ERROR"
    local color = state == "UNKNOWN" and (Palette.roles.muted .. "/0.6") or Palette.roles[Model.folderStateRole(state)]
    local action
    if folder.paused then
        action = TextButton.tinted("Forget", "FORGET", "circle-x-filled", "error", function()
            controller:confirm("Forget folder: " .. Model.folderLabel(folder) .. " (folder ID: " .. folder.id .. ")?\n\n"
                .. "This removes only its Syncthing configuration. The directory and data files will not be deleted. "
                .. ((folder.markerName or ".stfolder") == ".stfolder" and "Syncthing will also attempt to remove its internal .stfolder marker. " or "")
                .. "Rejoining the same remote folder requires this exact Folder ID.",
                "folder.forget", { folderId = folder.id })
        end, enabled, "Remove only this unlinked Syncthing configuration")
    elseif scanning then
        action = TextButton.tinted("Rescan", "RESCANNING", BusyIcon.spin(controller, "rescan", Palette.roles.warning, "rotate-clockwise"), Palette.roles.warning, nil, true, "Rescan this folder for local changes")
    else
        action = ui.button({ key = "Rescan", text = "RESCAN", glyph = "rotate-clockwise", fontSize = Ui.body, glyphSize = Ui.body, height = Ui.cardControl,
            variant = "outline", enabled = enabled, tooltip = "Rescan this folder for local changes",
            onClick = function() controller:send("folder.rescan", { folderId = folder.id }) end })
    end
    local meta = Model.folderMeta(controller.snapshot, folder, scanning)
    local metaRow = { ui.label({ text = meta, fontSize = Ui.caption, maxLines = 1,
        maxWidth = problem and 120 or nil, color = problem and "error" or "on_surface_variant" }) }
    if problem then
        table.insert(metaRow, ui.row({ key = "see-more", onClick = function()
            local v = controller.view
            v.folderId, v.more = folder.id, not v.more
            if v.more then v.scrollRevision, v.scrollPending = (v.scrollRevision or 0) + 1, true end
            controller:save()
        end }, { Caption.hint('(see "More" below)', "error") }))
    end
    return SharedWidgetCard.render({
        key = "folder-" .. folder.id,
        chip = TextButton.chip("open-folder-" .. folder.id, "folder-filled", Model.folderLabel(folder), function()
            controller:openPath(folder.path)
        end, type(folder.path) == "string" and folder.path ~= "", "Open " .. (folder.path or "folder")),
        copy = IdCopyButton.render(controller, folder.id, "copy-folder-" .. folder.id, "Copy folder ID", "Folder ID copied"),
        state = StateChip.render("folder-state-" .. folder.id, state, color),
        rows = {
            -- Omarchy reserves the activity line so the card keeps its height.
            BodyTabFoldersCardActivity.render(controller, not folder.paused and folder.id or nil),
            -- The whole error on hover, as in Dux, instead of a taller card.
            ui.row({ gap = 4, align = "center", tooltip = problem and meta or nil }, metaRow),
            ui.label({ text = Model.shortPath(folder.path, 40), color = "on_surface_variant", fontSize = Ui.caption, maxLines = 1 }),
        },
        action = action,
    })
end

return Card
