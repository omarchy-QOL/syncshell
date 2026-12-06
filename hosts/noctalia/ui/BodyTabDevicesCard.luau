local Ui = require("./UiConstants.luau")
local Caption = require("./SharedWidgetCaption.luau")
local TextButton = require("./SharedWidgetTextButton.luau")
local StateChip = require("./SharedWidgetStateChip.luau")
local Model = require("../models/PanelModel.luau")
local Palette = require("../controllers/ThemePaletteController.luau")
local BusyIcon = require("./SharedWidgetBusyIcon.luau")
local IdCopyButton = require("./SharedWidgetIdCopyButton.luau")
local SharedWidgetCard = require("./SharedWidgetCard.luau")
local DetailLine = require("./SharedWidgetDetailLine.luau")
local Card = {}

local detail = DetailLine.render

function Card.render(controller, device)
    if not device then return Caption.label("Select a device. The previous selection may no longer exist.") end
    local connection = controller.snapshot.connection or {}
    local online = connection.online == true
    local enabled = online and not controller:busy()
    local state = device.paused and "PAUSED" or (device.connected and "CONNECTED" or "DISCONNECTED")
    local shared = 0
    local total = #(controller.snapshot.folders or {})
    for _, folder in controller.snapshot.folders or {} do
        if Model.shares(folder, device.id) then shared += 1 end
    end
    local pending = device.paused and "device.resume" or "device.pause"
    local action = (controller.view.pending or {}).action == pending
        and TextButton.tinted("device-pause", device.paused and "RESUMING" or "PAUSING",
            -- Omarchy spins the action's own icon.
            BusyIcon.spin(controller, device.paused and "play" or "pause", Palette.roles.warning, device.paused and "player-play-filled" or "player-pause-filled"),
            Palette.roles.warning, nil, true, device.paused and "Resume synchronization with this device" or "Pause synchronization with this device")
        or ui.button({ key = "device-pause", text = controller:actionLabel(pending, device.paused and "RESUME" or "PAUSE", device.paused and "RESUMING" or "PAUSING"),
        glyph = device.paused and "player-play-filled" or "player-pause-filled", fontSize = Ui.body, glyphSize = Ui.body, height = Ui.cardControl,
        variant = "outline", enabled = enabled, tooltip = device.paused and "Resume synchronization with this device" or "Pause synchronization with this device",
        onClick = function() controller:send(pending, { deviceId = device.id }) end })
    return SharedWidgetCard.render({
        key = "device-" .. device.id,
        chip = TextButton.chip("edit-device-" .. device.id, "device-desktop", Model.deviceLabel(device), function()
            controller:openWebUi()
        end, online, "Open this device in the Web UI"),
        copy = IdCopyButton.render(controller, device.id, "copy-device-" .. device.id, "Copy device ID", "Remote device ID copied"),
        state = StateChip.render("device-state-" .. device.id, state,
            state == "DISCONNECTED" and (Palette.roles.muted .. "/0.6") or Palette.roles[Model.deviceStateRole(device)]),
        rows = {
            detail("folder-filled", tostring(shared) .. "/" .. tostring(total) .. " folder" .. (total == 1 and "" or "s") .. " shared"),
            -- Omarchy's rates sit side by side, 10 px apart.
            ui.row({ gap = 10, align = "center" }, {
                detail("download", Model.bytes(device.downloadBps) .. "/s"),
                detail("upload", Model.bytes(device.uploadBps) .. "/s"),
            }),
            detail("sitemap", device.address or "Address unavailable"),
        },
        action = action,
    })
end

return Card
