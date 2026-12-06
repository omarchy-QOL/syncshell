local Ui = require("./UiConstants.luau")
local Layout = require("./SharedWidgetLayout.luau")
local Caption = {}

function Caption.render(text, color)
    return ui.label({ text = text, color = color or "on_surface_variant", fontSize = Ui.caption, fontWeight = "bold", maxLines = 1 })
end

function Caption.hint(text, color)
    return ui.label({ text = text, color = color or "on_surface_variant", fontSize = Ui.caption, maxLines = 0 })
end

function Caption.label(text, color)
    text = tostring(text or "")
    local props = { text = text, color = color or "on_surface", fontSize = Ui.bodySmall, maxLines = 0 }
    if #text <= 2048 and select(2, string.gsub(text, "\n", "")) < 80 then return ui.label(props) end
    local rows, first = {}, 1
    while first <= #text do
        local last = math.min(first + 2047, #text)
        local nextByte = string.byte(text, last + 1)
        while nextByte and nextByte >= 128 and nextByte < 192 do
            last += 1; nextByte = string.byte(text, last + 1)
        end
        local scan = first
        for line = 1, 80 do
            local newline = string.find(text, "\n", scan, true)
            if not newline or newline > last then break end
            scan = newline + 1
            if line == 80 then last = newline end
        end
        table.insert(rows, ui.label({ text = string.sub(text, first, last), color = props.color, fontSize = Ui.bodySmall, maxLines = 0 }))
        first = last + 1
    end
    return Layout.column({ gap = 0 }, rows)
end

return Caption
