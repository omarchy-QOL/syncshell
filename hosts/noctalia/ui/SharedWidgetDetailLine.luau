local Ui = require("./UiConstants.luau")
local DetailLine = {}

function DetailLine.render(glyph, text)
    return ui.row({ gap = 6, align = "center" }, {
        ui.glyph({ name = glyph, size = Ui.caption, color = "on_surface_variant" }),
        ui.label({ text = text, color = "on_surface_variant", fontSize = Ui.caption, maxLines = 1 }),
    })
end

return DetailLine
