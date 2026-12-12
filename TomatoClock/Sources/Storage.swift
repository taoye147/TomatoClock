import Foundation

/// 数据都放在 ~/Library/Application Support/TomatoClock/（调试时可用环境变量 TOMATO_DATA_DIR 换目录）。
enum Storage {
    static let directory: URL = {
        let fileManager = FileManager.default
        let url: URL
        if let custom = ProcessInfo.processInfo.environment["TOMATO_DATA_DIR"], !custom.isEmpty {
            url = URL(fileURLWithPath: custom, isDirectory: true)
        } else {
            let support = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            url = support.appendingPathComponent("TomatoClock", isDirectory: true)
        }
        try? fileManager.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }()

    static func fileURL(_ name: String) -> URL {
        directory.appendingPathComponent(name)
    }

    static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }()

    static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()

    /// 文件读不出来时先改名留底，避免下次保存把原数据整个覆盖掉。
    static func setAsideUnreadable(_ url: URL) {
        let stamp = Int(Date().timeIntervalSince1970)
        let name = url.deletingPathExtension().lastPathComponent
        let backup = url.deletingLastPathComponent().appendingPathComponent("\(name).unreadable-\(stamp).json")
        try? FileManager.default.moveItem(at: url, to: backup)
        NSLog("番茄钟：\(url.lastPathComponent) 读取失败，已另存为 \(backup.lastPathComponent)")
    }
}
