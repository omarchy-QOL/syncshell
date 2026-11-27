pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.components.containers
import qs.services
import "."
import "../models/PanelModel.js" as Model

Item {
    id: root
    implicitWidth: trigger.implicitWidth
    implicitHeight: trigger.implicitHeight
    readonly property Item boundary: {
        var item = parent;
        while (item && item.objectName !== "syncshellPanel")
            item = item.parent;
        return item;
    }
    property bool alive: true
    Component.onDestruction: alive = false
    property var options: []
    property string value: ""
    property string placeholder: "Select"
    property bool disabled: false
    property bool multiple: false
    property var selectedIds: []
    property var searchOwner: null
    property var filterController: null
    property int totalCount: options.length
    property bool filtersOpen: false
    property string help: ""
    property string localQuery: ""
    readonly property string query: searchOwner ? searchOwner.view.search : localQuery
    readonly property var filtered: options.filter(o => Model.matchesOption(o, query))
    function focusTrigger() {
        trigger.forceActiveFocus();
    }
    signal chosen(string value)
    signal toggled(string value)

    // A field-like trigger: caption left, chevron right, as in Omarchy.
    StyledRect {
        id: trigger
        anchors.fill: parent
        implicitWidth: triggerLabel.implicitWidth + chevron.implicitWidth + Tokens.padding.medium * 3
        implicitHeight: Math.max(triggerLabel.implicitHeight, chevron.implicitHeight) + Tokens.padding.small * 2
        radius: Tokens.rounding.small
        color: root.disabled ? Colours.tPalette.m3surfaceContainer : Colours.palette.m3surfaceContainerHigh
        border.width: activeFocus ? 2 : 1
        border.color: activeFocus || menu.visible ? Colours.palette.m3primary : Colours.palette.m3outlineVariant
        activeFocusOnTab: !root.disabled
        Accessible.role: Accessible.ComboBox
        Accessible.name: triggerLabel.text
        Keys.onPressed: event => {
            if ([Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space, Qt.Key_Down].includes(event.key)) {
                event.accepted = true;
                if (!event.isAutoRepeat && !root.disabled)
                    menu.open();
            }
        }
        StateLayer {
            color: Colours.palette.m3onSurface
            disabled: root.disabled
            onClicked: menu.open()
        }
        SharedWidgetToolTip {
            visible: triggerHover.hovered && !!root.help && !menu.visible
            text: root.help
        }
        HoverHandler {
            id: triggerHover
            enabled: !!root.help
        }
        StyledText {
            id: triggerLabel
            anchors.left: parent.left
            anchors.right: chevron.left
            anchors.leftMargin: Tokens.padding.medium
            anchors.rightMargin: Tokens.padding.small
            anchors.verticalCenter: parent.verticalCenter
            text: root.multiple ? (root.selectedIds.length ? root.selectedIds.length + " selected" : root.placeholder) : (root.options.find(o => o.value === root.value)?.label || root.placeholder)
            textFormat: Text.PlainText
            elide: Text.ElideRight
            color: root.disabled ? Colours.palette.m3outline : Colours.palette.m3onSurface
        }
        MaterialIcon {
            id: chevron
            anchors.right: parent.right
            anchors.rightMargin: Tokens.padding.medium
            anchors.verticalCenter: parent.verticalCenter
            text: menu.visible ? "expand_less" : "expand_more"
            color: Colours.palette.m3onSurfaceVariant
            fontStyle: Tokens.font.icon.medium
        }
    }
    QQC.Popup {
        id: menu
        parent: trigger
        // mapToItem() does not notify when an enclosing flickable scrolls, so
        // a binding kept the position from before focus scrolled the form.
        function place() {
            if (!root.boundary) {
                y = trigger.height;
                return;
            }
            const top = trigger.mapToItem(root.boundary, 0, 0).y;
            y = Math.max(-top, Math.min(trigger.height, root.boundary.height - top - height));
        }
        onAboutToShow: place()
        onHeightChanged: if (visible)
            place()
        width: trigger.width
        height: Math.min(root.boundary?.height || 540, 540, contentColumn.implicitHeight + padding * 2)
        padding: root.Tokens.padding.medium
        modal: true
        focus: true
        closePolicy: QQC.Popup.CloseOnEscape | QQC.Popup.CloseOnPressOutside
        onOpened: {
            search.forceActiveFocus();
            list.currentIndex = Math.max(0, root.filtered.findIndex(o => o.value === root.value));
        }
        onClosed: if (root.alive && root.visible)
            trigger.forceActiveFocus()
        background: StyledRect {
            color: Colours.palette.m3surfaceContainerHigh
            radius: root.Tokens.rounding.medium
        }
        contentItem: ColumnLayout {
            id: contentColumn
            RowLayout {
                Layout.fillWidth: true
                SharedWidgetFormField {
                    id: search
                    Layout.fillWidth: true
                    hint: "Search"
                    text: root.query
                    onTextEdited: {
                        if (root.searchOwner)
                            root.searchOwner.update({
                                search: text
                            });
                        else
                            root.localQuery = text;
                    }
                    Keys.onDownPressed: {
                        list.forceActiveFocus();
                        list.currentIndex = 0;
                    }
                    // Enter takes the highlighted match, as in Omarchy's search.
                    onAccepted: {
                        const row = root.filtered[Math.max(0, Math.min(list.currentIndex, root.filtered.length - 1))];
                        if (row)
                            root.select(row.value);
                    }
                }
                SharedWidgetIconButton {
                    visible: !!root.filterController
                    icon: "filter_list"
                    help: "Folder filters and sort order"
                    onClicked: root.filtersOpen = !root.filtersOpen
                }
            }
            StyledText {
                Layout.fillWidth: true
                text: root.filtered.length + " of " + root.totalCount + " results"
                color: Colours.palette.m3onSurfaceVariant
            }
            BodyTabFoldersViewOptions {
                Layout.fillWidth: true
                visible: !!root.filterController && root.filtersOpen
                controller: root.filterController
            }
            // An empty list kept its last height, which pushed "No matches"
            // below the menu's background.
            StyledListView {
                id: list
                visible: root.filtered.length > 0
                Layout.fillWidth: true
                Layout.fillHeight: true
                implicitHeight: Math.min(220, contentHeight)
                clip: true
                model: root.filtered
                spacing: root.Tokens.spacing.extraSmall
                keyNavigationEnabled: true
                QQC.ScrollBar.vertical: StyledScrollBar {
                    flickable: list
                }
                // DMS-like rows: name, dim detail line, state on the right.
                delegate: StyledRect {
                    id: row
                    required property var modelData
                    required property int index
                    readonly property bool picked: root.multiple && root.selectedIds.includes(modelData.value)
                    readonly property string role: Model.folderStateRole(modelData.status || "") !== "muted" ? Model.folderStateRole(modelData.status || "") : Model.deviceStateRole(modelData.status || "")
                    width: ListView.view.width
                    implicitHeight: rowContent.implicitHeight + root.Tokens.padding.small * 2
                    radius: root.Tokens.rounding.small
                    color: ListView.isCurrentItem ? Colours.palette.m3secondaryContainer : "transparent"
                    Accessible.role: Accessible.ListItem
                    Accessible.name: modelData.label
                    StateLayer {
                        color: Colours.palette.m3onSurface
                        onClicked: {
                            list.currentIndex = row.index;
                            root.select(row.modelData.value);
                        }
                    }
                    SharedWidgetToolTip {
                        visible: rowHover.hovered && !!(row.modelData.help || row.modelData.detail)
                        text: row.modelData.help || row.modelData.detail || ""
                    }
                    HoverHandler {
                        id: rowHover
                    }
                    RowLayout {
                        id: rowContent
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.leftMargin: root.Tokens.padding.medium
                        anchors.rightMargin: root.Tokens.padding.medium
                        spacing: root.Tokens.spacing.small
                        MaterialIcon {
                            visible: root.multiple
                            text: row.picked ? "check_box" : "check_box_outline_blank"
                            color: row.picked ? Colours.palette.m3primary : Colours.palette.m3onSurfaceVariant
                            fontStyle: root.Tokens.font.icon.medium
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0
                            StyledText {
                                Layout.fillWidth: true
                                text: row.modelData.label
                                textFormat: Text.PlainText
                                elide: Text.ElideRight
                            }
                            StyledText {
                                Layout.fillWidth: true
                                visible: !!row.modelData.detail
                                text: row.modelData.detail || ""
                                textFormat: Text.PlainText
                                elide: Text.ElideMiddle
                                font: root.Tokens.font.label.medium
                                color: Colours.palette.m3onSurfaceVariant
                            }
                        }
                        StyledText {
                            visible: !!row.modelData.status
                            text: row.modelData.status || ""
                            font: root.Tokens.font.label.medium
                            color: Model.statusColour(Colours.palette, row.role)
                        }
                    }
                }
                Keys.onPressed: event => {
                    if ([Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space].includes(event.key)) {
                        event.accepted = true;
                        if (!event.isAutoRepeat && root.filtered[currentIndex])
                            root.select(root.filtered[currentIndex].value);
                    }
                }
            }
            StyledText {
                visible: !root.filtered.length
                text: "No matches"
            }
            SharedWidgetTextButton {
                visible: root.multiple
                caption: "Done"
                onClicked: menu.close()
            }
        }
    }
    function select(id) {
        if (multiple)
            toggled(id);
        else {
            chosen(id);
            menu.close();
        }
    }
}
