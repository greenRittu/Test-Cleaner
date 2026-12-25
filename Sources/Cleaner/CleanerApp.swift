import Photos
import SwiftUI

@main
struct CleanerApp: App {
    var body: some Scene { WindowGroup { ContentView() } }
}

struct ContentView: View {
    @AppStorage("listURL") private var address = ""
    @State private var result = ScanResult()
    @State private var status = "Запусти скрипт на ПК и вставь адрес списка."
    @State private var busy = false

    var body: some View {
        VStack(spacing: 12) {
            TextField("http://192.168…/list", text: $address)
                .textFieldStyle(.roundedBorder)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            Button("Получить список и найти") { Task { await search() } }
                .buttonStyle(.bordered)
                .disabled(busy)
            Text(status).font(.callout)
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 90), spacing: 2)], spacing: 2) {
                    ForEach(result.found, id: \.localIdentifier) { Thumbnail(asset: $0) }
                }
            }
            Button("Удалить: \(result.found.count)", role: .destructive) { Task { await delete() } }
                .buttonStyle(.borderedProminent)
                .disabled(busy || result.found.isEmpty)
        }
        .padding()
    }

    private var listURL: URL? {
        let text = address.trimmingCharacters(in: .whitespacesAndNewlines)
        return text.hasSuffix("/list") ? URL(string: text) : nil
    }

    private func search() async {
        guard let url = listURL else { status = "Адрес должен кончаться на /list."; return }
        busy = true
        defer { busy = false }
        result = ScanResult()
        guard await PHPhotoLibrary.requestAuthorization(for: .readWrite) == .authorized else {
            status = "Дай полный доступ к фото в Настройках."
            return
        }
        do {
            status = "Ищу…"
            let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData)
            let (data, _) = try await URLSession.shared.data(for: request)
            result = await Library.scan(try JSONDecoder().decode(Payload.self, from: data).items)
            var text = "Найдено \(result.found.count) из \(result.expected)."
            if !result.missing.isEmpty { text += " Нет: \(result.missing.prefix(5).joined(separator: ", "))" }
            if result.found.count > result.expected { text += " ⚠️ Лишние совпадения, проверь миниатюры!" }
            if result.officialNamesUsed { text += " ⚠️ Имена могут не совпадать с ПК, проверь." }
            status = text
        } catch {
            status = "Ошибка: \(error.localizedDescription)"
        }
    }

    private func delete() async {
        guard let url = listURL else { return }
        busy = true
        defer { busy = false }
        let assets = result.found
        do {
            try await PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest.deleteAssets(assets as NSArray)
            }
        } catch {
            status = "Не удалено: \(error.localizedDescription)"
            return
        }
        result = ScanResult()
        let done = url.deletingLastPathComponent().appendingPathComponent("done/\(assets.count)")
        do {
            _ = try await URLSession.shared.data(from: done)
            status = "Удалено: \(assets.count). Вернись к ПК."
        } catch {
            status = "Удалено: \(assets.count), но ПК не получил отчет."
        }
    }
}

struct Thumbnail: View {
    let asset: PHAsset
    @State private var image: UIImage?

    var body: some View {
        Color.secondary.opacity(0.2)
            .aspectRatio(1, contentMode: .fit)
            .overlay { if let image { Image(uiImage: image).resizable().scaledToFill() } }
            .clipped()
            .overlay(alignment: .bottomTrailing) {
                if asset.mediaType == .video { Image(systemName: "video.fill").foregroundStyle(.white).padding(4) }
            }
            .onAppear {
                PHImageManager.default().requestImage(for: asset, targetSize: CGSize(width: 250, height: 250),
                                                      contentMode: .aspectFill, options: nil) { img, _ in
                    if let img { image = img }
                }
            }
    }
}
