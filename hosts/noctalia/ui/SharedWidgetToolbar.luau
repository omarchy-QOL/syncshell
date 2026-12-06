local Toolbar = {}

function Toolbar.render(key, items)
    return ui.row({ key = key, gap = 6, align = "center" }, items)
end

return Toolbar
