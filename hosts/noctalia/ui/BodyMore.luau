local Caption = require("./SharedWidgetCaption.luau")
local Layout = require("./SharedWidgetLayout.luau")
local TextButton = require("./SharedWidgetTextButton.luau")
local Ui = require("./UiConstants.luau")
local Model = require("../models/PanelModel.luau")
local Palette = require("../controllers/ThemePaletteController.luau")
local IconButton = require("./SharedWidgetIconButton.luau")
local Details = {}
-- Native trees are bounded, so long error lists page instead of scrolling.
local errorPage = 4

local function installationHelp(controller)
    local s = controller.snapshot
    local installation, connection = s.installation or {}, s.connection or {}
    local text
    if connection.online then text = "Connected to Syncthing. " .. (installation.available and "Local executable found." or "No local executable found; the selected instance may be externally managed.")
    elseif installation.available then text = "Syncthing is installed but this connection is unavailable. Check the endpoint and credentials, or start it through its existing launcher."
    elseif installation.available == false then text = "No local Syncthing executable found. For a remote or container instance, configure its endpoint and credentials. For a local instance, install Syncthing through your distribution or the official downloads page."
    else text = "Installation status is not available yet. Refresh or check the worker error above." end
    local lifecycle = s.lifecycle or {}
    local summary = text .. "\nSyncthing " .. ((s.identity or {}).version or "version unavailable") .. " | " .. (connection.endpoint or "Endpoint not discovered")
    -- The switch is absent for an external instance, so say why here.
    if not lifecycle.canControl and not lifecycle.canStart and not lifecycle.error then
        summary ..= "\nExternal instance: service control requires an explicitly authorized matching local instance. Configure the exact unit and config path in Settings."
    end
    local row = ui.row({ gap = 8, align = "center" }, {
        Caption.render("INSTALLATION"),
        ui.row({ tooltip = summary }, { ui.glyph({ name = "info-circle", size = Ui.title, color = (connection.online or not Model.syncthingMissing(controller.status, controller.snapshot)) and Palette.roles.success or Palette.roles.warning }) }),
        ui.label({ text = Model.shortPath(installation.executablePath or "—", 36), fontSize = Ui.bodySmall, maxLines = 1, flexGrow = 1 }),
        IconButton.render("Installation help", "question-mark", function() controller:openDocumentation("installation") end, true, nil,
            "Open Syncthing installation\nand removal documentation", Ui.control),
    })
    -- Omarchy's line under the row, for its own installer.
    if Model.syncthingMissing(controller.status, controller.snapshot) and not connection.online then
        return ui.column({ gap = 4 }, { row, Caption.hint("Install Syncthing with your package manager. Removal is manual.") })
    end
    return row
end

function Details.render(controller)
    local v, s = controller.view, controller.snapshot
    -- Word first, chevron after, as in Omarchy: the frame on the card's edge,
    -- the word on the card's text inset.
    local children = { ui.row({ key = v.more and "Less" or "More", gap = 6, align = "center", height = Ui.control, radius = 3, paddingH = 8,
        fill = v.moreHover and "on_surface/0.08" or "#00000000",
        onHover = function(hovered) if v.moreHover ~= hovered then v.moreHover = hovered; controller:save() end end,
        onClick = function()
            v.more = not v.more
            if v.more then v.scrollRevision, v.scrollPending = (v.scrollRevision or 0) + 1, true end
            controller:save()
        end }, {
        ui.label({ text = v.more and "Less" or "More", fontSize = Ui.body, maxLines = 1 }),
        ui.glyph({ name = v.more and "chevron-up" or "chevron-down", size = Ui.body, color = "on_surface" }),
    }) }
    if v.more then
        local connection = s.connection or {}
        local problems = Model.problems(s)
        local fresh = connection.online and connection.fresh
        table.insert(children, ui.row({ gap = 8, align = "center" }, {
            Caption.render("SYNCTHING STATUS"),
            ui.label({ text = #problems > 0 and "errors" or (fresh and "clean" or "unavailable"), fontSize = Ui.caption, fontWeight = "bold",
                color = #problems > 0 and "error" or (fresh and Palette.roles.success or "on_surface_variant") }),
        }))
        if not fresh then
            table.insert(children, Caption.hint(#problems > 0 and "Last reported errors; current status is unavailable."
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
                table.insert(rows, Caption.hint(problem.shown < problem.count
                    and ("Showing " .. tostring(problem.shown) .. " of " .. tostring(problem.count) .. " current errors. Open Web UI for the full list.")
                    or ("Showing " .. tostring(problem.shown) .. " current error" .. (problem.shown == 1 and "" or "s") .. ".")))
            end
            if index < math.min(first + errorPage - 1, #problems) then table.insert(rows, Layout.separator()) end
            table.insert(children, ui.column({ key = "problem-" .. problem.id, gap = 4 }, rows))
        end
        if #problems > errorPage then
            table.insert(children, ui.row({ gap = 6 }, {
                TextButton.render("Previous errors", function() v.problemPage -= 1; controller:save() end, v.problemPage > 1, "outline"),
                TextButton.render("Next errors", function() v.problemPage += 1; controller:save() end, first + errorPage <= #problems, "outline"),
            }))
        end
        table.insert(children, installationHelp(controller))
    end
    return Layout.column({ gap = 8 }, children)
end

return Details
