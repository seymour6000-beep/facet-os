pragma Singleton
import QtQuick
QtObject {
    property QtObject applications: QtObject { property var values: PreviewEnv.apps() }
    function heuristicLookup(n) { return null; }
}
