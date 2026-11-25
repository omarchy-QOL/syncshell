local Caption = require("./SharedWidgetCaption.luau")
local Service = {}

-- Status only: a disagreement between preference and systemd opens Omarchy's
-- choice dialog instead.
function Service.render(controller)
    local lifecycle = controller.snapshot.lifecycle or {}
    return ui.column({ gap = 4 }, {
        Caption.render("SERVICE AT LOGIN"),
        Caption.label("Preferred: " .. tostring(controller.host.getConfig("serviceState")) .. " | Actual: " .. (lifecycle.unitFileState or "unknown")),
        Caption.label("Running now: " .. (lifecycle.activeState or (lifecycle.active and "active" or "unknown"))
            .. " | Unit: " .. (lifecycle.unit or "Not bound")),
    })
end

return Service
