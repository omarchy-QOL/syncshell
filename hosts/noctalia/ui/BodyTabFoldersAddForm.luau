local Palette = require("../controllers/ThemePaletteController.luau")
local Ui = require("./UiConstants.luau")
local FormField = require("./SharedWidgetFormField.luau")
local Caption = require("./SharedWidgetCaption.luau")
local TextButton = require("./SharedWidgetTextButton.luau")
local BodyFormHeader = require("./BodyFormHeader.luau")
local Model = require("../models/PanelModel.luau")
local MultiSelect = require("./SharedWidgetMultiSelect.luau")
local Dropdown = require("./SharedWidgetDropdown.luau")
local Picker = require("./BodyTabFoldersAddFormPicker.luau")
local Validation = require("../models/FormModel.luau")
local Form = {}

local function trailing(key, text, help, callback, enabled)
    return ui.button({ key = key, text = text, tooltip = help, height = Ui.field, fontSize = Ui.caption, variant = "outline", enabled = enabled, onClick = callback })
end

local function source(controller, form)
    local rows = { { id = "", label = "Create a new folder identity", description = "Create a folder or enter an existing folder ID" } }
    local offers, encrypted = {}, 0
    for id, pending in controller.snapshot.pendingFolders or {} do
        local isEncrypted = false
        for _, offer in pending.offeredBy or {} do
            isEncrypted = isEncrypted or offer.receiveEncrypted == true or offer.remoteEncrypted == true
        end
        if isEncrypted then encrypted += 1 end
        for deviceId, offer in pending.offeredBy or {} do
            if isEncrypted then -- counted once below
            else
                local key = controller.host.json.encode({ id, deviceId })
                local device = Model.find(controller.snapshot.devices, deviceId)
                offers[key] = { id = id, deviceId = deviceId, label = offer.label ~= nil and offer.label ~= "" and offer.label or id }
                table.insert(rows, { id = key, label = offer.label ~= "" and offer.label or id, trailing = "(by " .. (device and Model.deviceLabel(device) or "Unknown device") .. ")",
                    description = id .. " | Offered by " .. (device and device.name or deviceId) .. " | " .. deviceId })
            end
        end
    end
    table.sort(rows, function(a, b) if a.id == "" or b.id == "" then return a.id == "" and b.id ~= "" end; return a.id < b.id end)
    local selected = form.pendingDeviceId and controller.host.json.encode({ form.folderId, form.pendingDeviceId }) or ""
    local children = {}
    -- Omarchy offers the source only when an invitation exists.
    if form.kind == "addFolder" and #rows > 1 then
        table.insert(children, Dropdown.render(controller, form, "folder-source", "Folder source", rows, selected, function(key)
            local offer = offers[key]
            form.selected = {}
            form.pendingDeviceId = offer and offer.deviceId or nil
            form.folderId, form.label = offer and offer.id or "", offer and offer.label or (form.labelFromOffer and "" or form.label)
            form.labelFromOffer = offer ~= nil
            form.idRevision, form.labelRevision = (form.idRevision or 0) + 1, (form.labelRevision or 0) + 1
            form.prepareError = nil
            if offer then form.selected[offer.deviceId] = true else controller:send("folder.suggest-id", {}) end
        end))
    end
    if encrypted > 0 then
        table.insert(children, Caption.hint(tostring(encrypted) .. " encrypted folder offer" .. (encrypted == 1 and " requires" or "s require") .. " the Syncthing Web UI.", Palette.roles.warning))
    end
    if #children == 0 then return ui.column({ visible = false }) end
    return ui.column({ gap = 6 }, children)
end

function Form.render(controller, form)
    if form.picker then return Picker.render(controller, form) end
    local devices = Model.remoteDevices(controller.snapshot)
    local selected = #Model.selected(form.selected)
    local children = {
        BodyFormHeader.render(controller, "ADD FOLDER"),
        source(controller, form),
        FormField.render(controller, form, "path", "Local directory", { focus = true, revision = form.pathRevision,
            placeholder = "/path/to/my/folder", trailing = trailing("Browse directories", "BROWSE", "Choose an existing local directory", function()
                Picker.open(controller, form.path ~= "" and form.path or (controller.host.getenv("HOME") or "/"))
            end, not controller:busy()) }),
        FormField.render(controller, form, "label", "Label", { revision = form.labelRevision, onEdited = function() form.labelFromOffer = false end,
            placeholder = "Derived from the directory name when empty" }),
        FormField.render(controller, form, "folderId", "Folder ID", { revision = form.idRevision,
            placeholder = (controller.view.pending or {}).action == "folder.suggest-id" and "Generating..." or "Required folder identity",
            onEdited = function() form.prepareError = nil end,
            onSubmit = function() controller:submitForm() end,
            trailing = trailing(controller:actionKey("generate-id"), "NEW ID", "Generate a new Syncthing folder ID", function()
                -- A new identity leaves any chosen offer, as in Omarchy.
                form.pendingDeviceId, form.folderId, form.idRevision = nil, "", (form.idRevision or 0) + 1
                form.prepareError = nil
                controller:send("folder.suggest-id", {})
            end, not controller:busy() and (controller.view.pending or {}).action ~= "folder.suggest-id") }),
        form.prepareError and Caption.hint(form.prepareError, "error") or Caption.hint("Reuse the exact ID to rejoin an existing remote folder. A new ID creates a different folder identity."),
        MultiSelect.render(controller, form, devices),
        Caption.hint(selected == 0 and "Local only: not shared with other devices."
            or "Selected devices receive a share offer and may need to accept it.", selected == 0 and Palette.roles.warning or nil),
    }
    table.insert(children, TextButton.render(controller:actionLabel("folder.add-existing", "ADD FOLDER", "ADDING..."), function() controller:submitForm() end,
        Validation.trim(form.path) ~= "" and Validation.trim(form.folderId) ~= "" and (controller.snapshot.connection or {}).online == true
            and not controller:busy() and controller.status.ready, "outline", "Add folder submit"))
    return ui.column({ gap = 8 }, children)
end

return Form
