local Ui = require("./UiConstants.luau")
local Caption = require("./SharedWidgetCaption.luau")
local FormField = {}

function FormField.render(controller, form, key, label, options)
    options = options or {}
    local input = ui.input({ key = "form-" .. tostring(form.token) .. "-" .. key .. "-" .. tostring(options.revision or 0),
        value = form[key] or "", placeholder = options.placeholder or "", focus = options.focus == true, height = Ui.field, fontSize = Ui.body,
        enabled = options.enabled ~= false and not controller:busy(), flexGrow = options.trailing and 1 or nil,
        onChange = function(value)
            form[key] = value
            if options.onEdited then options.onEdited() end
            controller:save()
        end,
        onSubmit = options.onSubmit })
    return ui.column({ gap = 4 }, {
        Caption.render(label),
        options.trailing and ui.row({ gap = 6, align = "center" }, { input, options.trailing }) or input,
    })
end

return FormField
