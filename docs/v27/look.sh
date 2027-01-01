#!/bin/bash
# look.sh name theme accent lean start|desk
cd /home/claude/look; export PYTHONDONTWRITEBYTECODE=1 VP_APPS=real VP_THEME=$2 VP_ACCENT=$3 VP_LEAN=$4 VP_BG=/tmp/p/$2.jpg
S='[[900,"Ui.launcherOpen=true"]]'; [ "$5" = desk ] && S='[[900,"1"]]'; echo "$S" >/tmp/p/$1.json
sed -i "s/leanBy: .*/leanBy: $4/" system_files/usr/share/vertex/quickshell/facet/Theme.qml
timeout 90 xvfb-run -a -s "-screen 0 3440x1440x24" python3 tools/qs-preview/preview.py /tmp/p/$1.png "Item { anchors.fill: parent; Launcher{} Taskbar { id: tb; screen: Quickshell.screens[0] } }" /tmp/p/$1.json 2>&1 | grep -E "QMLWARN|FAILED|Error" | sort | uniq -c | head -5
