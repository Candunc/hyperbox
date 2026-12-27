import QtQuick
import QtTest
import QtQuick.Templates as T
import Hyperbox.Ui
import "support"

// Run by crates/app/tests/qml.rs. The folder actions of the sidebar (discussion #536), with real
// right clicks, the Menu key and real clicks on the menu: a folder row whose account says its
// server takes changes offers New subfolder, Rename and Delete, and each asks with its account
// and the folder's full path; "New folder" at the foot of the tree asks for the top of it; an
// account whose server does not take changes offers none of it, and the row answers no right click.
Item {
    id: test
    readonly property bool busy: driver.busy

    readonly property var overlay: T.Overlay.overlay
    // What the sidebar asked for: "new|<account>|<parent>", "rename|<account>|<folder>",
    // "delete|<account>|<folder>".
    property var log: []
    // A step that opens a menu again first lets the closed one fade away (its items rest in the
    // overlay for a moment after the click that used them): while the timer runs, `settled` is false.
    property bool settled: true
    Timer {
        id: settle
        interval: 350
        onTriggered: test.settled = true
    }

    function check(ok, what) {
        if (!ok) console.error("FAIL: " + what)
    }
    function findBy(item, match) {
        for (const c of item.children) {
            if (!c.visible || c.opacity === 0) continue
            if (match(c)) return c
            const found = findBy(c, match)
            if (found) return found
        }
        return null
    }
    // The folder row that stands for `folder`, and any visible control with this text (menu
    // items included: the menu draws in the window's overlay).
    function row(folder) {
        return findBy(sidebar, c => c.folderName === folder)
    }
    function control(text) {
        return findBy(test.overlay, c => c.text === text && c.clicked !== undefined)
            ?? findBy(sidebar, c => c.text === text && c.clicked !== undefined)
    }
    // The open menu, if one shows: it is open once Rename stands in the overlay.
    function menuOpen() {
        return findBy(test.overlay, c => c.text === "Rename folder…" && c.clicked !== undefined)
    }
    // Opens the menu and lets a closed one's fade finish first.
    function open(fn) {
        test.settled = false
        fn()
        settle.restart()
    }
    function rightClick(item) {
        events.mouseClick(item, item.width / 2, item.height / 2, Qt.RightButton, Qt.NoModifier, -1)
    }
    function click(item) {
        events.mouseClick(item, item.width / 2, item.height / 2, Qt.LeftButton, Qt.NoModifier, -1)
    }
    TestEvent { id: events }

    // One account, so the panel is its mailboxes and folders (S8).
    function account(canFolders) {
        return {
            id: 7, name: "Work", tone: 1, address: "you@example.com",
            new: 0, unread: 0, open: true, canFolders: canFolders,
            rows: [
                { key: "inbox", folder: "", label: "Inbox", icon: "inbox", depth: 0, count: 2 },
                { key: "", folder: "Projects", label: "Projects", icon: "folder", depth: 0, count: 0 },
                { key: "", folder: "Projects/2026", label: "2026", icon: "folder", depth: 1, count: 1 },
            ],
        }
    }

    Sidebar {
        id: sidebar
        width: 280
        height: 720
        accounts: [test.account(true)]
        selectedAccount: 7
        onFolderCreateRequested: (account, folder) => test.log.push("new|" + account + "|" + folder)
        onFolderRenameRequested: (account, folder) => test.log.push("rename|" + account + "|" + folder)
        onFolderDeleteRequested: (account, folder) => test.log.push("delete|" + account + "|" + folder)
    }

    StepDriver {
        id: driver
        timeout: 4000
        steps: [
            { what: "the folders and the New folder row show",
              until: () => row("Projects") !== null && control("New folder") !== null,
              then: () => {
                  check(row("Projects/2026") !== null, "the nested folder shows too")
                  test.open(() => test.rightClick(row("Projects")))
              } },
            { what: "a right click asks what to do with the folder",
              until: () => test.settled && test.menuOpen() !== null,
              then: () => {
                  check(test.control("New subfolder…") !== null, "the menu offers New subfolder")
                  check(test.control("Delete folder") !== null, "the menu offers Delete")
                  test.click(test.control("Rename folder…"))
              } },
            { what: "Rename asks for the new name of the folder clicked",
              until: () => test.log.length === 1,
              then: () => {
                  check(test.log.join() === "rename|7|Projects", "rename names the account and the full path; got " + test.log)
                  // The keyboard way: the Menu key on the nested folder's row.
                  test.open(() => {
                      const deep = row("Projects/2026")
                      deep.forceActiveFocus(Qt.ClickFocusReason)
                      events.keyClick(Qt.Key_Menu, Qt.NoModifier, -1)
                  })
              } },
            { what: "the Menu key opens the same menu on the nested folder",
              until: () => test.settled && test.menuOpen() !== null,
              then: () => test.click(test.control("Delete folder")) },
            { what: "Delete asks for the folder's full path",
              until: () => test.log.length === 2,
              then: () => {
                  check(test.log[1] === "delete|7|Projects/2026", "delete carries the nested path; got " + test.log[1])
                  test.open(() => test.rightClick(row("Projects")))
              } },
            { what: "New subfolder asks under the folder clicked",
              until: () => test.settled && test.menuOpen() !== null,
              then: () => test.click(test.control("New subfolder…")) },
            { what: "the subfolder ask carries the folder over it",
              until: () => test.log.length === 3,
              then: () => {
                  check(test.log[2] === "new|7|Projects", "New subfolder names the parent; got " + test.log[2])
                  // The menu has only just begun to close: click after its fade, when the
                  // overlay lets the pointer through again.
                  test.settled = false
                  settle.restart()
              } },
            { what: "the foot row asks for the top of the tree",
              until: () => test.settled,
              then: () => test.click(test.control("New folder")) },
            { what: "the ask carries no parent",
              until: () => test.log.length === 4,
              then: () => {
                  check(test.log[3] === "new|7|", "the top of the tree has no parent; got " + test.log[3])
                  // Now the same account on a server that takes no folder changes.
                  sidebar.accounts = [test.account(false)]
              } },
            { what: "an account whose server takes no changes offers nothing",
              until: () => row("Projects") !== null,
              then: () => {
                  check(test.control("New folder") === null, "no New folder row")
                  const before = test.log.length
                  test.open(() => {
                      test.rightClick(row("Projects"))
                      events.keyClick(Qt.Key_Menu, Qt.NoModifier, -1)
                  })
              } },
            { what: "the row answers no right click and no Menu key",
              until: () => test.settled,
              then: () => {
                  check(test.menuOpen() === null, "no menu opens on an account that takes no folder changes")
                  check(test.log.length === 4, "and it asks for nothing; got " + test.log)
              } },
        ]
    }
}
