import QtQuick
import QtQuick.Effects
Item { id: a
    SlantBox { id: cut; anchors.fill: parent; slant: 36; round: 8; color: "white"; visible: false; layer.enabled: true }
    Image { id: p; anchors.fill: parent; source: "file:///usr/share/wallpapers/AlloyRedRock/contents/images/3440x1440.jpg"; fillMode: Image.PreserveAspectCrop; visible: false; sourceSize.width: 600 }
    MultiEffect { anchors.fill: parent; source: p; maskEnabled: true; maskSource: cut; maskThresholdMin: 0.5; maskSpreadAtMin: 1 } }
