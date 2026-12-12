import QtQuick
import QtQuick.Controls

Item {
  id: root
  property var metrics: Metrics {}
  property var graphite
  property string errorText: ''
  property bool busy: false
  property string endpoint: ''
  property string initialUsername: ''
  property double safeTop: 0
  property double safeBottom: 0
  property var onSignedIn
  signal signInRequested(string username, string password)
  Rectangle { anchors.fill: parent; color: graphite.night
    MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onPressed: mouse.accepted = true }
  }
  Repeater { model: 35
    delegate: Rectangle {
      required property int index
      property int col: index % 7
      property int row: Math.floor(index / 7)
      width: 28; height: 28; radius: 9
      x: 20 + col * ((parent.width - 40) / 7); y: 20 + row * 94
      color: index % 5 === 0 ? "#193d28" : "#171b1e"
      border.color: index % 5 === 0 ? "#235a37" : "#202529"
      opacity: index % 5 === 0 ? 0.54 : 0.38
      SequentialAnimation on opacity { loops: Animation.Infinite; running: index % 5 === 0; NumberAnimation { to: 0.24; duration: 4200 + (index % 3) * 700 } NumberAnimation { to: 0.58; duration: 4200 + (index % 3) * 700 } }
    }
  }
  Flickable { id: signInScroll; objectName: 'signInFlickable'; anchors.fill: parent; contentHeight: form.implicitHeight + 60 + root.safeTop + root.safeBottom; clip: true; interactive: true; boundsBehavior: Flickable.StopAtBounds
    Column { id: form; width: Math.min(parent.width - root.metrics.screenMargin * 2, 430); anchors.horizontalCenter: parent.horizontalCenter; topPadding: root.safeTop + 20; bottomPadding: root.safeBottom + 20; spacing: 17
      Item { width: 120; height: 120; anchors.horizontalCenter: parent.horizontalCenter
        Rectangle { anchors.fill: parent; radius: 60; color: graphite.leaf; opacity: 0.08 }
        Image { anchors.fill: parent; source: 'logo.svg'; sourceSize.width: 360; sourceSize.height: 360; fillMode: Image.PreserveAspectFit; smooth: true }
      }
      Text { text: 'AgriTwin'; color: graphite.nightInk; font.pixelSize: 40; font.bold: true; font.family: graphite.fontFamily; anchors.horizontalCenter: parent.horizontalCenter }
      Text { text: 'Field work, made clear.'; color: graphite.nightMuted; font.pixelSize: 16; anchors.horizontalCenter: parent.horizontalCenter }
      Rectangle { width: parent.width; height: card.implicitHeight + 42; radius: 28; color: graphite.night2; border.color: graphite.nightLine
        Column { id: card; anchors.fill: parent; anchors.margins: 21; spacing: root.metrics.cardGap
          Text { text: 'SIGN IN'; color: graphite.nightMuted; font.pixelSize: 11; font.letterSpacing: 1.5; font.bold: true }
          TextField { id: username; width: parent.width; height: 54; placeholderText: 'Username or email'; color: graphite.nightInk; placeholderTextColor: graphite.nightMuted; leftPadding: 15; background: Rectangle { color: graphite.night3; radius: 15; border.color: username.activeFocus ? graphite.leafDeep : graphite.nightLine } }
          Row { width: parent.width; height: 54; spacing: 4
            TextField { id: password; width: parent.width - reveal.width - 4; height: 54; placeholderText: 'Password'; echoMode: reveal.checked ? TextInput.Normal : TextInput.Password; color: graphite.nightInk; placeholderTextColor: graphite.nightMuted; leftPadding: 15; onAccepted: root.signInRequested(username.text, text); background: Rectangle { color: graphite.night3; radius: 15; border.color: password.activeFocus ? graphite.leafDeep : graphite.nightLine } }
            Button { id: reveal; width: 58; height: 54; text: reveal.checked ? 'Hide' : 'Show'; checkable: true
              background: Rectangle { color: graphite.night3; radius: 15 }
              contentItem: Text { text: reveal.text; color: graphite.nightMuted; font.pixelSize: 12; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter } }
          }
          Text { visible: root.errorText.length > 0; text: root.errorText; color: graphite.coral; wrapMode: Text.Wrap; width: parent.width }
          Button { width: parent.width; height: 54; text: root.busy ? 'Signing in…' : 'Sign in'; enabled: !root.busy && username.text.length > 0 && password.text.length > 0
            background: Rectangle { radius: 27; color: parent.enabled ? graphite.leaf : '#53775e' }
            contentItem: Text { text: parent.text; color: graphite.night; font.pixelSize: 16; font.bold: true; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
            onClicked: root.signInRequested(username.text, password.text)
          }
        }
      }
      Text { text: 'BY AGSRT'; color: '#747b7d'; font.pixelSize: 10; font.letterSpacing: 2; anchors.horizontalCenter: parent.horizontalCenter }
    }
  }
  Component.onCompleted: username.text = root.initialUsername
  onVisibleChanged: if (visible && !username.text.length) username.text = root.initialUsername
  Connections { target: Qt.inputMethod; function onVisibleChanged() { if (Qt.inputMethod.visible) signInScroll.contentY = Math.max(0, signInScroll.contentHeight - signInScroll.height); } }
}
