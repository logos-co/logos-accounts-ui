import QtQuick
import QtQuick.Layouts

import Logos.Theme
import Logos.Controls
import Logos.Layouts

// A labelled field with its own help line, so every sheet asks for something
// the same way: what it is, the box, and what it will cost or why it is wrong.
ColumnLayout {
    property string label: ""
    property alias text: input.text
    property alias placeholderText: input.placeholderText
    property alias echoMode: input.echoMode
    property alias field: input
    property bool mono: false
    property string help: ""
    // Said in the error colour, and in place of `help`.
    property string problem: ""
    // At the end, under the help line: a byte count, a length.
    property string counter: ""

    // Return or Enter in the box.
    signal accepted()

    id: root
    spacing: Theme.spacing.tiny

    Connections {
        target: input.textInput
        function onAccepted() { root.accepted() }
    }

    LogosFormField {
        Layout.fillWidth: true
        label: root.label
        help: root.help
        error: root.problem

        LogosTextField {
            id: input
            textInput.font.family: root.mono ? Theme.typography.mono
                                             : Theme.typography.publicSans
        }
    }

    LogosText {
        Layout.alignment: Qt.AlignRight
        visible: root.counter !== ""
        text: root.counter
        textFormat: Text.PlainText
        font.family: Theme.typography.mono
        font.pixelSize: Theme.typography.secondaryText
        color: Theme.palette.textTertiary
    }
}
