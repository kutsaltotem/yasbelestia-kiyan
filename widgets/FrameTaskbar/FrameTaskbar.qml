pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Yasb
import Yasb.Bar
import Yasb.Common
import Yasb.Themes
import "../FrameWelcome"

// A taskbar for the frame: the pinned apps and the open windows of all screens, on every
// workspace, one icon per app, loose on the bar. A dot toward the screen's edge marks an app with windows, and a
// longer one in the accent colour the app in front. Resting the pointer on an icon shows its windows, live, in the bar's shared panel (Popout.qml, via
// `popoutParts` in frame.qml); click one there to switch to it. Click an icon to switch to its window (again to
// minimize it), or to start a pinned app; middle-click starts another one; right-click shows the app's details
// (AppInfo.qml) in the panel instead.
// Off until it's turned on in the welcome guide's settings.
Item {
    id: taskbar

    required property BarBase bar
    readonly property Theme theme: bar.theme

    property bool ready: false
    Timer { interval: 1600; running: true; onTriggered: taskbar.ready = true }
    property bool on: ready && ThemeSettings.taskbar
    property int iconSize: vertical ? 16 : 22
    // Room for each icon, and between them, in pixels
    property int itemSize: vertical ? 26 : 32
    property int spacing: 8
    // Width of the window previews in the panel; their height follows each window's shape
    property int previewWidth: 280
    property int previewMaxHeight: 180
    // At most this many windows of one app in the panel
    property int maxPreviews: 4
    property list<string> ignoreProcesses: []
    property color activeColor: theme.colors.accent
    property color dotColor: theme.colors.textSecondary
    property color hoverColor: Qt.alpha(theme.colors.text, 0.1)
    property color textColor: theme.colors.text
    property color secondaryColor: theme.colors.textSecondary
    property font popupFont
    popupFont.family: theme.popup.font.family
    popupFont.pixelSize: 12
    property font iconFont
    iconFont.family: theme.popup.iconFont.family
    iconFont.pixelSize: 16
    property int animationDuration: 320

    readonly property bool vertical: bar?.vertical ?? true
    readonly property bool shown: on && apps.apps.length > 0
    // Each icon has its own panel
    readonly property var popoutParts: {
        if (taskbar.dragging) return []
        const parts = []
        for (let i = 0; i < list.children.length; i++) {
            if (list.children[i].popout)
                parts.push(list.children[i])
        }
        return parts
    }

    // An icon's URL ends with the revision it was made in; this loads the icon again once YASB has finished it, as a
    // newly pinned app's
    function iconUrl(url: string): string {
        return url ? url.replace(/\/\d+$/, "/" + apps.iconRevision) : ""
    }

    // Apps that set their own ID, such as Steam (no "!" in it, unlike Store apps), start through the Apps folder:
    // YASB opens such an ID as a file, which fails
    function launch(id: string) {
        const aumid = /^aumid:([^!|]+)$/.exec(id)
        if (!aumid)
            return apps.launch(id)
        starter.command = ["explorer.exe", "shell:AppsFolder\\" + aumid[1]]
        starter.run()
    }

    Process {
        id: starter
    }

    implicitWidth: !shown ? 0 : list.implicitWidth
    implicitHeight: !shown ? 0 : list.implicitHeight
    visible: shown

    TaskbarApps {
        id: apps

        screenName: "" // Share open windows across all monitors.
        // komorebi cloaks the windows of the other workspaces; they stay listed
        onlyVisible: false
        ignoreProcesses: taskbar.ignoreProcesses
    }

    // Shared presentation order only. Pins and window membership belong to TaskbarApps.
    readonly property DataFolder orderFolder: DataFolder {}
    readonly property string orderFile: orderFolder.file("group-order.json")
    property string lastSaved: ""
    property var ranks: []
    readonly property var ordered: {
        const groups = apps.apps
        if (!ranks.length) return groups
        const byKey = new Map(groups.map(a => [Qt.md5(a.id), a]))
        const result = []
        for (const key of ranks) {
            if (byKey.has(key)) {
                result.push(byKey.get(key))
                byKey.delete(key)
            }
        }
        return result.concat(Array.from(byKey.values()))
    }

    function readOrder() {
        if (!orderFile || dragging || !FileStore.exists(orderFile)) return
        const raw = FileStore.read(orderFile)
        if (!raw || raw === lastSaved) return
        try {
            const keys = JSON.parse(raw)
            if (Array.isArray(keys) && keys.every(k => typeof k === "string")) {
                lastSaved = raw
                ranks = keys
            }
        } catch (e) { /* retry if a write was in progress */ }
    }
    Component.onCompleted: readOrder()
    // Separate bar instances can be hosted in different QML engines.
    Timer {
        interval: 750
        running: taskbar.shown && !taskbar.dragging
        repeat: true
        onTriggered: taskbar.readOrder()
    }

    readonly property int pitch: itemSize + spacing
    property string movingId: ""
    property int origin: -1
    property real travel: 0
    readonly property bool dragging: movingId !== ""
    readonly property int destination: Math.max(0, Math.min(ordered.length - 1,
        origin + Math.round(travel / pitch)))
    function offset(i: int): real {
        if (!dragging) return 0
        if (i === origin) return travel
        if (i > origin && i <= destination) return -pitch
        if (i < origin && i >= destination) return pitch
        return 0
    }
    function startMove(x: real) {
        const i = Math.floor(x / pitch)
        if (i < 0 || i >= ordered.length || x - i * pitch >= itemSize) return
        origin = i
        travel = 0
        movingId = ordered[i].id
        if (bar.popout) bar.popout.hoveredWidget = null
    }
    function finishMove(commit: bool) {
        if (!dragging) return
        const keys = ordered.map(a => Qt.md5(a.id))
        const from = origin, to = destination
        const valid = ordered[from]?.id === movingId
        movingId = ""
        origin = -1
        travel = 0
        if (!commit || !valid || from === to || !orderFile) return
        keys.splice(to, 0, keys.splice(from, 1)[0])
        const raw = JSON.stringify(keys)
        FileStore.write(orderFile, raw)
        if (FileStore.read(orderFile) === raw) {
            lastSaved = raw
            ranks = keys
        } else console.warn("FrameTaskbar: could not save group order")
    }

    Flow {
        id: list

        anchors.centerIn: parent
        flow: taskbar.vertical ? Flow.TopToBottom : Flow.LeftToRight
        spacing: taskbar.spacing

        DragHandler {
            id: reorder
            target: null
            enabled: !taskbar.vertical && taskbar.ordered.length > 1
            acceptedButtons: Qt.LeftButton
            yAxis.enabled: false
            property real initialX: 0
            onGrabChanged: (transition, point) => {
                if (transition === PointerDevice.GrabExclusive) {
                    initialX = centroid.pressPosition.x
                    taskbar.startMove(initialX)
                    taskbar.travel = point.position.x - initialX
                } else if (transition === PointerDevice.UngrabExclusive) {
                    taskbar.travel = point.position.x - initialX
                    taskbar.finishMove(point.position.y >= -10 && point.position.y <= list.height + 10)
                } else if (transition === PointerDevice.CancelGrabExclusive) {
                    taskbar.finishMove(false)
                }
            }
            onCentroidChanged: if (active && taskbar.dragging)
                taskbar.travel = centroid.position.x - initialX
        }

        Repeater {
            model: taskbar.shown ? taskbar.ordered : []

            delegate: AbstractButton {
                id: button

                required property var modelData
                required property int index
                readonly property bool moving: taskbar.dragging && index === taskbar.origin
                z: moving ? 2 : 0
                opacity: moving ? 0.85 : 1
                transform: Translate {
                    x: taskbar.offset(button.index)
                    Behavior on x {
                        enabled: taskbar.dragging && !button.moving
                        NumberAnimation { duration: 110; easing.type: Easing.OutCubic }
                    }
                }
                readonly property var windows: modelData.windows
                readonly property bool active: windows.some(window => window.active)
                readonly property bool flashing: windows.some(window => window.flashing)
                readonly property string name: modelData.name || windows[0]?.title || ""

                // A right-click turns the panel to the app's details
                property bool info: false
                property Component popout: Component {
                    ColumnLayout {
                        // The button can go first, when its app closed
                        Component.onDestruction: if (button) button.info = false

                        // Loaded only on a right-click, as it asks Windows for the app's processes
                        Loader {
                            active: button.info
                            visible: active
                            sourceComponent: AppInfo {
                                service: apps
                                pinnable: true
                                app: button.modelData
                                panelWidth: taskbar.previewWidth
                                textColor: taskbar.textColor
                                secondaryColor: taskbar.secondaryColor
                                fontFamily: taskbar.popupFont.family
                                iconFamily: taskbar.iconFont.family
                            }
                        }

                        ColumnLayout {
                            visible: !button.info
                            spacing: 10

                            // Only for a pinned app without windows; each window has its own title below
                            RowLayout {
                                visible: button.windows.length === 0
                                spacing: 10

                                Image {
                                    Layout.preferredWidth: 24
                                    Layout.preferredHeight: 24
                                    // The button can go first, when the app closes
                                    source: taskbar.iconUrl(button?.modelData?.icon ?? "")
                                    sourceSize: Qt.size(24, 24)
                                    smooth: true
                                }
                                Text {
                                    Layout.maximumWidth: taskbar.previewWidth - 34
                                    text: button.name
                                    elide: Text.ElideRight
                                    color: taskbar.textColor
                                    font.family: taskbar.popupFont.family
                                    font.pixelSize: 14
                                    font.weight: 600
                                }
                            }

                            Text {
                                visible: button.windows.length === 0
                                text: qsTr("Pinned · click to start")
                                color: taskbar.secondaryColor
                                font: taskbar.popupFont
                            }

                            Repeater {
                                model: button.windows.slice(0, taskbar.maxPreviews)

                                delegate: ColumnLayout {
                                    id: entry

                                    required property var modelData

                                    spacing: 6

                                    RowLayout {
                                        Layout.preferredWidth: taskbar.previewWidth
                                        spacing: 8

                                        Image {
                                            Layout.preferredWidth: 16
                                            Layout.preferredHeight: 16
                                            source: taskbar.iconUrl(entry.modelData.icon || button.modelData.icon)
                                            sourceSize: Qt.size(16, 16)
                                            smooth: true
                                        }
                                        Text {
                                            Layout.fillWidth: true
                                            text: entry.modelData.title
                                            elide: Text.ElideRight
                                            color: entry.modelData.active ? taskbar.textColor : taskbar.secondaryColor
                                            font.family: taskbar.popupFont.family
                                            font.pixelSize: 12
                                            font.weight: entry.modelData.active ? 600 : 400
                                        }
                                        // Closes the window, as its own close button does
                                        Rectangle {
                                            implicitWidth: 22
                                            implicitHeight: 22
                                            radius: 11
                                            color: Qt.alpha(taskbar.textColor, closeHover.hovered ? 0.18 : 0.08)
                                            Accessible.role: Accessible.Button
                                            Accessible.name: qsTr("Close %1").arg(entry.modelData.title)

                                            Text {
                                                anchors.centerIn: parent
                                                text: "close"
                                                color: closeHover.hovered ? taskbar.textColor : taskbar.secondaryColor
                                                font.family: taskbar.iconFont.family
                                                font.pixelSize: taskbar.iconFont.pixelSize
                                            }
                                            HoverHandler {
                                                id: closeHover
                                                cursorShape: Qt.PointingHandCursor
                                            }
                                            TapHandler {
                                                onTapped: apps.close(entry.modelData.hwnd)
                                            }
                                        }
                                    }
                                    WindowThumbnail {
                                        readonly property real aspect: sourceWidth > 0 && sourceHeight > 0 ? sourceWidth / sourceHeight : 16 / 9

                                        Layout.preferredWidth: Math.min(taskbar.previewWidth, taskbar.previewMaxHeight * aspect)
                                        Layout.preferredHeight: Layout.preferredWidth / aspect
                                        Layout.alignment: Qt.AlignHCenter
                                        // A minimized window has nothing to show
                                        hwnd: entry.modelData.minimized ? 0 : entry.modelData.hwnd
                                        visible: !entry.modelData.minimized

                                        HoverHandler {
                                            cursorShape: Qt.PointingHandCursor
                                        }
                                        TapHandler {
                                            onTapped: apps.focus(entry.modelData.hwnd)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                implicitWidth: taskbar.itemSize
                implicitHeight: taskbar.itemSize
                hoverEnabled: true
                Accessible.name: name
                // Handlers rather than onClicked, which a right-click also sends
                TapHandler {
                    id: leftTap

                    acceptedButtons: Qt.LeftButton
                    onTapped: {
                        if (button.windows.length === 0)
                            taskbar.launch(button.modelData.id)
                        else
                            // The one in front, or else the last one opened
                            apps.activate((button.windows.find(window => window.active) ?? button.windows[button.windows.length - 1]).hwnd)
                    }
                }
                TapHandler {
                    acceptedButtons: Qt.MiddleButton
                    onTapped: taskbar.launch(button.modelData.id)
                }
                TapHandler {
                    acceptedButtons: Qt.RightButton
                    onTapped: button.info = !button.info
                }
                HoverHandler {
                    cursorShape: Qt.PointingHandCursor
                }

                background: Rectangle {
                    radius: 8
                    color: button.flashing ? Qt.alpha(taskbar.activeColor, 0.35)
                        : button.hovered ? taskbar.hoverColor : "transparent"
                    scale: leftTap.pressed ? 0.85 : 1

                    Behavior on color {
                        enabled: taskbar.animationDuration > 0
                        ColorAnimation { duration: taskbar.animationDuration * 0.6; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.2, 0, 0, 1, 1, 1] }
                    }
                    Behavior on scale {
                        NumberAnimation { duration: 140; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.2, 0, 0, 1, 1, 1] }
                    }
                }

                contentItem: Item {
                    Image {
                        anchors.centerIn: parent
                        width: taskbar.iconSize
                        height: taskbar.iconSize
                        sourceSize: Qt.size(taskbar.iconSize, taskbar.iconSize)
                        source: taskbar.iconUrl(button.modelData.icon)
                        smooth: true
                        asynchronous: true
                        scale: leftTap.pressed ? 0.85 : 1

                        Behavior on scale {
                            NumberAnimation { duration: 140; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.2, 0, 0, 1, 1, 1] }
                        }
                    }

                    // Toward the screen's edge: left of the icon on a left bar, above it on a top one
                    Rectangle {
                        readonly property string edge: taskbar.bar?.edge ?? "left"
                        readonly property int length: button.active ? 12 : 4

                        width: taskbar.vertical ? 4 : length
                        height: taskbar.vertical ? length : 4
                        radius: 2
                        x: edge === "left" ? -7 : edge === "right" ? parent.width + 3 : (parent.width - width) / 2
                        y: edge === "top" ? -7 : edge === "bottom" ? parent.height + 3 : (parent.height - height) / 2
                        color: button.active ? taskbar.activeColor : taskbar.dotColor
                        opacity: button.windows.length > 0 ? 1 : 0

                        Behavior on width {
                            NumberAnimation { duration: 200; easing.type: Easing.OutCubic }
                        }
                        Behavior on height {
                            NumberAnimation { duration: 200; easing.type: Easing.OutCubic }
                        }
                        Behavior on opacity {
                            NumberAnimation { duration: 160 }
                        }
                    }
                }
            }
        }
    }
}
