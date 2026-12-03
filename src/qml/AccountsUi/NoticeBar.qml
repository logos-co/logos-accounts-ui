import QtQuick

import Logos.Theme
import Logos.Controls

// What just happened, said once and dismissible. A publish raises one, and so
// do the two edits made from a button on the log; everything else that fails
// says so in the sheet or screen that made the call.
LogosNotice {
    // "success" | "error" | "info" | "warning"
    property string tone: "info"
    property string body: ""
    // A notice that states a rule rather than reporting an event stays put.
    property bool dismissable: true

    severity: tone === "success" ? LogosNotice.Success
            : tone === "error" ? LogosNotice.Error
            : tone === "warning" ? LogosNotice.Warning
            : LogosNotice.Info
    message: body
    closable: dismissable
}
