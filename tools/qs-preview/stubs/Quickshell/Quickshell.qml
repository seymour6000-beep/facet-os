pragma Singleton
import QtQuick
QtObject {
    function env(n) { return PreviewEnv.env(n); }
    function execDetached(argv) { PreviewEnv.log("exec " + JSON.stringify(argv)); }
    function iconPath(name, check) { return PreviewEnv.iconPath(name); }
    property var screens: [{ name: "DP-1", width: PreviewEnv.screenW, height: PreviewEnv.screenH, x: 0, y: 0 }]
}
