pragma Singleton
import QtQuick
// Test helper: every mock DataSource registers here so tests can feed it data.
QtObject { property var sources: [] }
