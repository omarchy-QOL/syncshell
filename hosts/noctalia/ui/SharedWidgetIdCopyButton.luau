local Ui = require("./UiConstants.luau")
local IconButton = require("./SharedWidgetIconButton.luau")
local IdCopyButton = {}

function IdCopyButton.render(controller, value, key, help, notice, size)
    return IconButton.render(key, "copy", function()
        controller:copy(value, notice or "ID copied")
    end, value ~= nil and value ~= "", nil, help, size or Ui.cardControl)
end

return IdCopyButton
