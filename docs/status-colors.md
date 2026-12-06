# Status colors

Read this before choosing a color for a Syncshell state in any adapter:
Omarchy, Dux Shell (DMS), Caelestia, Illogical Impulse, Noctalia, Waybar,
the TUI or the Web UI.

The Omarchy plugin defines what each state means. Every other adapter keeps
those meanings and only takes the color values from its own shell theme.
Do not reinterpret a state through a shell's own conventions; for example,
syncing stays a warning color even where the shell uses its accent for
progress.

## Semantic roles

Omarchy resolves yellow, green and cyan from the active theme with
`omarchy-theme-color --all` (`hosts/omarchy/models/ThemePaletteModel.js`
holds the fallbacks). Red is the bar's `urgent` color and muted is Omarchy's
`Color.muted`.

| Role    | Omarchy color      | Meaning                                   |
| ------- | ------------------ | ----------------------------------------- |
| success | theme green        | healthy, up to date, connected, completed |
| warning | theme yellow       | in motion or stopped: syncing, paused     |
| error   | `Color.urgent` red | failed, destructive, removing             |
| info    | theme cyan         | synchronization activity                  |
| muted   | `Color.muted`      | unknown, disconnected, secondary text     |

## States

The Omarchy source of each rule is named in the last column, relative to
`hosts/omarchy/`.

| Surface             | State or element                       | Role                      | Omarchy source                             |
| ------------------- | -------------------------------------- | ------------------------- | ------------------------------------------ |
| Folder card, list   | SYNCED, LINKED                         | success                   | `OmarchyPanel.qml` `folderStateColor`      |
| Folder card, list   | SYNCING, SCANNING, SCAN+SYNC, UNLINKED | warning                   | `OmarchyPanel.qml` `folderStateColor`      |
| Folder card, list   | ERROR                                  | error                     | `OmarchyPanel.qml` `folderStateColor`      |
| Folder card, list   | UNKNOWN                                | muted                     | `OmarchyPanel.qml` `folderStateColor`      |
| Device card, list   | CONNECTED                              | success                   | `ui/BodyTabDevices.qml` `deviceStateColor` |
| Device card, list   | PAUSED                                 | warning                   | `ui/BodyTabDevices.qml` `deviceStateColor` |
| Device card, list   | DISCONNECTED                           | muted                     | `ui/BodyTabDevices.qml` `deviceStateColor` |
| Activity line       | syncing                                | info                      | `ui/BodyTabFoldersCardActivity.qml`        |
| Activity line       | removing                               | error                     | `ui/BodyTabFoldersCardActivity.qml`        |
| Activity line       | upload                                 | success                   | `ui/BodyTabFoldersCardActivity.qml`        |
| More, status word   | clean / errors / unavailable           | success / error / muted   | `ui/BodyMore.qml`                          |
| More, installation  | existing / incomplete / missing        | success / error / warning | `ui/BodyMore.qml`                          |
| Header notice       | completed action                       | success                   | `ui/Header.qml`                            |
| Hints               | unconfirmed shares, no nearby device   | warning                   | sharing and device forms                   |
| Destructive actions | remove, forget, confirm Yes            | error                     | `ui/SharedDialogConfirm.qml`               |

## Adapter tokens

Each adapter maps the roles to its shell's theme tokens. Record a token here
when an adapter adopts it; mark a role "open" until the adapter decides.

### Dux Shell (DMS)

`hosts/dux-shell/models/PanelModel.js` (`folderStateRole`,
`deviceStateRole`, `activityRole`) returns the `Theme` property names below.
DMS defines `success`, `warning` and `info` as fixed Material colors under
the wallpaper theme; custom and stock themes can override them.

| Role    | Token                    |
| ------- | ------------------------ |
| success | `Theme.success`          |
| warning | `Theme.warning`          |
| error   | `Theme.error`            |
| info    | `Theme.info`             |
| muted   | `Theme.onSurfaceVariant` |

### Caelestia

`hosts/caelestia/models/PanelModel.js` (`folderStateRole`, `deviceStateRole`,
`activityRole`, `statusColour`) maps the roles below. Caelestia's palette has
`m3success` and `m3error` but no warning or info role, its terminal colors
follow the wallpaper rather than ANSI hues, and its success and error tones
come out pale on most schemes. All four signals therefore use fixed Material
hues that read the same on every wallpaper; the filled destructive button keeps
the scheme's `m3error` and `m3onError` pair for label contrast.

| Role    | Token                                |
| ------- | ------------------------------------ |
| success | `#4caf50` (fixed)                    |
| warning | `#ff9800` (fixed)                    |
| error   | `#f44336` (fixed)                    |
| info    | `#2196f3` (fixed)                    |
| muted   | `Colours.palette.m3onSurfaceVariant` |

### Illogical Impulse

`Appearance.m3colors` offers `m3success` and the `colError` family; its
`term*` colors follow the wallpaper.

| Role    | Token                           |
| ------- | ------------------------------- |
| success | `Appearance.m3colors.m3success` |
| warning | `#ff9800` (fixed)               |
| error   | `Appearance.colors.colError`    |
| info    | `#2196f3` (fixed)               |
| muted   | `Appearance.colors.colSubtext`  |

The ii family has no warning or info role, so those two use the fixed
Material hues Caelestia uses. Waffle takes `Looks.colors.warning` and
`Looks.colors.link`.

### Noctalia

The pinned v5 API exposes no dedicated success, warning or information roles,
and its accents differ per theme.
`hosts/noctalia/controllers/ThemePaletteController.luau` gives each meaning the
accent nearest Omarchy's hue, for the native panel and the Web UI palette:

| Role    | Native token                                  |
| ------- | --------------------------------------------- |
| warning | accent nearest yellow                         |
| success | remaining accent nearest green                |
| info    | last accent                                   |
| error   | `error`                                       |
| muted   | `on_surface_variant`                          |

Accents are `primary`, `secondary` and `tertiary`. Without three saturated
accents the mapping stays tertiary, secondary, primary for success, warning,
info. Folder and device state meanings follow Omarchy through `PanelModel.luau`.
State text remains visible alongside color. A theme without a yellow accent
still shows its nearest accent, so exact hues are not guaranteed.

### Waybar, TUI and Web UI

- Waybar: states are CSS classes; the user's stylesheet colors them.
- TUI: ANSI success, warning and danger roles and cyan/teal for information
  (`syncshell-tui`).
- Web UI: the adapter's themed profile receives `success`, `warning`,
  `danger` and `info` from the host palette.
