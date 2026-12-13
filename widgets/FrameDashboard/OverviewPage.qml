pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import QtQuick.Shapes
import Yasb.Common
import Yasb
import Yasb.Bar
import Yasb.Themes
import "../../layouts"
import "../FrameWelcome"

// The dashboard's first tab: weather over the time, you over the calendar, Claude over the CPU, memory and GPU,
// and what's playing
RowLayout {
    id: page

    // FrameDashboard, which holds the settings and services this page reads
    required property var dashboard
    readonly property var forecast: dashboard.services.forecast
    readonly property var power: dashboard.services.power

    // Resolve User at runtime so older YASB builds can still load this page.
    property var profile: null
    Component.onCompleted: {
        if (power && "userName" in power)
            return
        try {
            profile = Qt.createQmlObject("import Yasb; User {}", page, "OverviewUser")
        } catch (error) {
            console.warn("Overview: User service unavailable, using legacy profile")
        }
    }
    readonly property string profileName: String(profile?.name || power?.userName || "").trim() || qsTr("User")
    readonly property url profilePicture: profile?.picture || power?.avatar || ""
    readonly property var player: dashboard.services.player
    readonly property var claudeUsage: dashboard.services.claudeUsage
    readonly property var monitors: dashboard.services.monitors

    component Card: Rectangle {
        color: page.dashboard.cardColor
        radius: page.dashboard.cardRadius
    }

    component Label: Text {
        color: page.dashboard.textColor
        font.family: page.dashboard.font.family
        font.pixelSize: page.dashboard.font.pixelSize
        textFormat: Text.PlainText
        elide: Text.ElideRight
    }

    // A rounded track filled from the bottom, with its name under it
    component Meter: ColumnLayout {
        id: meter

        required property string name
        // 0 to 100
        required property real value

        spacing: 8

        Rectangle {
            Layout.alignment: Qt.AlignHCenter
            Layout.fillHeight: true
            implicitWidth: 12
            radius: width / 2
            color: page.dashboard.trackColor

            Rectangle {
                anchors.bottom: parent.bottom
                width: parent.width
                height: Math.max(width, parent.height * Math.min(100, meter.value) / 100)
                radius: width / 2
                color: page.dashboard.accentColor

                Behavior on height {
                    NumberAnimation { duration: 400; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.2, 0, 0, 1, 1, 1] }
                }
            }
        }

        Label {
            Layout.alignment: Qt.AlignHCenter
            text: meter.name
            color: page.dashboard.secondaryColor
            font.pixelSize: 11
            font.weight: 600
        }
    }

    component Control: Text {
        id: control

        signal clicked

        color: enabled ? page.dashboard.textColor : page.dashboard.tertiaryColor
        font.family: page.dashboard.iconFont.family
        font.pixelSize: 18
        padding: 4

        HoverHandler {
            cursorShape: Qt.PointingHandCursor
        }

        TapHandler {
            onTapped: control.clicked()
        }
    }

    spacing: dashboard.spacing

    // Three columns, so the cards line up: weather over the time, you over the calendar, Claude over
    // the CPU, memory and GPU
    GridLayout {
        Layout.fillHeight: true
        columns: 3
        rowSpacing: dashboard.spacing
        columnSpacing: dashboard.spacing

        // Weather
        Card {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredWidth: dashboard.sideColumn
            implicitHeight: weatherRow.implicitHeight + 32

            RowLayout {
                id: weatherRow

                anchors.centerIn: parent
                spacing: 14

                Image {
                    Layout.preferredWidth: 56
                    Layout.preferredHeight: 56
                    source: dashboard.picture(forecast.condition)
                    sourceSize: Qt.size(56, 56)
                }

                ColumnLayout {
                    spacing: 0

                    Label {
                        text: forecast.ready ? forecast.values.temp : "--"
                        font.pixelSize: 28
                        font.weight: 600
                    }

                    Label {
                        Layout.maximumWidth: 130
                        text: forecast.ready ? forecast.values.condition_text : qsTr("No weather")
                        color: dashboard.secondaryColor
                    }
                }
            }
        }

        // You: your picture filling the card's height, then your name, Windows, the window manager and uptime
        Card {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredWidth: dashboard.middleColumn
            implicitWidth: userRow.implicitWidth + 28
            implicitHeight: 112

            RowLayout {
                id: userRow

                anchors.fill: parent
                anchors.margins: 14
                spacing: 16

                Item {
                    Layout.preferredWidth: 84
                    Layout.preferredHeight: 84
                    Layout.alignment: Qt.AlignVCenter

                    Rectangle {
                        anchors.fill: parent
                        radius: dashboard.cardRadius - 6
                        color: dashboard.accentColor
                        visible: avatar.status !== Image.Ready

                        Label {
                            anchors.centerIn: parent
                            text: page.profileName.charAt(0).toUpperCase()
                            color: dashboard.textOnAccentColor
                            font.pixelSize: 34
                            font.weight: 600
                        }
                    }

                    Image {
                        id: avatar

                        anchors.fill: parent
                        visible: false
                        source: page.profilePicture
                        sourceSize: Qt.size(192, 192)
                        fillMode: Image.PreserveAspectCrop
                    }

                    Rectangle {
                        id: avatarMask

                        anchors.fill: parent
                        radius: dashboard.cardRadius - 6
                        visible: false
                        layer.enabled: true
                    }

                    MultiEffect {
                        anchors.fill: parent
                        source: avatar
                        visible: avatar.status === Image.Ready
                        maskEnabled: true
                        maskSource: avatarMask
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    spacing: 6

                    Repeater {
                        model: [
                            { glyph: "person", text: page.profileName },
                            { glyph: "desktop_windows", text: "Windows" },
                            { glyph: "grid_view", text: dashboard.windowManager },
                            { glyph: "timer", text: dashboard.uptimeText(power.uptime) }
                        ]

                        delegate: RowLayout {
                            id: fact

                            required property var modelData

                            Layout.fillWidth: true
                            spacing: 10

                            Text {
                                Layout.alignment: Qt.AlignVCenter
                                text: fact.modelData.glyph
                                color: dashboard.accentColor
                                font.family: dashboard.iconFont.family
                                font.pixelSize: 16
                            }

                            Label {
                                Layout.fillWidth: true
                                Layout.alignment: Qt.AlignVCenter
                                text: fact.modelData.text
                                font.pixelSize: 13
                            }
                        }
                    }
                }
            }
        }

        // Claude: each plan limit as a thin bar, with the time to its reset
        Card {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredWidth: dashboard.sideColumn
            implicitHeight: claudeColumn.implicitHeight + 28

            ColumnLayout {
                id: claudeColumn

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.margins: 14
                spacing: 6

                RowLayout {
                    spacing: 6

                    Text {
                        Layout.alignment: Qt.AlignVCenter
                        text: "auto_awesome"
                        color: dashboard.accentColor
                        font.family: dashboard.iconFont.family
                        font.pixelSize: 16
                    }

                    Label {
                        Layout.alignment: Qt.AlignVCenter
                        text: "Claude"
                        font.pixelSize: 13
                        font.weight: 600
                    }
                }

                Repeater {
                    model: dashboard.claudeLimits

                    delegate: ColumnLayout {
                        id: limit

                        required property var modelData

                        Layout.fillWidth: true
                        spacing: 3

                        RowLayout {
                            Layout.fillWidth: true

                            Label {
                                Layout.fillWidth: true
                                text: limit.modelData.name
                                color: dashboard.secondaryColor
                                font.pixelSize: 11
                            }

                            Label {
                                text: `${Math.round(limit.modelData.percent)}%`
                                font.pixelSize: 11
                                font.weight: 600
                            }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: 5
                            radius: 2.5
                            color: dashboard.trackColor

                            Rectangle {
                                width: parent.width * Math.min(100, limit.modelData.percent) / 100
                                height: parent.height
                                radius: 2.5
                                color: limit.modelData.percent >= 80 ? dashboard.theme.colors.critical
                                    : dashboard.accentColor
                            }
                        }

                        Label {
                            Layout.fillWidth: true
                            visible: text !== ""
                            text: dashboard.resetText(limit.modelData.resetsAt).split("\n")[0]
                            color: dashboard.tertiaryColor
                            font.pixelSize: 10
                        }
                    }
                }

                Label {
                    visible: dashboard.claudeLimits.length === 0
                    text: claudeUsage.running ? qsTr("Reading…") : qsTr("No usage yet")
                    color: dashboard.tertiaryColor
                    font.pixelSize: 11
                }
            }
        }

        // The time: the weekday above, hours in the accent beside the minutes, AM/PM and the date below
        Card {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredWidth: dashboard.sideColumn
            implicitHeight: timeColumn.implicitHeight + 32

            ColumnLayout {
                id: timeColumn

                anchors.centerIn: parent
                spacing: 4

                Label {
                    Layout.alignment: Qt.AlignHCenter
                    text: Qt.locale().standaloneDayName(dashboard.now.getDay()).toUpperCase()
                    color: dashboard.tertiaryColor
                    font.pixelSize: 11
                    font.weight: 600
                    font.letterSpacing: 2
                }

                RowLayout {
                    Layout.alignment: Qt.AlignHCenter
                    spacing: 0

                    Label {
                        text: dashboard.use24Hour ? Qt.formatTime(dashboard.now, "HH")
                            : Qt.formatTime(dashboard.now, "h AP").replace(/\s*[AP]M$/i, "")
                        color: dashboard.accentColor
                        font.pixelSize: 48
                        font.weight: 600
                    }

                    Label {
                        Layout.bottomMargin: 4
                        text: ":"
                        color: dashboard.tertiaryColor
                        font.pixelSize: 40
                        font.weight: 600
                    }

                    Label {
                        text: Qt.formatTime(dashboard.now, "mm")
                        font.pixelSize: 48
                        font.weight: 600
                    }
                }

                RowLayout {
                    Layout.alignment: Qt.AlignHCenter
                    spacing: 8

                    Rectangle {
                        visible: !dashboard.use24Hour
                        implicitWidth: ampm.implicitWidth + 14
                        implicitHeight: 20
                        radius: 10
                        color: Qt.alpha(dashboard.accentColor, 0.18)

                        Label {
                            id: ampm

                            anchors.centerIn: parent
                            text: Qt.formatTime(dashboard.now, "AP")
                            color: dashboard.accentColor
                            font.pixelSize: 11
                            font.weight: 700
                        }
                    }

                    Label {
                        text: Qt.formatDate(dashboard.now, "d MMM yyyy")
                        color: dashboard.secondaryColor
                    }
                }
            }
        }

        // This month, its days spread over the whole card
        Card {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredWidth: dashboard.middleColumn
            implicitHeight: 250

            ColumnLayout {
                id: calendar

                // The holiday under the pointer, shown beside the month
                property string holiday: ""

                anchors.fill: parent
                anchors.margins: 14
                spacing: 4

                RowLayout {
                    Layout.leftMargin: 6
                    Layout.bottomMargin: 4
                    spacing: 8

                    Label {
                        text: Qt.formatDate(dashboard.now, "MMMM yyyy")
                        font.pixelSize: 14
                        font.weight: 600
                    }
                    Label {
                        Layout.fillWidth: true
                        text: calendar.holiday
                        color: dashboard.accentColor
                        font.pixelSize: 11
                    }
                }

                DayOfWeekRow {
                    Layout.fillWidth: true

                    delegate: Label {
                        required property string shortName

                        text: shortName
                        color: dashboard.tertiaryColor
                        font.pixelSize: 11
                        horizontalAlignment: Text.AlignHCenter
                    }
                }

                MonthGrid {
                    id: grid

                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    month: dashboard.now.getMonth()
                    year: dashboard.now.getFullYear()
                    Component.onCompleted: Holidays.load(year)
                    onYearChanged: Holidays.load(year)

                    delegate: Label {
                        id: day

                        required property var model
                        readonly property bool today: model.today
                        readonly property string holiday: model.month === grid.month ? Holidays.nameOn(model.date) : ""

                        text: model.day
                        color: today ? dashboard.textOnAccentColor : model.month !== grid.month ? dashboard.tertiaryColor
                            : holiday !== "" ? dashboard.accentColor : dashboard.textColor
                        font.weight: today ? 700 : holiday !== "" ? 600 : 400
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter

                        Rectangle {
                            anchors.centerIn: parent
                            width: 26
                            height: 26
                            radius: 13
                            color: dashboard.accentColor
                            visible: day.today
                            z: -1
                        }
                        // A holiday's dot, and its name beside the month while the pointer is on it
                        Rectangle {
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.verticalCenterOffset: 10
                            width: 4
                            height: 4
                            radius: 2
                            color: day.today ? dashboard.textOnAccentColor : dashboard.accentColor
                            visible: day.holiday !== ""
                        }
                        HoverHandler {
                            enabled: day.holiday !== ""
                            onHoveredChanged: calendar.holiday = hovered ? day.holiday : ""
                        }
                    }
                }
            }
        }

        // CPU, memory and GPU
        Card {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredWidth: dashboard.sideColumn
            implicitWidth: meters.implicitWidth + 40

            RowLayout {
                id: meters

                anchors.fill: parent
                anchors.margins: 20
                spacing: 18

                Meter {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    name: "CPU"
                    value: monitors.item?.cpu.data.percent.total ?? 0
                }

                Meter {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    name: "RAM"
                    value: monitors.item?.memory.data.virtual?.percent ?? 0
                }

                Meter {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    name: "GPU"
                    value: monitors.item?.gpu.data.utilization ?? 0
                }
            }
        }
    }

    // What's playing: the cover in a ring that fills as the track plays, the track and the controls
    Card {
        Layout.fillHeight: true
        implicitWidth: 210

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 18
            spacing: 6

            Item {
                Layout.alignment: Qt.AlignHCenter
                Layout.bottomMargin: 8
                implicitWidth: 132
                implicitHeight: 132

                Shape {
                    anchors.fill: parent
                    preferredRendererType: Shape.CurveRenderer

                    ShapePath {
                        fillColor: "transparent"
                        strokeColor: dashboard.trackColor
                        strokeWidth: 4
                        capStyle: ShapePath.RoundCap

                        PathAngleArc {
                            centerX: 66
                            centerY: 66
                            radiusX: 64
                            radiusY: 64
                            startAngle: -90
                            sweepAngle: 360
                        }
                    }

                    ShapePath {
                        fillColor: "transparent"
                        strokeColor: dashboard.accentColor
                        strokeWidth: 4
                        capStyle: ShapePath.RoundCap

                        PathAngleArc {
                            centerX: 66
                            centerY: 66
                            radiusX: 64
                            radiusY: 64
                            startAngle: -90
                            sweepAngle: player.duration > 0 ? 360 * Math.min(1, player.position / player.duration) : 0
                        }
                    }
                }

                Rectangle {
                    anchors.centerIn: parent
                    width: 112
                    height: 112
                    radius: 56
                    color: dashboard.trackColor
                    visible: cover.status !== Image.Ready

                    Label {
                        anchors.centerIn: parent
                        text: "music_note"
                        color: dashboard.tertiaryColor
                        font.family: dashboard.iconFont.family
                        font.pixelSize: 36
                    }
                }

                Image {
                    id: cover

                    anchors.centerIn: parent
                    width: 112
                    height: 112
                    visible: false
                    source: dashboard.coverBlank ? "" : player.thumbnail
                    cache: false
                    onStatusChanged: dashboard.coverFailed(status)
                    sourceSize: Qt.size(224, 224)
                    fillMode: Image.PreserveAspectCrop
                }

                Rectangle {
                    id: coverMask

                    anchors.fill: cover
                    radius: width / 2
                    visible: false
                    layer.enabled: true
                }

                MultiEffect {
                    anchors.fill: cover
                    source: cover
                    visible: cover.status === Image.Ready
                    maskEnabled: true
                    maskSource: coverMask
                }
            }

            Label {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: player.available ? player.title : qsTr("Nothing playing")
                font.pixelSize: 13
                font.weight: 600
            }

            Label {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                visible: player.available && player.albumTitle !== ""
                text: player.albumTitle
                color: dashboard.secondaryColor
            }

            Label {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                visible: player.available
                text: player.artist
                color: dashboard.accentColor
            }

            Label {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                visible: player.available && player.duration > 0
                text: `${dashboard.timeText(player.position)} / ${dashboard.timeText(player.duration)}`
                color: dashboard.tertiaryColor
                font.pixelSize: 11
            }

            Item {
                Layout.fillHeight: true
            }

            RowLayout {
                Layout.alignment: Qt.AlignHCenter
                spacing: 14
                visible: player.available

                Control {
                    text: "skip_previous"
                    enabled: player.canPrevious
                    onClicked: player.previous()
                }

                Control {
                    text: player.playing ? "pause" : "play_arrow"
                    enabled: player.canPlayPause
                    color: dashboard.accentColor
                    font.pixelSize: 24
                    onClicked: player.playPause()
                }

                Control {
                    text: "skip_next"
                    enabled: player.canNext
                    onClicked: player.next()
                }
            }
        }
    }
}
