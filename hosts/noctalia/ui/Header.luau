local Ui = require("./UiConstants.luau")
local TextButton = require("./SharedWidgetTextButton.luau")
local InfoPair = require("./SharedWidgetInfoPair.luau")
local Model = require("../models/PanelModel.luau")
local Palette = require("../controllers/ThemePaletteController.luau")
local Header = {}

-- Only the header shows action notices, so this stays out of the shared widgets.
local function notice(controller, text, color, title)
    text = tostring(text or "")
    local children = { ui.label({ text = text, color = color or "on_surface", fontSize = Ui.bodySmall, maxLines = 3 }) }
    if #text > 180 or select(2, string.gsub(text, "\n", "")) > 2 then
        table.insert(children, TextButton.render("Full " .. title, function()
            controller.view.details = { title = title, text = text }; controller:save()
        end, true, "ghost"))
    end
    return ui.column({ gap = 4 }, children)
end

local function truncated(values)
    for _, key in { "devices", "folders", "folderDevices", "pendingFolders", "pendingOffers", "pendingDevices", "nearbyDevices" } do
        if ((values or {})[key] or 0) > 0 then return true end
    end
    return false
end

function Header.render(controller, compact)
    local s = controller.snapshot
    local identity, lifecycle, counts = s.identity or {}, s.lifecycle or {}, s.counts or {}
    local localDevice = Model.find(s.devices, identity.deviceId)
    -- Remembered, as Omarchy keeps showing the identity while offline.
    local v = controller.view
    if identity.deviceId then
        v.knownDeviceId = identity.deviceId
        if localDevice and localDevice.name ~= "" then v.knownDeviceName = localDevice.name end
    end
    local hostname = v.knownDeviceName or "This device"
    local deviceId = v.knownDeviceId
    local connection = s.connection or {}
    local total = Model.totals(s)
    local variant = Model.indicator(s, controller.status)
    local canToggle = Model.lifecycleAvailable(lifecycle)
    local managedStop = canToggle and lifecycle.active ~= true
    local title = {
        ui.image({ path = Palette.statusIcon(controller.host, variant), width = Ui.heroIcon, height = Ui.heroIcon,
            opacity = (connection.online and not managedStop) and 1 or 0.5 }),
        ui.column({ gap = 2, flexGrow = 1, minWidth = 0 }, {
            ui.label({ text = "Syncthing", fontSize = Ui.title, fontWeight = "bold", maxLines = 1 }),
            ui.row({ gap = 6, align = "center" }, {
                ui.label({ text = string.upper(hostname), color = "on_surface_variant", fontSize = Ui.caption, fontWeight = "bold", maxLines = 1 }),
                -- A native button drops its glyph below the text at this size.
                ui.row({ key = "Copy ID", gap = 3, align = "center", height = 16, paddingH = 4, radius = 2, border = "outline_variant", borderWidth = 1,
                    visible = deviceId ~= nil, tooltip = "Copy device ID", onClick = function() controller:copy(deviceId, "Device ID copied") end }, {
                    ui.glyph({ name = "copy", size = Ui.caption, color = "on_surface" }),
                    ui.label({ text = "device ID", color = "on_surface", fontSize = Ui.caption - 1, maxLines = 1 }),
                }),
            }),
        }),
    }
    -- Omarchy hides the switch when the instance is not ours to control.
    if canToggle then
        table.insert(title, ui.row({ tooltip = lifecycle.active and "Stop syncing" or "Start syncing" }, {
            -- Folder actions do not block the service, as in Omarchy.
            ui.toggle({ key = "service-toggle-" .. tostring(v.toggleRevision or 0), checked = lifecycle.active == true,
                enabled = string.sub(controller.status.busyAction or "", 1, 10) ~= "lifecycle.",
                onChange = function(value)
                    -- Omarchy's switch swallows clicks during folder actions; `p` still works.
                    local busy = controller.status.busyAction
                    -- A scan the core stopped waiting for still counts, as in Omarchy.
                    if (controller:busy() or controller:askedScanRunning()) and string.sub(busy or "", 1, 10) ~= "lifecycle." then
                        v.toggleRevision = (v.toggleRevision or 0) + 1; controller:save(); return
                    end
                    controller:send(Model.bool(value) and "lifecycle.start" or "lifecycle.stop", {})
                end }),
        }))
    end
    -- Omarchy sets the counts further from the name than from each other.
    local children = { ui.column({ gap = 0 }, { ui.row({ gap = 10, align = "center" }, title), ui.box({ height = 4, fill = "#00000000" }) }) }
    -- Omarchy keeps warnings, errors and notices directly under the name, above
    -- the counts; folder error details live in More.
    -- A deliberate stop reports no connection problem.
    local missing = not connection.online and Model.syncthingMissing(controller.status, s)
    local warning
    if missing then warning = "Syncthing is not installed. Open More for installation help."
    elseif not controller.status.ready and not controller.status.error then warning = "Starting native core"
    elseif managedStop then warning = "Syncing stopped"
    elseif truncated(s.truncation) then warning = "Some Syncthing items exceed panel limits; use the Web UI for the hidden entries"
    elseif lifecycle.canControl then
        local decision = Model.driftDecision(controller.host.getConfig("serviceState"), lifecycle)
        if decision.status == "unsupported" and lifecycle.unitFileState ~= "not-found" then warning = decision.reason end
    end
    if warning then
        -- Omarchy dims the expected states and keeps warning color for real ones.
        local quiet = managedStop or warning == "Starting native core"
        table.insert(children, ui.label({ text = warning, color = quiet and "on_surface_variant" or Palette.roles.warning, fontSize = Ui.bodySmall, maxLines = 0 }))
    end
    local actionRunning = string.sub(controller.status.busyAction or "", 1, 10) == "lifecycle."
    local connectionFailure = not managedStop and not missing and not actionRunning and connection.error and connection.error.message
    local v2 = controller.view
    local actionFailure = (v2.noticeKind == "error" or v2.noticeKind == "uncertain") and v2.message ~= "" and v2.message or nil
    -- One row, in Omarchy's priority: actions, settings, then the connection.
    local failure = actionFailure or controller.status.backgroundError or (not missing and controller.status.error) or connectionFailure
    if failure then table.insert(children, notice(controller, failure, "error", "action details")) end
    if v2.noticeKind == "success" and v2.message ~= "" then
        table.insert(children, notice(controller, v2.message, Palette.roles.success, "action details"))
    end
    -- Omarchy sets status rows off from the counts.
    if #children > 1 and not compact then table.insert(children, ui.box({ height = 2, fill = "#00000000" })) end
    if not compact then
        table.insert(children, InfoPair.render("Folders", counts.folders or 0))
        table.insert(children, InfoPair.render("Devices", tostring(counts.connectedDevices or 0)
            .. " of " .. tostring(counts.devices or 0) .. " connected"))
        table.insert(children, InfoPair.render("Tracked", Model.count(total.files) .. " files · " .. Model.bytes(total.bytes)))
    end
    return ui.column({ gap = 4 }, children)
end

return Header
