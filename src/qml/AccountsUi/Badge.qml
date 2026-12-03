import QtQuick

import Logos.Theme
import Logos.Controls

// A small pill carrying one fact: a count, a state, a warning. Four tones, and
// nothing else in this app uses colour to say something a word does not.
LogosBadge {
    // "neutral" | "pending" | "success" | "error"
    property string tone: "neutral"

    id: root
    color: tone === "pending" ? Theme.palette.primary
         : tone === "success" ? Theme.palette.success
         : tone === "error" ? Theme.palette.error
         : Theme.palette.textSecondary
    backgroundColor: tone === "neutral" ? Theme.palette.backgroundMuted : "transparent"
    borderColor: tone === "neutral" ? Theme.palette.borderSubtle : color
}
