import QtQuick
import Yasb
import Yasb.Bar

// Resting the pointer on the middle of the top bar opens Kiyan's own panel on that screen. It only writes a request
// file that Kiyan watches: no services, timers or scripts. Takes the place of FrameDashboard, which stays in
// widgets/FrameDashboard, unloaded; to bring it back put `- FrameDashboard` in place of `- FrameKiyan` in config.yaml.
// While Kiyan isn't running, or is hidden with F10, nothing opens.
Item {
    id: kiyan

    required property BarBase bar

    // Length of the stretch in the middle of the bar that opens the panel, in pixels
    property int hoverLength: 400
    readonly property string requestFile: "%USERPROFILE%/.config/kiyan/panel-istek.txt"
    property real lastSent: 0

    // The bar hides widgets with no size, so this takes the hover stretch; nothing is drawn there
    implicitWidth: hoverLength
    implicitHeight: bar.height

    HoverHandler {
        onHoveredChanged: {
            const now = Date.now()
            // A pointer flickering over the edge asks once
            if (!hovered || now - kiyan.lastSent < 300)
                return
            kiyan.lastSent = now
            // A point on this bar, so Kiyan knows which screen asked
            const origin = kiyan.bar.mapToGlobal(1, 1)
            FileStore.write(kiyan.requestFile, now.toString(36) + Math.floor(Math.random() * 46656).toString(36)
                + "|" + now + "|" + Math.round(origin.x) + "," + Math.round(origin.y))
        }
    }
}
