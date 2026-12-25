import QtQuick
import QtQuick.Layouts

// 5.3: app cards in as many columns as fit.
Grid {
    id: grid
    property var store: null
    property var apps: []
    Layout.fillWidth: true
    columns: Math.max(1, Math.floor((width + 12) / 300))
    columnSpacing: 12
    rowSpacing: 12
    Repeater {
        model: grid.apps
        delegate: AppCard {
            required property var modelData
            width: Math.floor((grid.width - (grid.columns - 1) * 12) / grid.columns)
            app: modelData
            have: grid.store.has(modelData.id)
            job: grid.store.jobs[modelData.id] || null
            onHit: grid.store.showApp(modelData.id)
        }
    }
}
