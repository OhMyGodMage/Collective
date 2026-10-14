import QtQuick
import "music" as Music

// Stable Stage entrypoint. Music implementation lives in the feature-owned
// stage/music domain so Stage can keep growing without turning into a native
// plugin or one monolithic QML file.
Music.MusicExperience {
}
