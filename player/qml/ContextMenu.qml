import QtQuick
import QtQuick.Controls.Basic
import FluentUI

// Right-click context menu (mirrors the reference PlayerContextMenu, minus
// Anime4K): reload, screenshot, scaling mode, stats overlay, shortcut guide.
// Actions that open panels are exposed as signals for Main.qml.
FluMenu {
    id: menu

    property var player

    signal shortcutGuideRequested()
    signal settingsRequested()
    signal playlistRequested()
    signal subtitleStyleRequested()
    signal skipSettingsRequested()

    width: 224
    modal: true
    dim: false

    function showAt(x, y) {
        var w = menu.parent ? menu.parent.width : 0
        var h = menu.parent ? menu.parent.height : 0
        menu.x = Math.max(8, Math.min(x, w - menu.width - 8))
        menu.y = Math.max(8, Math.min(y, h - menu.implicitHeight - 8))
        menu.open()
    }

    FluMenuItem {
        text: qsTr("重新加载")
        onTriggered: session.reload()
    }
    FluMenuItem {
        text: qsTr("截图")
        onTriggered: if (menu.player) menu.player.takeScreenshot(session.mediaTitle)
    }
    FluMenuSeparator {}

    FluMenu {
        title: qsTr("缩放模式")
        FluMenuItem {
            text: qsTr("适应")
            checkable: true
            checked: menu.player && menu.player.videoAspect === 0
            onTriggered: menu.player.videoAspect = 0
        }
        FluMenuItem {
            text: qsTr("拉伸")
            checkable: true
            checked: menu.player && menu.player.videoAspect === 1
            onTriggered: menu.player.videoAspect = 1
        }
        FluMenuItem {
            text: qsTr("裁剪")
            checkable: true
            checked: menu.player && menu.player.videoAspect === 2
            onTriggered: menu.player.videoAspect = 2
        }
    }

    // Server routes (reference ServerRoutingMenu). A submenu cannot be
    // hidden with `visible` (that opens the popup), so it is only created
    // when the shell sent more than one address for this server.
    Component {
        id: routeMenuComponent
        FluMenu {
            id: routeMenu
            title: qsTr("服务器线路")
            width: 260
            Instantiator {
                model: session.serverRoutes
                delegate: FluMenuItem {
                    required property int index
                    required property var modelData
                    checkable: true
                    checked: modelData.id === session.currentRouteId
                    text: modelData.name !== "" ? modelData.name
                        : (modelData.id === "" ? qsTr("主地址") : modelData.url)
                    onTriggered: session.switchRoute(index)
                }
                onObjectAdded: (index, object) => routeMenu.insertItem(index, object)
                onObjectRemoved: (index, object) => routeMenu.removeItem(object)
            }
        }
    }
    Component.onCompleted: {
        if (session.serverRoutes.length > 1) {
            var submenu = routeMenuComponent.createObject(menu)
            var index = menu.count
            for (var i = 0; i < menu.count; ++i) {
                if (menu.itemAt(i) === playlistItem) { index = i; break }
            }
            menu.insertMenu(index, submenu)
        }
    }
    FluMenuItem {
        id: playlistItem
        visible: session.playlist.count > 1
        height: visible ? implicitHeight : 0
        text: qsTr("剧集列表")
        onTriggered: menu.playlistRequested()
    }
    FluMenuItem {
        visible: session.skip && session.skip.canConfigure
        height: visible ? implicitHeight : 0
        text: qsTr("跳过片头片尾")
        onTriggered: menu.skipSettingsRequested()
    }
    FluMenuItem {
        text: qsTr("字幕样式")
        onTriggered: menu.subtitleStyleRequested()
    }
    FluMenuItem {
        text: qsTr("播放设置")
        onTriggered: menu.settingsRequested()
    }
    FluMenuSeparator {}
    FluMenuItem {
        text: qsTr("统计信息")
        onTriggered: if (menu.player) menu.player.toggleStats()
    }
    FluMenuItem {
        text: qsTr("快捷键")
        onTriggered: menu.shortcutGuideRequested()
    }
}
