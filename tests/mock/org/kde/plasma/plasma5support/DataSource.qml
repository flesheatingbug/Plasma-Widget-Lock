import QtQuick
// Stand-in for Plasma5Support.DataSource (executable engine).
QtObject {
    property string engine
    property var connectedSources: []
    signal newData(string sourceName, var data)
    function connectSource(s) { if (connectedSources.indexOf(s) === -1) connectedSources = connectedSources.concat([s]); }
    function disconnectSource(s) { connectedSources = connectedSources.filter(x => x !== s); }
    // Test helper: pretend the command finished.
    function finish(stdout, exitCode) {
        const pending = connectedSources.slice();
        for (const s of pending) newData(s, { "exit code": exitCode, "stdout": stdout });
    }
    Component.onCompleted: Registry.sources = Registry.sources.concat([this])
}
