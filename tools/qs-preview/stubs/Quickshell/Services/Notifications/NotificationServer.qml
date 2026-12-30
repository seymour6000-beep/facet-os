import QtQuick
QtObject {
    property bool keepOnReload
    property bool actionsSupported
    property bool inlineReplySupported
    property var extraHints
    property bool bodySupported
    property bool bodyMarkupSupported
    property bool imageSupported
    property bool persistenceSupported
    signal notification(var n)
}
