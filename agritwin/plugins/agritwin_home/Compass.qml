import QtQuick
import "field_logic.js" as FieldLogic

// A compass: the dial turns as the phone turns, so N always points to north. The mark at the top is where the phone points.
Item {
  id: root
  property var graphite
  property var positionSource: null
  property real targetBearing: NaN // degrees from north to the tree or division; NaN hides the green marker
  property real heading: NaN
  property real dialRotation: 0
  readonly property int shownHeading: ((Math.round(-root.dialRotation) % 360) + 360) % 360
  signal clicked()
  width: 88; height: 88
  Accessible.role: Accessible.Button
  Accessible.name: 'Compass'

  function readHeading() {
    var source = root.positionSource;
    if (!source) return NaN;
    var orientation = source.orientation === undefined || source.orientation === null ? NaN : Number(source.orientation);
    if (isFinite(orientation) && orientation >= 0 && orientation <= 360) return orientation % 360;
    // Phones without a compass sensor: the walking direction is the next best thing.
    var info = source.positionInformation;
    if (info && info.directionValid && info.speedValid && Number(info.speed) >= 0.7 && isFinite(Number(info.direction))) return Number(info.direction) % 360;
    return NaN;
  }
  function turn() {
    root.heading = root.readHeading();
    var next = FieldLogic.smoothAngle(root.dialRotation, isFinite(root.heading) ? -root.heading : 0, 0.22, 1);
    if (next !== root.dialRotation) root.dialRotation = next;
  }
  Timer { interval: 60; repeat: true; running: root.visible; onTriggered: root.turn() }

  Rectangle { anchors.fill: parent; radius: width / 2; color: root.graphite.night; border.width: 2; border.color: root.graphite.nightLine }
  Item {
    objectName: 'compassDial'; anchors.fill: parent; rotation: root.dialRotation
    Canvas {
      anchors.fill: parent; renderTarget: Canvas.Image
      onPaint: {
        var c = getContext('2d'), middle = width / 2, rim = middle - 4;
        c.clearRect(0, 0, width, height);
        for (var degrees = 0; degrees < 360; degrees += 15) {
          var angle = (degrees - 90) * Math.PI / 180, length = degrees % 45 === 0 ? 7 : 4;
          c.beginPath(); c.moveTo(middle + Math.cos(angle) * rim, middle + Math.sin(angle) * rim);
          c.lineTo(middle + Math.cos(angle) * (rim - length), middle + Math.sin(angle) * (rim - length));
          c.strokeStyle = degrees === 0 ? String(root.graphite.coral) : String(root.graphite.nightMuted); c.lineWidth = degrees % 45 === 0 ? 2 : 1; c.stroke();
        }
      }
    }
    Repeater {
      model: ['N', 'E', 'S', 'W']
      delegate: Item {
        required property int index
        required property string modelData
        anchors.fill: parent; rotation: index * 90
        Text { anchors.horizontalCenter: parent.horizontalCenter; y: 10; text: modelData; color: index === 0 ? root.graphite.coral : root.graphite.nightInk; font.pixelSize: 12; font.bold: true }
      }
    }
    Item {
      objectName: 'compassTarget'; anchors.fill: parent; visible: isFinite(root.targetBearing); rotation: isFinite(root.targetBearing) ? root.targetBearing : 0
      Canvas {
        anchors.horizontalCenter: parent.horizontalCenter; y: -6; width: 16; height: 18; renderTarget: Canvas.Image
        onPaint: {
          var c = getContext('2d'); c.clearRect(0, 0, width, height);
          c.beginPath(); c.moveTo(8, 1); c.lineTo(14.5, 16); c.lineTo(8, 13); c.lineTo(1.5, 16); c.closePath();
          c.fillStyle = String(root.graphite.leaf); c.fill(); c.strokeStyle = String(root.graphite.night); c.lineWidth = 1.5; c.stroke();
        }
      }
    }
  }
  Rectangle { anchors.horizontalCenter: parent.horizontalCenter; y: 0; width: 3; height: 10; radius: 1; color: root.graphite.nightInk }
  Column {
    anchors.centerIn: parent
    Text { objectName: 'compassHeading'; anchors.horizontalCenter: parent.horizontalCenter; text: isFinite(root.heading) ? root.shownHeading + '°' : '–'; color: root.graphite.nightInk; font.pixelSize: 14; font.bold: true }
    Text { objectName: 'compassName'; anchors.horizontalCenter: parent.horizontalCenter; visible: isFinite(root.heading); text: ['N','NE','E','SE','S','SW','W','NW'][Math.round(root.shownHeading / 45) % 8]; color: root.graphite.nightMuted; font.pixelSize: 10; font.bold: true }
  }
  MouseArea { objectName: 'compassTouch'; anchors.fill: parent; onClicked: root.clicked() }
}
