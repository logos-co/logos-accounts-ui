import QtQuick
import QtQuick.Layouts

import Logos.Theme
import Logos.Controls
import Logos.Layouts

// A section's name and what it is about, the chips wrapping under the name
// where the line is short, and the section's action at the end of the line.
LogosItemLayout {
    property string title: ""
    // The chips after the name: the context, a badge.
    default property alias chips: line.data

    id: root
    spacing: Theme.spacing.medium

    content: Flow {
        id: line
        spacing: Theme.spacing.small

        LogosText {
            // Centred on the chips beside it.
            height: Math.max(implicitHeight, line.children.length > 1 ? line.children[1].implicitHeight : 0)
            verticalAlignment: Text.AlignVCenter
            text: root.title
            textFormat: Text.PlainText
            font.pixelSize: Theme.typography.subtitleText
            font.weight: Theme.typography.weightBold
        }
    }
}
