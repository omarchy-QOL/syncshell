local Ui = require("./UiConstants.luau")
local TextButton = {}

function TextButton.render(text, callback, enabled, variant, key, tooltip)
    return ui.button({ text = text, onClick = callback, enabled = enabled ~= false,
        variant = variant or "default", height = Ui.control, fontSize = Ui.body, key = key, tooltip = tooltip })
end

-- Native button colors come from the variant; Omarchy tints the outline and text.
function TextButton.tinted(key, text, glyph, color, callback, enabled, help, height)
    enabled = enabled ~= false
    local children = {}
    -- A busy button passes its animated icon as a node.
    if type(glyph) == "table" then table.insert(children, glyph)
    elseif glyph then table.insert(children, ui.glyph({ name = glyph, size = 12, color = color })) end
    table.insert(children, ui.label({ text = text, color = color, fontSize = Ui.body, maxLines = 1 }))
    return ui.row({ key = key, gap = 4, align = "center", height = height or Ui.cardControl, paddingH = glyph and 12 or 6, radius = 6, border = "outline_variant", borderWidth = 1,
        tooltip = help, opacity = enabled and 1 or 0.5, onClick = enabled and callback or nil }, children)
end

function TextButton.chip(key, glyph, text, callback, enabled, help)
    return ui.row({ key = key, gap = 6, align = "center", height = Ui.cardControl, paddingH = 6, radius = 0, border = "outline_variant", borderWidth = 1,
        minWidth = 0, tooltip = help, onClick = enabled ~= false and callback or nil }, {
        ui.glyph({ name = glyph, size = Ui.body, color = "on_surface" }),
        -- Leaves room for the copy button and state badge beside a long name.
        ui.label({ text = text, fontSize = Ui.body, maxLines = 1, maxWidth = 205 }),
    })
end

return TextButton
