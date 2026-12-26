import Foundation

/// Lagu dari HP disalin ke folder Documents aplikasi, supaya tetap bisa diputar kapan saja.
@MainActor
final class LocalLibrary: ObservableObject {
    @Published private(set) var songs: [Song] = []

    private let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    private let extensions: Set<String> = ["mp3", "m4a", "aac", "wav", "aif", "aiff", "flac", "caf"]

    init() { reload() }

    func reload() {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        songs = files
            .filter { extensions.contains($0.pathExtension.lowercased()) }
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
            .map { Song(title: $0.deletingPathExtension().lastPathComponent, artist: "File di HP", source: .file($0)) }
    }

    func importFiles(_ urls: [URL]) {
        for url in urls {
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            let target = folder.appendingPathComponent(url.lastPathComponent)
            if !FileManager.default.fileExists(atPath: target.path) {
                try? FileManager.default.copyItem(at: url, to: target)
            }
        }
        reload()
    }

    func delete(at offsets: IndexSet) {
        for i in offsets {
            if case .file(let url) = songs[i].source { try? FileManager.default.removeItem(at: url) }
        }
        reload()
    }
}
