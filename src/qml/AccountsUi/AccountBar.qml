import QtQuick
import QtQuick.Layouts

import Logos.Theme
import Logos.Controls
import Logos.Layouts

// The account itself, across the screen: which one, its address, and what can
// be done to it. Every section under it is one of its namespaces, so choosing
// another account here redraws all of them.
//
// An account this module only observes gets the same bar with everything that
// needs a key taken out: the one thing that can be done to it is to stop.
ColumnLayout {
    property var store: null

    signal addAccountRequested()
    signal observeAccountRequested()
    signal unlockRequested()
    signal exportRequested()
    signal forgetRequested()

    id: root
    spacing: Theme.spacing.small

    readonly property bool switcherOpen: selector.open

    Panel {
        Layout.fillWidth: true
        padding: Theme.spacing.medium
        horizontalPadding: Theme.spacing.large

        // Which account and its address on the first line; what it is and
        // what can be done to it at the end of that line while there is room,
        // and under it once there isn't.
        LogosItemLayout {
            id: line
            Layout.fillWidth: true
            spacing: Theme.spacing.large
            minimumContentWidth: account.naturalWidth

            // The address beside the selector while both keep their room.
            LogosItemLayout {
                id: account
                // The selector and the address, side by side.
                readonly property real naturalWidth: Math.min(selector.naturalWidth, 180)
                                                     + address.minimumWidth + spacing
                spacing: Theme.spacing.large
                minimumContentWidth: Math.min(selector.naturalWidth, 180)

                SwitcherBar {
                    id: selector
                    Layout.maximumWidth: Math.min(implicitWidth, 360)
                    store: root.store
                    onAddAccountRequested: root.addAccountRequested()
                    onObserveAccountRequested: root.observeAccountRequested()
                }

                meta: [
                    ColumnLayout {
                        id: address
                        readonly property real minimumWidth: 200
                        Layout.fillWidth: true
                        // Two lines beside the selector, as many as it takes under it.
                        Layout.preferredWidth: Math.min(implicitWidth, 320)
                        Layout.maximumWidth: implicitWidth
                        spacing: Theme.spacing.tiny

                        Eyebrow { label: qsTr("Address") }
                        ValueBox {
                            Layout.fillWidth: true
                            text: root.store.address
                        }
                    }
                ]
            }

            meta: [
                Badge {
                    visible: root.store.managed && root.store.renaming
                    tone: "pending"
                    text: root.store.publishedName !== "" ? qsTr("Rename pending")
                                                          : qsTr("Name pending")
                },
                Badge {
                    tone: root.store.managed && root.store.isProtected && !root.store.locked
                          ? "success" : "neutral"
                    text: root.store.observing ? qsTr("Read only")
                        : !root.store.isProtected ? qsTr("No password")
                        : root.store.locked ? qsTr("Locked")
                        : qsTr("Unlocked")
                },
                LogosButton {
                    objectName: "unlockButton"
                    visible: root.store.managed && root.store.locked
                    compact: true
                    text: qsTr("Unlock")
                    variant: LogosButton.Variant.Primary
                    enabled: !root.store.busy
                    onClicked: root.unlockRequested()
                },
                LogosButton {
                    objectName: "exportKeyButton"
                    visible: root.store.managed
                    compact: true
                    text: qsTr("Export key")
                    enabled: !root.store.busy
                    onClicked: root.exportRequested()
                },
                LogosButton {
                    objectName: "forgetAccountButton"
                    visible: root.store.managed
                    compact: true
                    text: qsTr("Forget account")
                    enabled: !root.store.busy
                    onClicked: root.forgetRequested()
                },
                LogosButton {
                    objectName: "stopObservingButton"
                    visible: root.store.observing
                    compact: true
                    text: qsTr("Stop observing")
                    enabled: !root.store.busy
                    onClicked: root.store.backend.stopObserving(root.store.address)
                }
            ]
        }
    }

    HelpText {
        Layout.fillWidth: true
        Layout.leftMargin: Theme.spacing.tiny
        body: root.store.observing
              ? qsTr("This module holds no key for this address, so it can read this log and never write it. Its entries are signed by whoever does.")
              : root.store.locked
              ? qsTr("This module holds this account's key, sealed with a password. Unlocking opens it for this session; nothing can be signed until it is.")
              : root.store.isProtected
              ? qsTr("This module holds this account's key, and it is open until the app closes. The address is that key's public half. Handing the account over is an export here and an import there, then forgetting it here.")
              : qsTr("This module holds this account's key, unsealed on this computer. The address is that key's public half. Handing the account over is an export here and an import there, then forgetting it here.")
    }
}
