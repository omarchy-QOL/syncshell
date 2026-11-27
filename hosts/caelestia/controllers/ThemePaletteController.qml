pragma ComponentBehavior: Bound

import QtQuick
import qs.services
import "../models/PanelModel.js" as Model

QtObject {
    readonly property var palette: ({
            mode: Colours.light ? "light" : "dark",
            background: String(Colours.palette.m3surface),
            surface: String(Colours.palette.m3surfaceContainer),
            surfaceVariant: String(Colours.palette.m3surfaceContainerHigh),
            foreground: String(Colours.palette.m3onSurface),
            muted: String(Colours.palette.m3onSurfaceVariant),
            accent: String(Colours.palette.m3primary),
            success: Model.SUCCESS,
            warning: Model.WARNING,
            danger: Model.ERROR,
            border: String(Colours.palette.m3outline),
            info: Model.INFO
        })
}
