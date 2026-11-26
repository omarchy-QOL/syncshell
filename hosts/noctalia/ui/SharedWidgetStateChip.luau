local Ui = require("./UiConstants.luau")
local StateChip = {}

-- The state reads as a chip of the same size, radius and type as the card's
-- action button beside it, as in Dux; its text is Omarchy's caption size.
function StateChip.render(key, text, color)
    return ui.row({ key = key, align = "center", height = Ui.cardControl, paddingH = 12, radius = 6, border = "outline_variant", borderWidth = 1 }, {
        ui.label({ text = text, color = color, fontSize = Ui.caption, fontWeight = "bold", maxLines = 1 }),
    })
end

return StateChip
