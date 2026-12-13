pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Shapes
import Yasb.Common
import Yasb
import Yasb.Bar
import Yasb.Themes
import "../FrameWelcome"

// Caelestia's launcher: Quick Launch's search, with app icons, in a panel that grows up out of a bottom bar. A click
// on the middle of the bar or Alt+Space opens it (a hover too, when set). Type to search: apps, / files, = maths,
// > system commands, ? the web, and : the theme's own actions (colour scheme, dark or light). Arrows pick a result,
// Enter runs it, Escape closes.
Item {
    id: launcher

    required property BarBase bar
    readonly property Theme theme: bar.theme

    // Every screen's bar has it; the hotkey opens the one under the pointer. Set "" to open it only by clicking
    // Set in the welcome guide's settings
    property string hotkey: ThemeSettings.launcherHotkey
    // Length of the stretch in the middle of the bar that opens it, in pixels; whether resting there opens it too
    property int zoneLength: bar.vertical ? 300 : 34
    property bool openOnHover: ThemeSettings.launcherOnHover
    property int iconSize: 28
    // The theme's actions after ":", run through matugen/apply.ps1
    property string themeScript: decodeURIComponent(Qt.resolvedUrl("../../matugen/apply.ps1").toString().replace("file:///", ""))
    readonly property var schemes: [
        { id: "scheme-smart", name: "Smart" }, { id: "scheme-tonal-spot", name: "Tonal" },
        { id: "scheme-vibrant", name: "Vibrant" }, { id: "scheme-expressive", name: "Expressive" },
        { id: "scheme-fidelity", name: "Fidelity" }, { id: "scheme-monochrome", name: "Mono" }
    ]
    readonly property bool actionMode: field.text.startsWith(":")
    property int panelWidth: 480
    property int rowHeight: 40
    // Results shown before the list scrolls
    property int visibleRows: 8
    property int maxResults: 50
    // Each search provider as Quick Launch names it: on or off, its prefix ("*" for none), its order, its options.
    // Quick Launch turns on any provider left out, so every one is listed.
    property var providers: ({
        apps: { enabled: true, prefix: "*", priority: 0, show_recent: true, max_recent: 10, show_description: true },
        file_search: { enabled: true, prefix: "/", priority: 0, backend: "disk", show_path: true, show_preview: false },
        calculator: { enabled: true, prefix: "=", priority: 0 },
        system_commands: { enabled: true, prefix: ">", priority: 0 },
        web_search: { enabled: true, prefix: "?", priority: 0, engine: "google", custom_engines: [], remove_engines: [] },
        bookmarks: { enabled: false },
        clipboard_history: { enabled: false },
        color: { enabled: false },
        binance: { enabled: false },
        currency: { enabled: false },
        dev_tools: { enabled: false },
        emoji: { enabled: false },
        hacker_news: { enabled: false },
        ip_info: { enabled: false },
        kill_process: { enabled: false },
        port_viewer: { enabled: false },
        settings: { enabled: false },
        snippets: { enabled: false },
        ssh: { enabled: false },
        unit_converter: { enabled: false },
        window_switcher: { enabled: false },
        windows_terminal: { enabled: false },
        world_clock: { enabled: false },
        vscode: { enabled: false },
        github_notifications: { enabled: false },
        wsl: { enabled: false }
    })
    property string placeholder: qsTr("Search apps · / files · = maths · : theme")
    // The curves where the panel meets the bar, its top corners and the space around its contents
    property real fillet: 18
    property real cornerRadius: 24
    property real padding: 16
    property int spatialDuration: 450
    property list<real> spatialCurve: [0.38, 1.21, 0.22, 1, 1, 1]
    property int fadeDuration: 220
    property color panelColor: theme.colors.background
    property color textColor: theme.colors.text
    property color secondaryColor: theme.colors.textSecondary
    property color placeholderColor: theme.colors.textTertiary
    property color selectedColor: theme.colors.control
    property color hoverColor: theme.colors.hover
    property color dividerColor: theme.colors.divider
    property color accentColor: theme.colors.accent
    property font iconFont
    iconFont.family: theme.popup.iconFont.family
    property font queryFont
    queryFont.family: theme.popup.font.family
    queryFont.pixelSize: 22
    property font resultFont
    resultFont.family: theme.popup.font.family
    resultFont.pixelSize: 14
    property font descriptionFont
    descriptionFont.family: theme.popup.font.family
    descriptionFont.pixelSize: 11

    Text {
        anchors.centerIn: parent
        visible: !launcher.bar.vertical
        font.family: launcher.theme.bar.iconFont.family
        font.pixelSize: 23
        color: launcher.theme.colors.accent
        text: "apps"
    }
    implicitWidth: bar.vertical ? bar.width : zoneLength
    implicitHeight: bar.vertical ? zoneLength : bar.height

    HoverHandler {
        cursorShape: Qt.PointingHandCursor
        onHoveredChanged: {
            if (hovered && launcher.openOnHover && !panel.visible)
                launcher.open()
        }
    }

    TapHandler {
        onTapped: launcher.toggle()
    }

    Process {
        id: applyTheme

        onFailed: console.warn("Changing the scheme failed:", error)
    }

    // The theme's actions matching what follows ":", as rows like Quick Launch's
    ListModel {
        id: actions
    }

    function listActions() {
        const query = field.text.slice(1).trim().toLowerCase()
        const all = ThemeSettings.schemes.map(s => ({ title: qsTr("%1 scheme").arg(s.name),
                description: s.id === ThemeSettings.scheme ? qsTr("Current colour scheme") : qsTr("Colours from the wallpaper"),
                iconText: "palette", scheme: s.id, mode: ThemeSettings.schemeMode }))
            .concat([
                { title: qsTr("Dark mode"), description: ThemeSettings.schemeMode === "dark" ? qsTr("Current mode") : "",
                    iconText: "dark_mode", scheme: ThemeSettings.scheme, mode: "dark" },
                { title: qsTr("Light mode"), description: ThemeSettings.schemeMode === "light" ? qsTr("Current mode") : "",
                    iconText: "light_mode", scheme: ThemeSettings.scheme, mode: "light" }
            ])
        actions.clear()
        for (const action of all.filter(a => a.title.toLowerCase().includes(query)))
            actions.append({ title: action.title, description: action.description, icon: "", iconText: action.iconText,
                separator: false, loading: false, path: "", scheme: action.scheme, mode: action.mode })
    }

    function run(index: int) {
        if (!actionMode) {
            search.execute(index)
            return
        }
        const action = actions.get(index)
        if (!action)
            return
        ThemeSettings.set("scheme", action.scheme)
        ThemeSettings.set("schemeMode", action.mode)
        applyTheme.command = ["powershell.exe", "-NoProfile", "-NonInteractive", "-ExecutionPolicy", "Bypass",
            "-File", themeScript, "-Scheme", action.scheme, "-Mode", action.mode]
        applyTheme.run()
        close()
    }

    function toggle() {
        if (panel.visible && !exit.running)
            close()
        else
            open()
    }

    function open() {
        exit.stop()
        panel.framesUntilHidden = 0
        field.text = ""
        search.search("")
        list.currentIndex = 0
        panel.place()
        panel.show()
        panel.raise()
        search.activate(panel)
        field.forceActiveFocus()
        enter.restart()
    }

    function close() {
        if (!panel.visible || exit.running)
            return
        enter.stop()
        exit.restart()
    }

    function select(step: int) {
        let row = list.currentIndex
        for (let i = 0; i < list.count; i++) {
            row = Math.max(0, Math.min(list.count - 1, row + step))
            if (!(list.itemAtIndex(row) as ResultRow)?.separator)
                break
        }
        list.currentIndex = row
    }

    component ResultRow: Rectangle {
        id: row

        required property int index
        required property string title
        required property string description
        required property string icon
        required property string iconText
        required property bool separator
        required property bool loading

        width: ListView.view.width
        height: separator ? 14 : launcher.rowHeight
        // The selected result is a pill in a raised surface with a short accent bar, as in Caelestia
        radius: height / 2
        color: !separator && ListView.isCurrentItem ? launcher.selectedColor
            : rowHover.hovered && !separator ? launcher.hoverColor : "transparent"

        Behavior on color {
            ColorAnimation { duration: 120 }
        }

        Rectangle {
            visible: !row.separator && row.ListView.isCurrentItem
            anchors.left: parent.left
            anchors.leftMargin: 6
            anchors.verticalCenter: parent.verticalCenter
            width: 4
            height: parent.height * 0.45
            radius: 2
            color: launcher.accentColor
        }

        // The app's icon, or a glyph: an emoji from Quick Launch, a Material Symbols name for the theme's actions
        Item {
            id: iconBox

            visible: !row.separator && (row.icon !== "" || row.iconText !== "")
            anchors.left: parent.left
            anchors.leftMargin: 16
            anchors.verticalCenter: parent.verticalCenter
            width: launcher.iconSize
            height: launcher.iconSize

            Image {
                anchors.fill: parent
                visible: row.icon !== ""
                source: row.icon
                sourceSize: Qt.size(launcher.iconSize * 2, launcher.iconSize * 2)
                fillMode: Image.PreserveAspectFit
                asynchronous: true
            }

            Text {
                anchors.centerIn: parent
                visible: row.icon === ""
                text: row.iconText
                color: launcher.accentColor
                font.family: launcher.actionMode ? launcher.iconFont.family : launcher.resultFont.family
                font.pixelSize: launcher.iconSize * 0.75
            }
        }

        Rectangle {
            visible: row.separator
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            height: 1
            color: launcher.dividerColor
        }

        Column {
            visible: !row.separator
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: iconBox.visible ? iconBox.right : parent.left
            anchors.right: parent.right
            anchors.leftMargin: iconBox.visible ? 12 : 18
            anchors.rightMargin: 16

            Text {
                width: parent.width
                text: row.loading ? qsTr("Searching…") : row.title
                elide: Text.ElideRight
                color: launcher.textColor
                font.family: launcher.resultFont.family
                font.pixelSize: launcher.resultFont.pixelSize
            }

            Text {
                width: parent.width
                visible: text !== "" && !row.loading
                text: row.description
                elide: Text.ElideMiddle
                color: launcher.secondaryColor
                font.family: launcher.descriptionFont.family
                font.pixelSize: launcher.descriptionFont.pixelSize
            }
        }

        HoverHandler {
            id: rowHover
        }

        TapHandler {
            enabled: !row.separator
            onTapped: {
                row.ListView.view.currentIndex = row.index
                launcher.run(row.index)
            }
        }
    }

    Hotkey {
        keys: launcher.hotkey
        screen: "cursor"
        onActivated: launcher.toggle()
    }

    QuickLaunchSearch {
        id: search

        maxResults: launcher.maxResults
        providers: launcher.providers
        onCloseRequested: launcher.close()
        onQueryRequested: text => {
            field.text = text
            search.search(text)
        }
    }

    PopupWindow {
        id: panel

        property real reveal: 0
        property real contentsShown: 0
        property int framesUntilHidden: 0
        // From the number of results, since a list with no height creates no rows to measure
        readonly property real listHeight: Math.min(list.count, launcher.visibleRows) * launcher.rowHeight
        readonly property real targetDepth: field.height + (list.count > 0 ? listHeight + 12 : 0) + 2 * launcher.padding
        property real depth: targetDepth
        readonly property real shownDepth: Math.max(0, depth * reveal)
        readonly property real start: launcher.fillet
        readonly property real length: launcher.panelWidth

        Behavior on depth {
            enabled: panel.visible
            NumberAnimation { duration: launcher.spatialDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: launcher.spatialCurve }
        }

        // Centered on the screen, standing on the bar, tall enough for the deepest panel and its overshoot
        function place() {
            const origin = launcher.bar.mapToGlobal(0, 0)
            width = launcher.panelWidth + 2 * launcher.fillet
            height = Math.ceil((launcher.visibleRows * launcher.rowHeight + field.height + 12 + 2 * launcher.padding) * 1.15)
            x = Math.round(origin.x + (launcher.bar.width - width) / 2)
            y = Math.round(origin.y) - height + 1
        }

        function point(along: real, across: real): string {
            return `${along} ${height - across}`
        }

        function arc(radius: real, sweep: int, along: real, across: real): string {
            return `A ${radius} ${radius} 0 0 ${sweep} ${point(along, across)}`
        }

        // The panel with a curve into the bar at each end; a shallow panel is a rounded mound rising out of the bar
        function outline(): string {
            const d = shownDepth, s = start, l = length
            if (d <= 0 || l <= 0)
                return ""
            const f = launcher.fillet
            const c = Math.min(launcher.cornerRadius, l / 2)
            const reach = f + c
            const run = d >= reach ? reach : Math.sqrt(reach * reach - (reach - d) * (reach - d))
            const meetAlong = run * f / reach
            const meetAcross = f + (d - c - f) * f / reach
            const first = s + c, last = s + l - c
            const path = [`M ${point(first - run, 0)}`]
            if (d >= reach)
                path.push(arc(f, 0, s, f), `L ${point(s, d - c)}`)
            else
                path.push(arc(f, 0, first - run + meetAlong, meetAcross))
            path.push(arc(c, 1, first, d), `L ${point(last, d)}`)
            if (d >= reach)
                path.push(arc(c, 1, s + l, d - c), `L ${point(s + l, f)}`)
            else
                path.push(arc(c, 1, last + run - meetAlong, meetAcross))
            path.push(arc(f, 0, last + run, 0), "Z")
            return path.join(" ")
        }

        function finishHiding() {
            hide()
            reveal = 0
            contentsShown = 0
            search.deactivate()
        }

        onActiveChanged: {
            if (!active && visible)
                launcher.close()
        }
        onAfterAnimating: {
            if (framesUntilHidden === 0)
                return
            if (--framesUntilHidden === 0)
                finishHiding()
            else
                update()
        }

        transientParent: null
        flags: Qt.Tool | Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint | Qt.NoDropShadowWindowHint
        color: "transparent"
        title: "Frame Launcher"

        ParallelAnimation {
            id: enter

            NumberAnimation { target: panel; property: "reveal"; to: 1; duration: launcher.spatialDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: launcher.spatialCurve }
            NumberAnimation { target: panel; property: "contentsShown"; to: 1; duration: launcher.fadeDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.2, 0, 0, 1, 1, 1] }
        }

        ParallelAnimation {
            id: exit

            NumberAnimation { target: panel; property: "reveal"; to: 0; duration: launcher.spatialDuration * 0.7; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.3, 0, 0.8, 0.15, 1, 1] }
            NumberAnimation { target: panel; property: "contentsShown"; to: 0; duration: launcher.fadeDuration * 0.7; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.3, 0, 0.8, 0.15, 1, 1] }
            onFinished: {
                panel.framesUntilHidden = 2
                panel.update()
            }
        }

        // A press beside the panel closes it
        MouseArea {
            anchors.fill: parent
            onPressed: mouse => {
                if (!body.contains(mapToItem(body, mouse.x, mouse.y)))
                    launcher.close()
            }
        }

        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                fillColor: launcher.panelColor
                strokeWidth: -1

                PathSvg {
                    path: panel.outline()
                }
            }
        }

        // The panel's body; the contents sit at its top, so they rise out of the bar with it
        Item {
            id: body

            x: panel.start
            y: panel.height - height
            width: panel.length
            height: panel.shownDepth
            clip: true

            Column {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: launcher.padding
                spacing: 12
                opacity: panel.contentsShown

                TextField {
                    id: field

                    width: parent.width
                    placeholderText: launcher.placeholder
                    placeholderTextColor: launcher.placeholderColor
                    color: launcher.textColor
                    font: launcher.queryFont
                    leftPadding: 44
                    background: Item {
                        Text {
                            anchors.left: parent.left
                            anchors.leftMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            text: launcher.actionMode ? "palette" : "search"
                            color: launcher.accentColor
                            font.family: launcher.iconFont.family
                            font.pixelSize: 24
                        }
                    }
                    // The text itself: actionMode's binding may not have caught up yet
                    onTextEdited: {
                        if (text.startsWith(":"))
                            launcher.listActions()
                        else
                            search.search(text)
                        list.currentIndex = 0
                    }
                    Keys.onPressed: event => {
                        if (event.key === Qt.Key_Down || event.key === Qt.Key_Up)
                            launcher.select(event.key === Qt.Key_Down ? 1 : -1)
                        else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter)
                            launcher.run(list.currentIndex)
                        else if (event.key === Qt.Key_Escape)
                            launcher.close()
                        else
                            return
                        event.accepted = true
                    }
                }

                ListView {
                    id: list

                    width: parent.width
                    height: panel.listHeight
                    visible: count > 0
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    model: launcher.actionMode ? actions : search.results
                    delegate: ResultRow {}
                    // Shows while the list scrolls or the pointer is on it
                    ScrollBar.vertical: ScrollBar {}
                }
            }
        }
    }
}
