import QtQuick

// Locate and zoom, stacked or side by side.
Item {
  id: root
  property var graphite
  property var metrics: Metrics {}
  property bool horizontal: false
  readonly property int step: metrics.touch + metrics.cardGap
  readonly property int stackedHeight: step * 2 + metrics.touch
  signal pressed(string action)
  objectName: 'mapButtons'
  implicitWidth: horizontal ? stackedHeight : metrics.touch
  implicitHeight: horizontal ? metrics.touch : stackedHeight

  Repeater {
    model: [
      { action: 'locate', glyph: '◎', name: 'Show my position' },
      { action: 'in', glyph: '+', name: 'Zoom in' },
      { action: 'out', glyph: '−', name: 'Zoom out' }
    ]
    delegate: Rectangle {
      required property int index
      required property var modelData
      objectName: 'mapButton_' + modelData.action
      x: root.horizontal ? index * root.step : 0
      y: root.horizontal ? 0 : index * root.step
      width: root.metrics.touch; height: width; radius: width / 2
      color: root.graphite.night2; border.color: root.graphite.nightLine
      Accessible.role: Accessible.Button
      Accessible.name: modelData.name
      Text { anchors.centerIn: parent; text: modelData.glyph; color: root.graphite.nightInk; font.pixelSize: index === 0 ? 25 : 26; font.bold: true }
      MouseArea { anchors.fill: parent; onClicked: root.pressed(modelData.action) }
    }
  }
}
