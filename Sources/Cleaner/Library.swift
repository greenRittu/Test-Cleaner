import Photos

struct Batch: Decodable { let name: String; let from: String; let to: String }
struct Payload: Decodable { let items: [Batch] }

struct ScanResult {
    var found: [PHAsset] = []
    var missing: [String] = []
    var expected = 0
    var officialNamesUsed = false
}

enum Library {
    // Имя, как его видит Windows (IMG_8928.MOV). Это скрытое свойство iOS,
    // поэтому сначала проверяем, что оно есть; иначе берем официальное originalFilename.
    static func fileName(_ asset: PHAsset) -> (String?, Bool) {
        if asset.responds(to: NSSelectorFromString("filename")),
           let name = asset.value(forKey: "filename") as? String {
            return (name, false)
        }
        let res = PHAssetResource.assetResources(for: asset)
        let main = res.first { $0.type == .photo || $0.type == .video } ?? res.first
        return (main?.originalFilename, true)
    }

    static func base(_ file: String) -> String {
        (file as NSString).deletingPathExtension.uppercased()
    }

    // Один проход по медиатеке вместо поиска на каждый файл
    static func scan(_ batches: [Batch]) async -> ScanResult {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"

        var windows: [String: [(from: Date, to: Date)]] = [:]
        var result = ScanResult()
        for batch in batches {
            guard let from = formatter.date(from: batch.from),
                  let to = formatter.date(from: batch.to) else { continue }
            let names = Set(batch.name.split(separator: " ").map { base(String($0)) })
            for name in names { windows[name, default: []].append((from, to)) }
            result.expected += names.count
        }
        let all = windows.values.flatMap { $0 }
        guard let first = all.map(\.from).min(), let last = all.map(\.to).max() else { return result }

        let options = PHFetchOptions()
        options.includeHiddenAssets = true
        options.includeAllBurstAssets = true
        options.predicate = NSPredicate(format: "creationDate >= %@ AND creationDate < %@",
                                        first as NSDate, last as NSDate)
        var seen = Set<String>()
        PHAsset.fetchAssets(with: options).enumerateObjects { asset, _, _ in
            guard let date = asset.creationDate else { return }
            let (file, official) = fileName(asset)
            guard let file, let ranges = windows[base(file)],
                  ranges.contains(where: { date >= $0.from && date < $0.to }) else { return }
            result.found.append(asset)
            result.officialNamesUsed = result.officialNamesUsed || official
            seen.insert(base(file))
        }
        result.missing = windows.keys.filter { !seen.contains($0) }.sorted()
        return result
    }
}
