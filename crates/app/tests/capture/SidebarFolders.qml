import QtQuick
import QtTest
import Hyperbox.Ui
import "../../../ui/tests/support"

// The sidebar's folder menu (discussion #536), one state per run:
//   hb.py capture crates/app/tests/capture/SidebarFolders.qml <dir>/<state>-<theme>-700x760.png 700 760 <theme>
// state: menu (right-click menu open on a folder) | foot (the New folder row) | locked (an
// account whose server takes no folder changes). The look is the host's [theme] argument — no
// Main runs here to read the appearance settings. The rows are a demo model: the folder actions
// ride on the account's canFolders, which the demo provider does not give.
Item {
    id: test
    readonly property bool busy: true
    readonly property var args: Qt.application.arguments.filter(a => !a.startsWith("-qmljsdebugger="))
    readonly property string state: String(args[2]).split("/").pop().replace(/\.png$/, "")
        .match(/^(menu|foot|locked)-(dark|light)-(\d+)x(\d+)$/)[1]

    function findBy(item, match) {
        for (const c of item.children) {
            if (!c.visible || c.opacity === 0) continue
            if (match(c)) return c
            const found = findBy(c, match)
            if (found) return found
        }
        return null
    }
    function row(folder) { return findBy(test, c => c.folderName === folder) }
    function menuOpen() {
        return findBy(Window.window.contentItem, c => c.text === "Rename folder…" && c.clicked !== undefined)
    }
    function account(canFolders) {
        return {
            id: 7, name: "Work", tone: 1, address: "you@example.com",
            new: 0, unread: 0, open: true, canFolders: canFolders,
            rows: [
                { key: "inbox", folder: "", label: "Inbox", icon: "inbox", depth: 0, count: 2 },
                { key: "", folder: "Projects", label: "Projects", icon: "folder", depth: 0, count: 0 },
                { key: "", folder: "Projects/2026", label: "2026", icon: "folder", depth: 1, count: 1 },
                { key: "", folder: "Archive", label: "Archive", icon: "folder", depth: 0, count: 5 },
            ],
        }
    }

    Rectangle {
        anchors.fill: parent
        color: Theme.canvas
        Sidebar {
            id: sidebar
            width: 300
            height: parent.height
            accounts: [test.account(test.state !== "locked")]
            selectedAccount: 7
        }
    }

    TestEvent { id: events }
    property double mark: 0
    StepDriver {
        timeout: 15000
        steps: [
            { what: "the folders are drawn",
              until: () => test.row("Projects") !== null,
              then: () => {
                  if (test.state === "menu")
                      events.mouseClick(test.row("Projects"), test.row("Projects").width / 2,
                                        test.row("Projects").height / 2, Qt.RightButton, Qt.NoModifier, -1)
                  test.mark = Date.now()
              } },
            // The menu shows with a fade; a still of it waits for it fully open (captures.md).
            { what: "the menu is fully open, or the panel has settled",
              until: () => (test.state !== "menu" || test.menuOpen() !== null) && Date.now() - test.mark > 500,
              then: () => Window.window.contentItem.grabToImage(r => {
                  r.saveToFile(test.args[2])
                  Qt.quit()
              }) },
        ]
    }
}
