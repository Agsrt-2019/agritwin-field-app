import QtQuick
import QtQuick.Controls

Item {
  id: root
  property var metrics: Metrics {}
  property var graphite
  property string current: "today"
  property bool light: false
  signal navigate(string destination)
  height: 62
  Rectangle { anchors.centerIn: parent; width: Math.min(parent.width - 32, 430); height: 62; radius: 31; color: root.light ? graphite.paper : graphite.night; border.color: root.light ? graphite.line : "#33383a"; border.width: 1
    Row { anchors.fill: parent; anchors.margins: 5; spacing: 2
      Repeater { model: [{id:"today", label:"Today", icon:"ic_list_black_24dp.svg"}, {id:"map", label:"Map", icon:"ic_map_white_24dp.svg"}, {id:"sync", label:"Sync", icon:"ic_cloud_synchronize_24dp.svg"}, {id:"me", label:"Me", icon:"ic_group_18dp.svg"}]
        delegate: Button { required property var modelData; width: (parent.width - 6) / 4; height: parent.height; flat: true; padding: 0
          background: Rectangle { anchors.fill: parent; anchors.margins: 2; radius: 25; color: root.current === modelData.id ? (root.light ? "#eef0ed" : "#303633") : "transparent" }
          contentItem: Item { Column { spacing: 3; anchors.centerIn: parent
            Image { width: 19; height: 19; source: "icons/" + modelData.icon.replace('.svg', root.light ? '_dark.svg' : '.svg'); sourceSize.width: 19 * Screen.devicePixelRatio; sourceSize.height: 19 * Screen.devicePixelRatio; opacity: root.current === modelData.id ? 1 : 0.82; anchors.horizontalCenter: parent.horizontalCenter }
            Text { text: modelData.label; color: root.light ? graphite.ink : (root.current === modelData.id ? graphite.nightInk : graphite.nightMuted); font.pixelSize: 11; font.bold: root.current === modelData.id; anchors.horizontalCenter: parent.horizontalCenter }
          } }
          onClicked: root.navigate(modelData.id)
        }
      }
    }
  }
}
