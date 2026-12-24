import QtQuick
QtObject { property string path: ""; readonly property bool isRegistered: true; readonly property bool isActive: false; property var flow: null; signal authenticationRequestStarted() }
