local Ui = require("./UiConstants.luau")
local Card = {}

-- One card for folders and devices, as Omarchy's and Dux's: a head with the
-- name chip, copy button and state; three body rows; the action at the end.
-- Missing rows stay as blank placeholders, so the card keeps its height.
local ROWS = 3

function Card.detail(glyph, text)
    return ui.row({ gap = 6, align = "center" }, {
        ui.glyph({ name = glyph, size = Ui.caption, color = "on_surface_variant" }),
        ui.label({ text = text, color = "on_surface_variant", fontSize = Ui.caption, maxLines = 1 }),
    })
end

function Card.render(spec)
    local body = {}
    for index = 1, ROWS do
        table.insert(body, ui.row({ key = "row-" .. index, gap = 4, align = "center", minHeight = Ui.cardRow },
            { spec.rows[index] or ui.label({ text = " ", fontSize = Ui.caption }) }))
    end
    local head = { spec.chip }
    if spec.copy then table.insert(head, spec.copy) end
    table.insert(head, ui.spacer({ flexGrow = 1 }))
    table.insert(head, spec.state)
    return ui.column({ key = spec.key, gap = 2, radius = 0, border = "outline_variant", borderWidth = 1 }, {
        ui.row({ gap = 4, align = "center" }, head),
        ui.row({ gap = 8, align = "end" }, {
            ui.column({ gap = 2, flexGrow = 1, minWidth = 0, paddingH = 8, paddingV = 4 }, body),
            spec.action,
        }),
    })
end

return Card
