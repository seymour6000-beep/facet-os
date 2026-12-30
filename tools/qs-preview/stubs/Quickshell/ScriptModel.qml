import QtQuick
// Keeps a row for each value while it's in the list, as Quickshell's does.
ListModel {
    id: m
    dynamicRoles: true
    property var values: []
    property var have: []
    onValuesChanged: sync()
    function sync() {
        var h = have.slice(), v = values || [];
        for (var i = h.length - 1; i >= 0; i--) if (v.indexOf(h[i]) < 0) { m.remove(i); h.splice(i, 1); }
        for (var k = 0; k < v.length; k++) {
            var at = h.indexOf(v[k]);
            if (at < 0) { m.insert(k, { modelData: v[k] }); h.splice(k, 0, v[k]); }
            else if (at !== k) { m.move(at, k, 1); h.splice(k, 0, h.splice(at, 1)[0]); }
        }
        have = h;
    }
}
