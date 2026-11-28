import QtQuick

SharedWidgetDropdown {
    id: root
    selectorKey: "folder"
    options: controller.folderRows
    totalCount: (controller.service.folders || []).length
    selectedId: controller.folderId
    label: controller.folder ? controller.folder.label || controller.folder.path : "Choose folder"
    help: "Select a configured folder, including local-only folders"
    onChosen: id => controller.folderId = id
    headerAccessory: Component {
        SharedWidgetTextButton {
            objectName: "folder-view-options"
            style: root.style
            text: root.controller.viewOptionsOpen ? "Hide filters" : "Filter and sort"
            selected: root.controller.viewOptionsOpen || root.controller.groups.length !== 5 || root.controller.sort !== "name"
            help: "Filter folder states and change sorting"
            onClicked: root.controller.viewOptionsOpen = !root.controller.viewOptionsOpen
        }
    }
    optionsContent: Component { BodyTabFoldersViewOptions { style: root.style; controller: root.controller } }
}
