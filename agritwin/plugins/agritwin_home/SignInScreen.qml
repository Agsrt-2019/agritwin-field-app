import QtQuick
import QtQuick.Controls

Item {
  id: root
  property var graphite
  property string errorText: ''
  property bool busy: false
  property string endpoint: ''
  property var onSignedIn
  signal signInRequested(string username, string password)

  Rectangle { anchors.fill: parent; color: graphite.night }
  Column {
    width: Math.min(parent.width - 48, 420); anchors.centerIn: parent; spacing: 18
    Image { source: 'logo.svg'; width: 128; height: 128; sourceSize.width: 384; sourceSize.height: 384; fillMode: Image.PreserveAspectFit; smooth: true; anchors.horizontalCenter: parent.horizontalCenter }
    Text { text: 'AgriTwin'; color: graphite.nightInk; font.pixelSize: 34; font.bold: true; font.family: graphite.fontFamily; anchors.horizontalCenter: parent.horizontalCenter }
    Text { text: 'Field work, made clear.'; color: graphite.nightMuted; font.pixelSize: 16; anchors.horizontalCenter: parent.horizontalCenter }
    TextField { id: username; width: parent.width; placeholderText: 'Username or email'; color: graphite.nightInk; placeholderTextColor: graphite.nightMuted; background: Rectangle { color: graphite.night2; radius: graphite.radius } }
    TextField { id: password; width: parent.width; placeholderText: 'Password'; echoMode: TextInput.Password; color: graphite.nightInk; placeholderTextColor: graphite.nightMuted; background: Rectangle { color: graphite.night2; radius: graphite.radius }; onAccepted: root.signInRequested(username.text, text) }
    Text { visible: root.errorText.length > 0; text: root.errorText; color: graphite.coral; wrapMode: Text.Wrap; width: parent.width }
    Button { width: parent.width; text: root.busy ? 'Signing in…' : 'Sign in'; enabled: !root.busy && username.text.length > 0 && password.text.length > 0; onClicked: root.signInRequested(username.text, password.text) }
  }
}
