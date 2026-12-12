import Foundation

/// What a player is playing.
struct Track: Equatable {
    var title: String
    var artist: String
    var album: String
    var artwork: Artwork?

    enum Artwork: Equatable {
        case image(Data)
        case url(URL)
    }

    /// "Artist — Album", leaving out what's missing.
    var subtitle: String {
        [artist, album].filter { !$0.isEmpty }.joined(separator: " — ")
    }
}

enum PlaybackState: Equatable {
    case playing
    case paused
    case stopped
}
