import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents

Kirigami.ScrollablePage {
    property alias cfg_repoPath: repoPathField.text
    property alias cfg_remoteName: remoteNameField.text
    property alias cfg_branchName: branchNameField.text

    Kirigami.FormLayout {
        PlasmaComponents.TextField {
            id: repoPathField
            Kirigami.FormData.label: i18n("Repository path:")
            placeholderText: "~/Documents/plasma-git-todo"
        }

        PlasmaComponents.TextField {
            id: remoteNameField
            Kirigami.FormData.label: i18n("Remote:")
            placeholderText: "origin"
        }

        PlasmaComponents.TextField {
            id: branchNameField
            Kirigami.FormData.label: i18n("Branch:")
            placeholderText: "main"
        }
    }
}
