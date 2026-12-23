import QuickLook
import SwiftUI

struct ProfileDocument: Codable, Identifiable {
    let id: String
    let name: String
    let relativePath: String
}

extension AppModel {
    var profileDocumentsDirectory: URL { documentsDirectory(for: activeProfileID) }

    func documentsDirectory(for id: String) -> URL {
        let safe = id.addingPercentEncoding(withAllowedCharacters: .alphanumerics.union(CharacterSet(charactersIn: "-"))) ?? id
        return store.fileURL.deletingLastPathComponent().appendingPathComponent("documents-" + safe, isDirectory: true)
    }
    var profileDocuments: [ProfileDocument] {
        let manifest = profileDocumentsDirectory.appendingPathComponent("index.json")
        if let cached = performanceCache.documents[activeProfileID] { return cached }
        let loaded = (Self.loadJSON(manifest) as [ProfileDocument]?) ?? []
        performanceCache.documents[activeProfileID] = loaded
        return loaded
    }
    /// Legt eine Datei zu den Originalbefunden eines Profils. Gleicher Name wird ersetzt, alles andere bleibt.
    func addProfileDocument(_ data: Data, name: String, to id: String) -> Bool {
        let root = documentsDirectory(for: id)
        let manifest = root.appendingPathComponent("index.json")
        var list: [ProfileDocument] = []
        if FileManager.default.fileExists(atPath: manifest.path) {
            // Ein unlesbares Verzeichnis nie überschreiben.
            guard let known = Self.loadJSON(manifest) as [ProfileDocument]? else { return false }
            list = known
        }
        let path = "unterlagen/" + (name as NSString).lastPathComponent
        let target = root.appendingPathComponent(path)
        do {
            try FileManager.default.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: target, options: [.atomic, .completeFileProtection])
            if !list.contains(where: { $0.relativePath == path }) {
                list.append(ProfileDocument(id: UUID().uuidString, name: target.lastPathComponent, relativePath: path))
                try JSONEncoder().encode(list).write(to: manifest, options: [.atomic, .completeFileProtection])
            }
        } catch {
            return false
        }
        performanceCache.documents[id] = nil
        return true
    }

    func documentURL(_ document: ProfileDocument) -> URL? {
        let root = profileDocumentsDirectory.resolvingSymlinksInPath()
        let url = root.appendingPathComponent(document.relativePath).resolvingSymlinksInPath()
        guard url.path.hasPrefix(root.path + "/"), FileManager.default.fileExists(atPath: url.path) else { return nil }
        return url
    }
}

struct ProfileDocumentsView: View {
    @Environment(AppModel.self) private var model
    @State private var query = ""
    @State private var selected: ProfileDocument?
    private var documents: [ProfileDocument] {
        model.profileDocuments.filter { query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) || $0.relativePath.localizedCaseInsensitiveContains(query) }
    }
    var body: some View {
        List {
            Section {
                Text(model.loc("Alle hinterlegten Originaldateien von \(model.activeProfile.name). Die Dateien anderer Profile bleiben getrennt.", "All stored original files for \(model.activeProfile.name). Other profiles' files remain separate."))
                    .font(.footnote)
            }
            ForEach(documents) { document in
                Button { selected = document } label: {
                    VStack(alignment: .leading, spacing: 5) {
                        Label(document.name, systemImage: "doc.text")
                            .foregroundStyle(Theme.textPrimary)
                        Text(document.relativePath).font(.caption).foregroundStyle(Theme.textSecondary)
                    }.padding(.vertical, 4)
                }
            }
            if documents.isEmpty {
                Text(model.loc("Keine passenden Dateien hinterlegt.", "No matching files stored."))
                    .foregroundStyle(Theme.textSecondary)
            }
        }
        .searchable(text: $query, prompt: model.loc("Befund oder Datei suchen", "Search reports or files"))
        .navigationTitle(model.loc("Originalbefunde", "Original reports"))
        .sheet(item: $selected) { document in
            if let url = model.documentURL(document) {
                NavigationStack {
                    DocumentPreview(url: url).navigationTitle(document.name)
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar { ToolbarItem(placement: .confirmationAction) { Button(model.loc("Schließen", "Close")) { selected = nil } } }
                }
            }
            else { Text(model.loc("Datei nicht verfügbar.", "File unavailable.")) }
        }
        .onChange(of: model.activeProfileID) { _, _ in selected = nil; query = "" }
    }
}

private struct DocumentPreview: UIViewControllerRepresentable {
    let url: URL
    func makeCoordinator() -> Coordinator { Coordinator(url: url) }
    func makeUIViewController(context: Context) -> QLPreviewController {
        let controller = QLPreviewController()
        controller.dataSource = context.coordinator
        return controller
    }
    func updateUIViewController(_ controller: QLPreviewController, context: Context) {}
    final class Coordinator: NSObject, QLPreviewControllerDataSource {
        let url: URL
        init(url: URL) { self.url = url }
        func numberOfPreviewItems(in controller: QLPreviewController) -> Int { 1 }
        func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> QLPreviewItem { url as NSURL }
    }
}
