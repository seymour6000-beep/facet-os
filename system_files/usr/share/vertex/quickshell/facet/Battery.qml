pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Services.UPower
import "lib/logic.js" as Logic

// Laptop battery (hidden automatically on desktop PCs).
Singleton {
    readonly property var dev: UPower.displayDevice
    readonly property bool present: !!dev && dev.isLaptopBattery === true
    readonly property int percent: present ? Logic.percent(dev.percentage) : 0
    readonly property bool charging: present && dev.state === UPowerDeviceState.Charging
    readonly property string icon: Logic.batteryIcon(percent, charging)
}
