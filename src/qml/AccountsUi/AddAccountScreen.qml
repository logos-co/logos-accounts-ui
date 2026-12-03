import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import Logos.Theme
import Logos.Controls
import Logos.Layouts

// The three ways an account gets onto this screen, side by side: make a key,
// take custody of one made elsewhere, or take an address and only read it.
LogosScrollView {
    property bool canCancel: false

    signal createRequested()
    signal importRequested()
    signal observeRequested()
    signal cancelled()

    id: root
    // Taller than the screen, the panel scrolls rather than lose its ends.
    // The range is the panel's alone: one that reads the view's size is a
    // binding loop.
    contentHeight: panel.implicitHeight + 2 * Theme.spacing.xlarge

    Panel {
        id: panel
        x: (parent.width - width) / 2
        y: Math.max(Theme.spacing.xlarge, (root.availableHeight - height) / 2)
        width: Math.min(1040, parent.width - 2 * Theme.pageMargin(parent.width))
        padding: Theme.pageMargin(width)
        horizontalPadding: Theme.pageMargin(width)
        spacing: Theme.spacing.medium

        LogosText {
            Layout.fillWidth: true
            text: root.canCancel ? qsTr("Add an account") : qsTr("Add your first account")
            textFormat: Text.PlainText
            font.pixelSize: Theme.typography.titleText
            font.weight: Theme.typography.weightBold
        }

        LogosText {
            Layout.fillWidth: true
            text: qsTr("An account whose key this module holds is managed: it can be written, and every change is signed here. An account this module has only the address of is observed: its log is read from the store and verified, and that is all. Both appear in the same switcher.")
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            font.pixelSize: Theme.typography.subtitleText
            color: Theme.palette.textSecondary
        }

        // Three across while each keeps a readable width, otherwise one above
        // the other. Side by side they share a height, so the titles share a
        // baseline and the buttons another.
        LogosCardGrid {
            Layout.fillWidth: true
            Layout.topMargin: Theme.spacing.medium
            maximumColumns: 3
            minimumCellWidth: 220
            maximumWidth: Number.POSITIVE_INFINITY
            spacing: Theme.spacing.large

            Door {
                objectName: "createAccountDoor"
                primary: true
                title: qsTr("Create an account")
                body: qsTr("Makes a signing key on this computer. Its public half becomes the address, and every change to the account is signed with it.")
                action: qsTr("Create an account")
                onTriggered: root.createRequested()
            }

            Door {
                objectName: "importAccountDoor"
                title: qsTr("Import an account")
                body: qsTr("Paste the 32-byte secret key of an account made elsewhere. Two modules holding one key can split its log, so hand an account over rather than sharing it.")
                action: qsTr("Import an account")
                onTriggered: root.importRequested()
            }

            Door {
                objectName: "observeAccountDoor"
                title: qsTr("Observe an account")
                body: qsTr("Paste an address. The log served under it is fetched, verified against that address, and shown read only. Takes no key, and sends none.")
                action: qsTr("Observe an account")
                onTriggered: root.observeRequested()
            }
        }

        LogosButtonRow {
            Layout.fillWidth: true
            visible: root.canCancel
            rightActions: LogosButton {
                text: qsTr("Back")
                onClicked: root.cancelled()
            }
        }
    }
}
