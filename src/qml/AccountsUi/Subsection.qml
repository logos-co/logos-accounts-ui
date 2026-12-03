import QtQuick
import QtQuick.Layouts

import Logos.Theme

// One context of the several a namespace's section may hold. The rule above it
// is what says it is a part of the section rather than a sibling of it.
// Anything declared inside follows the label and the context on its row.
ColumnLayout {
    property string label: ""
    property string context: ""
    default property alias content: row.data

    id: root
    spacing: Theme.spacing.medium

    Rectangle {
        Layout.fillWidth: true
        implicitHeight: 1
        color: Theme.palette.borderSubtle
    }

    // Wrapping where the section is narrow.
    Flow {
        id: row
        Layout.fillWidth: true
        spacing: Theme.spacing.medium

        Eyebrow {
            // Centred on the chip beside it.
            height: Math.max(implicitHeight, chip.implicitHeight)
            verticalAlignment: Text.AlignVCenter
            label: root.label
        }
        ContextChip {
            id: chip
            visible: root.context !== ""
            text: root.context
        }
    }
}
