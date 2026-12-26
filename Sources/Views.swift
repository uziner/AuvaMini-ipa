import SwiftUI
import UniformTypeIdentifiers

struct RootView: View {
    var body: some View {
        TabView {
            withMiniPlayer(SearchView()).tabItem { Label("Cari", systemImage: "magnifyingglass") }
            withMiniPlayer(FilesView()).tabItem { Label("File", systemImage: "folder") }
            withMiniPlayer(QueueView()).tabItem { Label("Antrean", systemImage: "list.bullet") }
        }
    }

    private func withMiniPlayer(_ view: some View) -> some View {
        view.safeAreaInset(edge: .bottom) { MiniPlayer() }
    }
}

struct SongRow: View {
    let song: Song

    var body: some View {
        HStack {
            AsyncImage(url: song.artwork) { image in
                image.resizable().scaledToFill()
            } placeholder: {
                Image(systemName: "music.note")
            }
            .frame(width: 44, height: 44)
            .clipShape(RoundedRectangle(cornerRadius: 6))
            VStack(alignment: .leading) {
                Text(song.title).lineLimit(1)
                Text(song.artist).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
        }
        .contentShape(Rectangle())
    }
}

struct SearchView: View {
    @EnvironmentObject var player: Player
    @State private var query = ""
    @State private var results: [Song] = []
    @State private var message = "Cari lagu di YouTube Music"
    @State private var task: Task<Void, Never>?

    var body: some View {
        NavigationStack {
            List {
                if results.isEmpty { Text(message).foregroundStyle(.secondary) }
                ForEach(results) { song in
                    Button {
                        if let i = results.firstIndex(of: song) {
                            player.play(results.map { $0.copy() }, startAt: i)
                        }
                    } label: { SongRow(song: song) }
                    .buttonStyle(.plain)
                    .swipeActions {
                        Button("Antrekan") { player.addToQueue(song) }
                    }
                }
            }
            .navigationTitle("Auva Mini")
            .searchable(text: $query, prompt: "Judul atau artis")
            .onSubmit(of: .search) { search() }
        }
    }

    private func search() {
        task?.cancel()
        results = []
        message = "Mencari…"
        let text = query
        task = Task {
            do {
                let found = try await YouTube.shared.search(text)
                if Task.isCancelled { return }
                results = found
                message = "Tidak ada hasil"
            } catch {
                if Task.isCancelled { return }
                message = error.localizedDescription
            }
        }
    }
}

struct FilesView: View {
    @EnvironmentObject var player: Player
    @EnvironmentObject var library: LocalLibrary
    @State private var picking = false

    var body: some View {
        NavigationStack {
            List {
                if library.songs.isEmpty { Text("Tekan + untuk mengambil lagu dari HP").foregroundStyle(.secondary) }
                ForEach(library.songs) { song in
                    Button {
                        if let i = library.songs.firstIndex(of: song) {
                            player.play(library.songs.map { $0.copy() }, startAt: i)
                        }
                    } label: { SongRow(song: song) }
                    .buttonStyle(.plain)
                    .swipeActions(edge: .leading) {
                        Button("Antrekan") { player.addToQueue(song) }
                    }
                }
                .onDelete { library.delete(at: $0) }
            }
            .navigationTitle("File di HP")
            .toolbar {
                Button { picking = true } label: { Image(systemName: "plus") }
            }
            .fileImporter(isPresented: $picking, allowedContentTypes: [.audio], allowsMultipleSelection: true) { result in
                if case .success(let urls) = result { library.importFiles(urls) }
            }
            .refreshable { library.reload() }
        }
    }
}

struct QueueView: View {
    @EnvironmentObject var player: Player

    var body: some View {
        NavigationStack {
            List {
                if player.queue.isEmpty { Text("Antrean kosong").foregroundStyle(.secondary) }
                ForEach(player.queue) { song in
                    Button { player.jump(to: song) } label: {
                        HStack {
                            SongRow(song: song)
                            if song.id == player.current?.id { Image(systemName: "speaker.wave.2.fill") }
                        }
                    }
                    .buttonStyle(.plain)
                }
                .onDelete { player.remove(at: $0) }
                .onMove { player.move(from: $0, to: $1) }
            }
            .navigationTitle("Antrean")
            .toolbar { EditButton() }
        }
    }
}

struct MiniPlayer: View {
    @EnvironmentObject var player: Player
    @State private var dragged: Double?

    var body: some View {
        if let song = player.current {
            VStack(spacing: 6) {
                if let error = player.errorMessage {
                    Text(error).font(.caption).foregroundStyle(.red).lineLimit(3)
                }
                Slider(
                    value: Binding(get: { dragged ?? player.position }, set: { dragged = $0 }),
                    in: 0...max(player.duration, 1),
                    onEditingChanged: { editing in
                        if !editing, let target = dragged {
                            player.seek(to: target)
                            dragged = nil
                        }
                    })
                HStack(spacing: 20) {
                    VStack(alignment: .leading) {
                        Text(song.title).lineLimit(1)
                        Text(song.artist).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer()
                    Button { player.previous() } label: { Image(systemName: "backward.fill") }
                    if player.isLoading {
                        ProgressView()
                    } else {
                        Button { player.toggle() } label: {
                            Image(systemName: player.isPlaying ? "pause.fill" : "play.fill").font(.title2)
                        }
                    }
                    Button { player.next() } label: { Image(systemName: "forward.fill") }
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 8)
            .background(.regularMaterial)
        }
    }
}
