pragma Singleton
import QtQuick
QtObject { property QtObject displayDevice: QtObject { property bool isPresent: false; property bool isLaptopBattery: false; property real percentage: 0; property int state: 0; property bool ready: true } property bool onBattery: false }
