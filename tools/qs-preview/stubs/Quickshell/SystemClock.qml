import QtQuick
QtObject {
    enum Precision { Hours, Minutes, Seconds }
    property int precision
    property date date: PreviewEnv.now()
    property int hours: date.getHours()
    property int minutes: date.getMinutes()
    property int seconds: date.getSeconds()
}
