import QtQuick
import QtQuick.Controls

Item {
  id: root
  property var graphite
  property string current: "today"
  property bool light: false
  signal navigate(string destination)
  height: 76
  Rectangle { anchors.centerIn: parent; width: Math.min(parent.width - 32, 430); height: 62; radius: 31; color: root.light ? graphite.paper : graphite.night; border.color: root.light ? graphite.line : "#33383a"; border.width: 1
    Row { anchors.fill: parent; anchors.margins: 5; spacing: 2
      Repeater { model: [{id:"today", label:"Today", icon:"⌂"}, {id:"map", label:"Map", icon:"⌖"}, {id:"sync", label:"Sync", icon:"↻"}, {id:"me", label:"Me", icon:"●"}]
        delegate: Button { required property var modelData; width: (parent.width - 6) / 4; height: parent.height; flat: true; padding: 0
          background: Rectangle { radius: 25; color: root.current === modelData.id ? (root.light ? "#eef0ed" : "#303633") : "transparent" }
          contentItem: Row { spacing: 7; anchors.centerIn: parent
            Text { text: modelData.icon; color: root.light ? (root.current === modelData.id ? graphite.leafDeep : graphite.muted) : (root.current === modelData.id ? graphite.leaf : graphite.nightMuted); font.pixelSize: 18; anchors.verticalCenter: parent.verticalCenter }
            Text { text: modelData.label; color: root.light ? graphite.ink : (root.current === modelData.id ? graphite.nightInk : graphite.nightMuted); font.pixelSize: 13; font.bold: root.current === modelData.id; anchors.verticalCenter: parent.verticalCenter }
          }
          onClicked: root.navigate(modelData.id)
        }
      }
    }
  }
}
