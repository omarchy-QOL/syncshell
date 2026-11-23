local SharedWidgetControls = require("./SharedWidgetControls.luau")
local Ui = require("./UiConstants.luau")
local Model = require("../models/PanelModel.luau")
local Palette = require("../controllers/ThemePaletteController.luau")
local BodyMoreInstallationHelp = require("./BodyMoreInstallationHelp.luau")
local Details = {}
-- Native trees are bounded, so long error lists page instead of scrolling.
local errorPage = 4

function Details.render(controller)
    local v, s = controller.view, controller.snapshot
    -- A row, not a native button: the button's inner padding pushed the arrow
    -- right of the card edge, while Omarchy's arrow lines up with the card.
    local children = { ui.row({ key = v.more and "Less" or "More", gap = 8, align = "center", height = Ui.control, radius = 3,
        fill = v.moreHover and "on_surface/0.08" or "#00000000",
        onHover = function(hovered) if v.moreHover ~= hovered then v.moreHover = hovered; controller:save() end end,
        onClick = function()
            v.more = not v.more
            if v.more then v.scrollRevision, v.scrollPending = (v.scrollRevision or 0) + 1, true end
            controller:save()
        end }, {
        ui.glyph({ name = v.more and "chevron-up" or "chevron-down", size = Ui.title, color = "on_surface" }),
        ui.label({ text = v.more and "Less" or "More", fontSize = Ui.body, maxLines = 1 }),
    }) }
    if v.more then
        local connection = s.connection or {}
        local problems = Model.problems(s)
        local fresh = connection.online and connection.fresh
        table.insert(children, ui.row({ gap = 8, align = "center" }, {
            SharedWidgetControls.caption("SYNCTHING STATUS"),
            ui.label({ text = #problems > 0 and "errors" or (fresh and "clean" or "unavailable"), fontSize = Ui.caption, fontWeight = "bold",
                color = #problems > 0 and "error" or (fresh and Palette.roles.success or "on_surface_variant") }),
        }))
        if not fresh then
            table.insert(children, SharedWidgetControls.hint(#problems > 0 and "Last reported errors; current status is unavailable."
                or "Current Syncthing status is unavailable."))
        end
        v.problemPage = math.clamp(v.problemPage or 1, 1, math.max(1, math.ceil(#problems / errorPage)))
        local first = (v.problemPage - 1) * errorPage + 1
        for index = first, math.min(first + errorPage - 1, #problems) do
            local problem = problems[index]
            local rows = {
                ui.row({ gap = 4, align = "center" }, {
                    ui.glyph({ name = "folder-filled", size = Ui.caption, color = "on_surface_variant" }),
                    ui.label({ text = "affected: " .. Model.middlePath(problem.path, 54), color = "on_surface_variant", fontSize = Ui.caption, maxLines = 1 }),
                }),
                ui.label({ text = Model.errorText(problem.status), color = "error", fontSize = Ui.bodySmall, maxLines = 0 }),
            }
            if problem.count > 0 then
                table.insert(rows, SharedWidgetControls.hint(problem.shown < problem.count
                    and ("Showing " .. tostring(problem.shown) .. " of " .. tostring(problem.count) .. " current errors. Open Web UI for the full list.")
                    or ("Showing " .. tostring(problem.shown) .. " current error" .. (problem.shown == 1 and "" or "s") .. ".")))
            end
            if index < math.min(first + errorPage - 1, #problems) then table.insert(rows, SharedWidgetControls.separator()) end
            table.insert(children, ui.column({ key = "problem-" .. problem.id, gap = 4 }, rows))
        end
        if #problems > errorPage then
            table.insert(children, ui.row({ gap = 6 }, {
                SharedWidgetControls.button("Previous errors", function() v.problemPage -= 1; controller:save() end, v.problemPage > 1, "outline"),
                SharedWidgetControls.button("Next errors", function() v.problemPage += 1; controller:save() end, first + errorPage <= #problems, "outline"),
            }))
        end
        table.insert(children, BodyMoreInstallationHelp.render(controller))
    end
    return SharedWidgetControls.column({ gap = 8 }, children)
end

return Details
