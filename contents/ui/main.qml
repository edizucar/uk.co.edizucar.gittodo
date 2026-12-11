import QtQuick
import QtQuick.Layouts
import QtQuick.Dialogs
import org.kde.kirigami as Kirigami
import org.kde.plasma.plasmoid
import org.kde.plasma.components as PlasmaComponents
import org.kde.plasma.plasma5support as Plasma5Support

PlasmoidItem {
    id: root

    property var lists: []
    property string activeListId: ""
    property var todos: []

    property string statusMessage: i18n("Ready")
    property bool isBusy: false
    property string pendingAction: ""
    property string pendingPath: ""
    property string pendingAfterSaveAction: ""

    readonly property string helperScript: Qt.resolvedUrl("../code/git-todo.sh").toString().replace(/^file:\/\//, "")

    switchWidth: Kirigami.Units.gridUnit * 14
    switchHeight: Kirigami.Units.gridUnit * 14

    function shellQuote(str) {
        return "'" + String(str).replace(/'/g, "'\\''") + "'"
    }

    function folderDisplayName(rawPath) {
        const clean = (rawPath || "").trim().replace(/\/+$/, "")
        if (!clean || clean === "~") return "home"
        const parts = clean.split("/")
        return parts[parts.length - 1] || clean
    }

    function currentList() {
        for (let i = 0; i < lists.length; i++) {
            if (lists[i].id === activeListId) return lists[i]
        }
        return lists.length > 0 ? lists[0] : null
    }

    function currentIndexInLists() {
        for (let i = 0; i < lists.length; i++) {
            if (lists[i].id === activeListId) return i
        }
        return -1
    }

    Plasma5Support.DataSource {
        id: shellSource
        engine: "executable"
        connectedSources: []

        onNewData: function(sourceName, data) {
            const exitCode = data["exit code"] ?? 0
            const stdout = (data["stdout"] ?? "").trim()
            const stderr = (data["stderr"] ?? "").trim()
            disconnectSource(sourceName)
            handleCommandResult(pendingAction, exitCode, stdout, stderr)
        }
    }

    function runShell(action, cmd, extraPath, afterSaveAction) {
        pendingAction = action
        pendingPath = extraPath || ""
        pendingAfterSaveAction = afterSaveAction || ""
        isBusy = true
        shellSource.disconnectSource(cmd)
        shellSource.connectSource(cmd)
    }

    function runHelper(action, arg2, arg3, extraPath, afterSaveAction) {
        const parts = [
            shellQuote(helperScript),
            shellQuote(action)
        ]
        if (arg2 !== undefined) parts.push(shellQuote(arg2))
        if (arg3 !== undefined) parts.push(shellQuote(arg3))
        runShell(action, parts.join(" "), extraPath, afterSaveAction)
    }

    function loadRegistry() {
        runHelper("load_registry")
    }

    function persistRegistry(nextLists, nextActiveId, afterAction) {
        const payload = JSON.stringify({
            activeId: nextActiveId,
            lists: nextLists
        }, null, 2) + "\n"

        lists = nextLists
        activeListId = nextActiveId
        runHelper("save_registry", "", payload, "", afterAction || "")
    }

    function removeActiveListFromRegistry() {
        const active = currentList()
        if (!active || isBusy) return

        const remaining = lists.filter(function(item) {
            return item.id !== active.id
        })
        const nextActiveId = remaining.length > 0 ? remaining[0].id : ""
        persistRegistry(remaining, nextActiveId, "after_remove_list")
    }

    function createRepoAt(rawPath) {
        const clean = (rawPath || "").trim()
        if (!clean || isBusy) return
        runHelper("create_repo", clean, undefined, clean)
    }

    function importRepoAt(rawPath) {
        const clean = (rawPath || "").trim()
        if (!clean || isBusy) return
        runHelper("import_repo", clean, undefined, clean)
    }

    function loadActiveTodos() {
        const item = currentList()
        if (!item) {
            todos = []
            statusMessage = i18n("No todo list selected — click Create/Import")
            return
        }
        runHelper("load_todos", item.repoPath)
    }

    function saveTodos(nextTodos) {
        const item = currentList()
        if (!item) return

        const payload = JSON.stringify({
            version: 1,
            items: nextTodos
        }, null, 2) + "\n"

        todos = nextTodos
        runHelper("save_todos", item.repoPath, payload)
    }

    function syncActiveList() {
        const item = currentList()
        if (!item || isBusy) return
        runHelper("sync_todos", item.repoPath)
    }

    function parseTodosPayload(raw) {
        const marker = "---JSON---"
        const idx = raw.indexOf(marker)
        const header = idx !== -1 ? raw.slice(0, idx) : ""
        const jsonText = (idx !== -1 ? raw.slice(idx + marker.length) : raw).trim()
        const parsed = jsonText ? JSON.parse(jsonText) : { items: [] }
        const items = Array.isArray(parsed.items) ? parsed.items : (Array.isArray(parsed) ? parsed : [])
        return { header: header, items: items }
    }

    function registerResolvedRepo(resolvedPath, createdNew) {
        const normalized = resolvedPath.trim()
        const afterAction = createdNew ? "after_create_load" : "after_import_load"

        for (let i = 0; i < lists.length; i++) {
            if (lists[i].repoPath === normalized) {
                persistRegistry(lists, lists[i].id, afterAction)
                return
            }
        }

        const entry = {
            id: Date.now().toString() + "-" + Math.random().toString(36).slice(2, 6),
            name: folderDisplayName(normalized),
            repoPath: normalized
        }
        const nextLists = lists.concat([entry])
        persistRegistry(nextLists, entry.id, afterAction)
    }

    function handleCommandResult(action, exitCode, stdout, stderr) {
        isBusy = false
        const savedPendingPath = pendingPath
        const savedAfterAction = pendingAfterSaveAction
        pendingAction = ""
        pendingPath = ""
        pendingAfterSaveAction = ""

        if (action === "load_registry") {
            if (exitCode !== 0) {
                statusMessage = i18n("Failed to read lists: %1", stderr)
                return
            }
            let reg
            try {
                reg = JSON.parse(stdout)
            } catch (e) {
                statusMessage = i18n("Corrupt lists.json: %1", e.message)
                return
            }
            lists = Array.isArray(reg.lists) ? reg.lists : []
            activeListId = reg.activeId || (lists.length > 0 ? lists[0].id : "")
            loadActiveTodos()

        } else if (action === "create_repo") {
            if (exitCode !== 0) {
                statusMessage = i18n("Create failed: %1", stderr || i18n("Could not initialize repo"))
                return
            }
            registerResolvedRepo(stdout || savedPendingPath, true)

        } else if (action === "import_repo") {
            if (exitCode !== 0) {
                statusMessage = i18n("Import failed: %1", stderr || i18n("Invalid Git repository"))
                return
            }
            registerResolvedRepo(stdout || savedPendingPath, false)

        } else if (action === "save_registry") {
            if (exitCode !== 0) {
                statusMessage = i18n("Could not save selection: %1", stderr)
                return
            }
            if (savedAfterAction === "after_create_load") {
                statusMessage = i18n("Created repo (add a remote)")
                loadActiveTodos()
            } else if (savedAfterAction === "after_remove_list") {
                if (!currentList()) {
                    todos = []
                    statusMessage = i18n("Removed list from widget (folder untouched)")
                } else {
                    statusMessage = i18n("Removed list from widget (folder untouched)")
                    loadActiveTodos()
                }
            } else if (savedAfterAction === "after_import_load" || savedAfterAction === "select_list_load") {
                loadActiveTodos()
            }

        } else if (action === "load_todos") {
            if (exitCode !== 0) {
                todos = []
                statusMessage = stderr || i18n("Could not load todos")
                return
            }
            try {
                const res = parseTodosPayload(stdout)
                todos = res.items
                if (statusMessage !== i18n("Created repo (add a remote)") &&
                    statusMessage !== i18n("Removed list from widget (folder untouched)")) {
                    const hasRemote = res.header.indexOf("REMOTE=1") !== -1
                    statusMessage = hasRemote
                        ? i18n("%1 tasks", todos.length)
                        : i18n("%1 tasks · local only (add a remote)", todos.length)
                }
            } catch (e) {
                statusMessage = i18n("Invalid todos.json: %1", e.message)
            }

        } else if (action === "save_todos") {
            if (exitCode !== 0) {
                statusMessage = i18n("Save failed: %1", stderr)
            }

        } else if (action === "sync_todos") {
            if (exitCode !== 0) {
                statusMessage = i18n("Sync failed: %1", stderr || i18n("Git error"))
                return
            }
            try {
                const res = parseTodosPayload(stdout)
                todos = res.items
                const pushed = res.header.indexOf("SYNCED=1") !== -1
                statusMessage = pushed
                    ? i18n("Synced at %1", Qt.formatTime(new Date(), "hh:mm:ss"))
                    : i18n("Committed locally · no remote configured (add a remote)")
            } catch (e) {
                statusMessage = i18n("Sync parse error: %1", e.message)
            }
        }
    }

    function addTodo(text) {
        const trimmed = text.trim()
        if (!trimmed || isBusy || !currentList()) return
        const item = {
            id: Date.now().toString() + "-" + Math.random().toString(36).slice(2, 6),
            text: trimmed,
            done: false,
            updatedAt: new Date().toISOString()
        }
        saveTodos([item].concat(todos))
    }

    function toggleTodo(id, checked) {
        if (isBusy || !currentList()) return
        const next = todos.map(function(item) {
            if (item.id === id) {
                return {
                    id: item.id,
                    text: item.text,
                    done: checked,
                    updatedAt: new Date().toISOString()
                }
            }
            return item
        })
        saveTodos(next)
    }

    function removeTodo(id) {
        if (isBusy || !currentList()) return
        saveTodos(todos.filter(function(item) { return item.id !== id }))
    }

    Component.onCompleted: loadRegistry()

    fullRepresentation: ColumnLayout {
        id: mainLayout
        Layout.minimumWidth: Kirigami.Units.gridUnit * 22
        Layout.minimumHeight: Kirigami.Units.gridUnit * 24
        Layout.preferredWidth: Kirigami.Units.gridUnit * 26
        Layout.preferredHeight: Kirigami.Units.gridUnit * 32
        spacing: Kirigami.Units.smallSpacing

        property bool showRepoPanel: false
        property string repoInputText: ""

        FolderDialog {
            id: dirPicker
            title: i18n("Select Directory")
            onAccepted: {
                const chosen = selectedFolder.toString().replace(/^file:\/\//, "")
                dirField.text = chosen
                mainLayout.repoInputText = chosen
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing

            PlasmaComponents.ComboBox {
                id: listDropdown
                Layout.fillWidth: true
                enabled: !isBusy && lists.length > 0
                textRole: "name"
                model: lists
                currentIndex: currentIndexInLists()
                displayText: lists.length > 0 ? currentText : i18n("No lists")
                onActivated: function(index) {
                    if (index >= 0 && index < lists.length) {
                        const chosen = lists[index]
                        if (chosen.id !== activeListId) {
                            persistRegistry(lists, chosen.id, "select_list_load")
                        }
                    }
                }
            }

            PlasmaComponents.ToolButton {
                icon.name: "edit-delete"
                text: i18n("Remove selected list from widget")
                display: PlasmaComponents.AbstractButton.IconOnly
                enabled: !isBusy && lists.length > 0 && currentList() !== null
                onClicked: removeActiveListFromRegistry()
            }

            PlasmaComponents.Button {
                text: i18n("Create/Import")
                checkable: true
                checked: mainLayout.showRepoPanel
                enabled: !isBusy
                onClicked: mainLayout.showRepoPanel = !mainLayout.showRepoPanel
            }

            PlasmaComponents.Button {
                text: isBusy ? i18n("Syncing…") : i18n("Sync")
                icon.name: "vcs-update-required"
                enabled: !isBusy && lists.length > 0
                onClicked: syncActiveList()
            }
        }

        PlasmaComponents.Label {
            Layout.fillWidth: true
            text: statusMessage
            opacity: 0.78
            font.pointSize: Kirigami.Theme.smallFont.pointSize
            elide: Text.ElideRight
        }

        Kirigami.Card {
            visible: mainLayout.showRepoPanel
            Layout.fillWidth: true

            contentItem: ColumnLayout {
                spacing: Kirigami.Units.smallSpacing

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Kirigami.Units.smallSpacing

                    PlasmaComponents.TextField {
                        id: dirField
                        Layout.fillWidth: true
                        placeholderText: i18n("Directory path (e.g. ~/todo-work)")
                        enabled: !isBusy
                        onTextChanged: mainLayout.repoInputText = text
                    }

                    PlasmaComponents.ToolButton {
                        icon.name: "document-open-folder"
                        text: i18n("Browse")
                        display: PlasmaComponents.AbstractButton.IconOnly
                        enabled: !isBusy
                        onClicked: dirPicker.open()
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Kirigami.Units.smallSpacing

                    PlasmaComponents.Button {
                        Layout.fillWidth: true
                        text: i18n("Create")
                        icon.name: "list-add"
                        enabled: !isBusy && mainLayout.repoInputText.trim().length > 0
                        onClicked: {
                            const target = mainLayout.repoInputText.trim()
                            mainLayout.showRepoPanel = false
                            createRepoAt(target)
                        }
                    }

                    PlasmaComponents.Button {
                        Layout.fillWidth: true
                        text: i18n("Import")
                        icon.name: "document-import"
                        enabled: !isBusy && mainLayout.repoInputText.trim().length > 0
                        onClicked: {
                            const target = mainLayout.repoInputText.trim()
                            mainLayout.showRepoPanel = false
                            importRepoAt(target)
                        }
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing

            PlasmaComponents.TextField {
                id: newTodoField
                Layout.fillWidth: true
                placeholderText: i18n("Add a task…")
                enabled: !isBusy && lists.length > 0
                onAccepted: {
                    if (text.trim().length > 0) {
                        addTodo(text)
                        text = ""
                    }
                }
            }

            PlasmaComponents.Button {
                text: i18n("Add")
                icon.name: "list-add"
                enabled: !isBusy && lists.length > 0 && newTodoField.text.trim().length > 0
                onClicked: {
                    addTodo(newTodoField.text)
                    newTodoField.text = ""
                    newTodoField.forceActiveFocus()
                }
            }
        }

        PlasmaComponents.ScrollView {
            Layout.fillWidth: true
            Layout.fillHeight: true

            ListView {
                id: todoListView
                model: todos
                clip: true
                spacing: Kirigami.Units.smallSpacing / 2

                delegate: RowLayout {
                    width: todoListView.width
                    spacing: Kirigami.Units.smallSpacing

                    PlasmaComponents.CheckBox {
                        Layout.fillWidth: true
                        checked: Boolean(modelData.done)
                        text: modelData.text
                        enabled: !isBusy
                        onToggled: toggleTodo(modelData.id, checked)
                        font.strikeout: Boolean(modelData.done)
                        opacity: modelData.done ? 0.65 : 1.0
                    }

                    PlasmaComponents.ToolButton {
                        icon.name: "edit-delete"
                        display: PlasmaComponents.AbstractButton.IconOnly
                        text: i18n("Delete")
                        enabled: !isBusy
                        onClicked: removeTodo(modelData.id)
                    }
                }
            }
        }
    }
}
