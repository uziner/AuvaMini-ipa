import Foundation

struct Song: Identifiable, Equatable {
    enum Source: Equatable {
        case youtube(videoId: String)
        case file(URL)
    }

    /// Unik per entri antrean, jadi lagu yang sama boleh masuk dua kali.
    var id = UUID()
    let title: String
    let artist: String
    let source: Source
    var artwork: URL? = nil
    var duration: Double? = nil

    func copy() -> Song {
        var song = self
        song.id = UUID()
        return song
    }
}
