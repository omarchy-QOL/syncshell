-- Structural helpers with no canonical widget role, used by several regions.
local Layout = {}

-- The host's separator fades at both ends; Omarchy's is a solid line.
function Layout.separator()
    return ui.row({ height = 1, fill = "outline_variant" }, {})
end

-- Native trees accept at most 256 children per node.
function Layout.column(props, children)
    if #children <= 256 then return ui.column(props, children) end
    local groups = {}
    for first = 1, #children, 128 do
        local rows = {}
        for index = first, math.min(first + 127, #children) do table.insert(rows, children[index]) end
        table.insert(groups, ui.column({ gap = props.gap }, rows))
    end
    return ui.column(props, groups)
end

return Layout
