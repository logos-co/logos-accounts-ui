import QtQuick
import QtQuick.Layouts

import Logos.Theme
import Logos.Controls

// The log, entry by entry: what the store serves, then what this module has
// staged on top of it. Narrower, Bytes, Op and Context drop out in that order;
// on a phone each entry is a card.
LogosTable {
    property var store: null
    property int selectedIndex: -1
    // The first index the last publish wrote, or -1.
    property int firstNewIndex: -1

    signal selected(int index)

    id: root

    // As tall as its rows, for a page that scrolls rather than the table.
    readonly property real naturalHeight: showingCards
        ? cardsView.contentHeight
        : headerHeight + rows.count * rowHeight + Theme.size.borderWidth

    model: rows
    phoneCards: true
    cardDelegate: card
    onRowClicked: (index, row) => {
        if (!row.pending)
            root.selected(row.entry)
    }

    // A ListModel, so each cell reads its role from the row.
    readonly property ListModel rows: ListModel {}
    // What a cell reads while the model is rebuilt under it.
    readonly property var blankRow: ({
        entry: -1, pending: false, removal: false, tombstoned: false, indexText: "", op: "",
        context: "", data: "", prose: false, state: "", stateTone: "neutral", stateAsText: false,
        bytes: ""
    })

    function rebuild() {
        rows.clear()
        if (!store)
            return
        for (const entry of store.entries)
            rows.append(rowFor(entry, false))
        for (const entry of store.pending)
            rows.append(rowFor(entry, true))
    }

    function rowFor(entry, pending) {
        const removal = entry.kind === "revocation"
        const removedBy = pending ? -1 : store.removedBy(entry.index)
        const leavingBy = pending ? -1 : store.willBeRevokedBy(entry.index)
        const superseded = !pending && entry.supersededBy !== null && entry.supersededBy !== undefined
        const fresh = !pending && firstNewIndex >= 0 && entry.index >= firstNewIndex
        return {
            entry: entry.index,
            pending: pending,
            removal: removal,
            tombstoned: removedBy >= 0,
            indexText: Fmt.index(entry.index),
            op: removal ? qsTr("Remove") : qsTr("Add"),
            context: entry.context ? entry.context : "",
            // A key is recognised by both ends; a name is read whole.
            data: entry.kind === "installation" || entry.kind === "key" ? Fmt.mid(entry.value, 8)
                : removal ? Fmt.index(entry.target)
                : String(entry.value),
            prose: entry.kind === "displayName" || entry.kind === "text",
            state: pending ? qsTr("Pending")
                 : removedBy >= 0 ? qsTr("Removed by %1").arg(Fmt.index(removedBy))
                 : leavingBy >= 0 ? qsTr("Removed by %1 on publish").arg(Fmt.index(leavingBy))
                 : superseded ? qsTr("Superseded by %1").arg(Fmt.index(entry.supersededBy))
                 : fresh ? qsTr("Just published")
                 : "",
            stateTone: pending ? "pending" : fresh && removedBy < 0 && leavingBy < 0 && !superseded ? "success" : "neutral",
            // Said as a line rather than a pill: it is not true yet.
            stateAsText: !pending && removedBy < 0 && leavingBy >= 0,
            bytes: (pending ? "+" : "") + entry.bytes
        }
    }

    Connections {
        target: root.store
        function onEntriesChanged() { root.rebuild() }
        function onPendingChanged() { root.rebuild() }
    }
    onStoreChanged: rebuild()
    onFirstNewIndexChanged: rebuild()
    Component.onCompleted: rebuild()

    // A retired entry stays in the log, set back unless it is the one open.
    function faded(row) {
        return row && row.tombstoned && row.entry !== root.selectedIndex ? 0.55 : 1
    }

    columns: [
        LogosTableColumn {
            title: "#"
            role: "indexText"
            minWidth: 44
            cellDelegate: monoCell
        },
        LogosTableColumn {
            title: qsTr("Op")
            role: "op"
            minWidth: 80
            priority: 2
            cellDelegate: opCell
        },
        LogosTableColumn {
            title: qsTr("Context")
            role: "context"
            minWidth: 150
            priority: 1
            cellDelegate: contextCell
        },
        LogosTableColumn {
            title: qsTr("Data")
            role: "data"
            minWidth: 140
            fillWidth: true
            cellDelegate: dataCell
        },
        LogosTableColumn {
            title: qsTr("State")
            role: "state"
            minWidth: 124
            preferredWidth: 172
            cellDelegate: stateCell
        },
        LogosTableColumn {
            title: qsTr("Bytes")
            role: "bytes"
            minWidth: 56
            priority: 3
            alignment: Qt.AlignRight | Qt.AlignVCenter
            cellDelegate: bytesCell
        }
    ]

    Component {
        id: monoCell
        LogosText {
            // Null while the model is rebuilt under it.
            readonly property var row: rowItem ?? root.blankRow
            opacity: root.faded(row)
            // The cell is the row's height: on its middle, as the badges are.
            verticalAlignment: Text.AlignVCenter
            text: row?.indexText ?? ""
            font.family: Theme.typography.mono
            font.pixelSize: Theme.typography.secondaryText
            color: Theme.palette.textTertiary
        }
    }

    Component {
        id: opCell
        Item {
            // Null while the model is rebuilt under it.
            readonly property var row: rowItem ?? root.blankRow
            opacity: root.faded(row)
            implicitWidth: opBadge.implicitWidth
            implicitHeight: opBadge.implicitHeight
            Badge {
                id: opBadge
                anchors.verticalCenter: parent.verticalCenter
                tone: row?.removal ? "error" : "neutral"
                text: row?.op ?? ""
            }
        }
    }

    Component {
        id: contextCell
        Item {
            // Null while the model is rebuilt under it.
            readonly property var row: rowItem ?? root.blankRow
            opacity: root.faded(row)
            implicitHeight: chip.implicitHeight
            ContextChip {
                id: chip
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(implicitWidth, parent.width)
                visible: row?.context !== ""
                text: row?.context ?? ""
            }
        }
    }

    Component {
        id: dataCell
        LogosText {
            // Null while the model is rebuilt under it.
            readonly property var row: rowItem ?? root.blankRow
            opacity: root.faded(row)
            verticalAlignment: Text.AlignVCenter
            text: row?.data ?? ""
            elide: Text.ElideRight
            font.family: row?.prose ? Theme.typography.publicSans : Theme.typography.mono
            font.pixelSize: Theme.typography.secondaryText
            color: Theme.palette.text
        }
    }

    Component {
        id: stateCell
        Item {
            // Null while the model is rebuilt under it.
            readonly property var row: rowItem ?? root.blankRow
            opacity: root.faded(row)
            implicitHeight: Math.max(stateBadge.implicitHeight, stateText.implicitHeight)
            Badge {
                id: stateBadge
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(implicitWidth, parent.width)
                visible: row?.state !== "" && !row?.stateAsText
                tone: row?.stateTone ?? "neutral"
                text: row?.state ?? ""
            }
            LogosText {
                id: stateText
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width
                visible: row?.stateAsText === true
                text: row?.state ?? ""
                elide: Text.ElideRight
                font.pixelSize: Theme.typography.secondaryText
                color: Theme.palette.primary
            }
        }
    }

    Component {
        id: bytesCell
        LogosText {
            // Null while the model is rebuilt under it.
            readonly property var row: rowItem ?? root.blankRow
            opacity: root.faded(row)
            verticalAlignment: Text.AlignVCenter
            horizontalAlignment: Text.AlignRight
            text: row?.bytes ?? ""
            font.family: Theme.typography.mono
            font.pixelSize: Theme.typography.secondaryText
            color: row?.pending ? Theme.palette.primary : Theme.palette.textTertiary
        }
    }

    // On a phone: the value as the title, where it sits in the log under it,
    // and its state at the end.
    Component {
        id: card
        LogosListRow {
            // Null while the model is rebuilt under it.
            readonly property var row: rowItem ?? root.blankRow
            opacity: root.faded(row)
            title: row?.data ?? ""
            subtitle: [row?.indexText, row?.op, row?.context, row ? row.bytes + " B" : ""]
                      .filter(part => part !== "").join(" · ")
            selected: !row?.pending && row?.entry === root.selectedIndex
            accessory: Badge {
                visible: row?.state !== ""
                tone: row?.stateTone ?? "neutral"
                text: row?.state ?? ""
            }
            onClicked: {
                if (!row?.pending)
                    root.selected(row?.entry)
            }
        }
    }
}
