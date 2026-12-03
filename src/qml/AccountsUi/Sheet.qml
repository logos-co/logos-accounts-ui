import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import Logos.Theme
import Logos.Controls

// A modal sheet over the screen: one column of content, Cancel and a confirm.
// Centred beside a page wider than a phone's; across the bottom on a phone,
// where it closes when dragged down, as a press outside closes it.
//
// A sheet that makes a backend call stays up until the call lands, and says
// beside its buttons why it did not: the person can fix what they typed rather
// than find the failure somewhere else once the sheet has gone. Nothing closes
// it while the call runs, so its outcome has somewhere to show.
//
// A sheet fills itself in with its own prepare(), called after open(): not
// reset(), which a Dialog already has as a signal.
LogosDialog {
    property string confirmText: qsTr("Confirm")
    property bool confirmEnabled: true
    // False where there is nothing to decide: a sheet that only shows a result
    // has one way out, and it is not a cancellation.
    property bool cancellable: true
    property real sheetWidth: 560
    default property alias content: contentColumn.data

    // The backend whose `succeeded` and `failed` answer `send`.
    property var backend: null
    // The call this sheet is waiting on, or empty.
    property string awaiting: ""
    // Why the last call failed, in the backend's words.
    property string problem: ""
    // Said while a call has run a while: Cancel is disabled until it lands.
    property string awaitingText: qsTr("Waiting for an answer. A call once made cannot be cancelled.")
    // Where focus was as the sheet opened. A hidden button keeps focus, and
    // Space or Return would press it again, so it goes back as the sheet closes.
    property Item returnFocus: null
    // The field this sheet asks for, if any: focused as the sheet opens, and
    // again once a refusal lands, so the answer can be typed again.
    property Item input: null
    // A confirm that cannot be undone takes a press on its button, not a
    // Return, which the sheet hears from the moment it opens.
    property bool destructive: false

    signal confirmed()
    // Cancel, Escape, a press outside or, on a phone, a drag down.
    signal cancelled()
    // The call named in `send` succeeded.
    signal landed()

    id: root
    preferredWidth: sheetWidth
    focus: true
    // While a call runs nothing closes it; a sheet with nothing to decide
    // closes on Escape alone.
    closePolicy: root.awaiting !== "" ? Popup.NoAutoClose
               : root.cancellable ? Popup.CloseOnEscape | Popup.CloseOnPressOutside
               : Popup.CloseOnEscape

    QtObject {
        id: d
        // Whether the sheet held the focus as it closed: one opened over it
        // has the focus, and keeps it.
        property bool holding: false
    }

    onAboutToShow: {
        problem = ""
        awaiting = ""
        returnFocus = root.parent && root.parent.Window.window ? root.parent.Window.window.activeFocusItem : null
    }
    onOpened: takeFocus()
    onAboutToHide: d.holding = root.activeFocus
    onClosed: {
        awaiting = ""
        if (d.holding && returnFocus && returnFocus.visible && returnFocus.enabled)
            returnFocus.forceActiveFocus()
        else if (d.holding && root.parent)
            root.parent.forceActiveFocus()
        d.holding = false
        returnFocus = null
    }
    // Escape, a press outside and a drag down reject the dialog.
    onRejected: cancelled()

    // The field, or else the sheet's first control, or else Cancel: never
    // something behind it, and never the confirm, which a Return presses.
    function takeFocus() {
        if (root.input) {
            root.input.forceActiveFocus()
            return
        }
        let first = contentColumn.nextItemInFocusChain(true)
        for (let p = first; p; p = p.parent) {
            if (p === body) {
                first.forceActiveFocus()
                return
            }
        }
        (cancelButton.visible ? cancelButton : confirmButton).forceActiveFocus()
    }

    // Say which backend call the confirm just made, before making it.
    function send(what) {
        problem = ""
        awaiting = what
    }

    // Confirm from the keyboard, under the same conditions as the button.
    function submit() {
        if (visible && confirmEnabled && awaiting === "")
            confirmed()
    }

    Connections {
        target: root.backend
        ignoreUnknownSignals: true

        function onSucceeded(what) {
            if (what !== root.awaiting)
                return
            root.awaiting = ""
            root.landed()
        }

        function onFailed(what, message) {
            if (what !== root.awaiting)
                return
            root.awaiting = ""
            root.problem = message
            // A confirm clicked is disabled while its call runs, which takes
            // the focus off it.
            root.takeFocus()
        }
    }

    body: ColumnLayout {
        spacing: Theme.spacing.medium

        // A field takes Return first; anywhere else in the sheet it confirms.
        Keys.onReturnPressed: if (!root.destructive) root.submit()
        Keys.onEnterPressed: if (!root.destructive) root.submit()

        ColumnLayout {
            id: contentColumn
            Layout.fillWidth: true
            spacing: Theme.spacing.medium
        }

        HelpText {
            objectName: root.objectName + "Problem"
            Layout.fillWidth: true
            visible: root.problem !== ""
            body: root.problem
            color: Theme.palette.error
        }

        // Most calls answer at once, and a line that flashed for those would
        // read as something going wrong.
        Timer {
            id: slow
            interval: 400
            running: root.awaiting !== ""
        }
        HelpText {
            Layout.fillWidth: true
            visible: root.awaiting !== "" && !slow.running
            body: root.awaitingText
        }
    }

    leftActions: LogosButton {
        id: cancelButton
        objectName: root.objectName + "Cancel"
        visible: root.cancellable
        enabled: root.awaiting === ""
        text: qsTr("Cancel")
        onClicked: root.cancelled()
    }
    rightActions: LogosButton {
        id: confirmButton
        // Every sheet is instantiated at once and only one is visible, so a
        // driver looking for a confirm button finds six. Each is named after
        // the sheet that owns it.
        objectName: root.objectName + "Confirm"
        text: root.awaiting !== "" ? qsTr("Working") : root.confirmText
        enabled: root.confirmEnabled && root.awaiting === ""
        onClicked: root.submit()
    }
}
