import QtQuick
// Stand-in for ContainmentLayoutManager.AppletsLayout. positionItem() keeps an
// item where it is unless it overlaps another item, in which case it moves it
// to the right of that item (roughly what the real grid does).
Item {
    property string configKey: "ItemGeometries-1920x1080"
    property bool relayoutLock: false
    property var placeHolder: null
    property int saveCount: 0
    property var released: []
    width: 1920; height: 1080

    function releaseSpace(item) { released = released.concat([item]); }
    function save() { saveCount++; }
    function positionItem(item) {
        released = released.filter(i => i !== item);
        for (let i = 0; i < children.length; ++i) {
            const o = children[i];
            if (o === item || released.indexOf(o) !== -1 || o.editModeCondition === undefined) continue;
            if (o.x < item.x + item.width && item.x < o.x + o.width && o.y < item.y + item.height && item.y < o.y + o.height) {
                item.x = o.x + o.width;
            }
        }
    }
}
