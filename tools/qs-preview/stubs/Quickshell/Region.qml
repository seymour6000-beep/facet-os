import QtQuick
QtObject {
    property Item item
    property int x; property int y; property int width; property int height
    property int radius; property int topLeftRadius; property int topRightRadius; property int bottomLeftRadius; property int bottomRightRadius
    default property list<QtObject> regions
}
