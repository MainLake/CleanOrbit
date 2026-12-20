import Foundation

/// Lee a qué carpeta apunta un comando o un arranque automático.
struct ToolReferenceReader {
    let homeDirectory: URL

    static let commandFolders = [".local/bin", "bin"]
    static let agentsFolder = "Library/LaunchAgents"
    private static let maximumScriptBytes = 64 * 1024
    private static let shellFiles = [".zshrc", ".zprofile", ".zshenv", ".bashrc", ".bash_profile", ".profile"]

    /// Formas en las que puede aparecer la carpeta dentro de un texto.
    func spellings(of folder: URL) -> [String] {
        let home = homeDirectory.standardizedFileURL.path
        let path = folder.standardizedFileURL.path
        guard path.hasPrefix(home + "/") else { return [path] }
        let relative = path.dropFirst(home.count)
        let resolved = folder.resolvingSymlinksInPath().path
        return Array(Set([path, resolved, "$HOME\(relative)", "${HOME}\(relative)", "~\(relative)"]))
    }

    func mentions(_ folder: URL, in text: String) -> Bool {
        spellings(of: folder).contains { text.contains($0 + "/") }
    }

    /// Una orden usa el programa si lo ejecuta, o si se lo pasa a un intérprete entre sus primeros argumentos.
    /// Que otra orden solo mencione la carpeta no cuenta.
    func isExecuted(_ folder: URL, by command: String) -> Bool {
        Set([folder.standardizedFileURL.path, folder.resolvingSymlinksInPath().path]).contains { path in
            guard let range = command.range(of: path + "/") else { return false }
            let previous = command[..<range.lowerBound]
            return previous.isEmpty || (previous.last == " " && previous.filter { $0 == " " }.count <= 3)
        }
    }

    /// Textos que dicen a quién pertenece un comando, o nil si no se puede saber.
    func commandReference(at url: URL) -> String? {
        let fm = FileManager.default
        if let destination = try? fm.destinationOfSymbolicLink(atPath: url.path) {
            let target = URL(fileURLWithPath: destination, relativeTo: url.deletingLastPathComponent()).standardizedFileURL
            // Un comando que pertenece a una app normal se quita desinstalando esa app.
            guard !target.resolvingSymlinksInPath().path.contains(".app/") else { return nil }
            return target.path
        }
        let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
        guard values?.isRegularFile == true, let size = values?.fileSize, size <= Self.maximumScriptBytes,
              let data = try? Data(contentsOf: url), data.starts(with: Data("#!".utf8)) else { return nil }
        return String(decoding: data, as: UTF8.self)
    }

    func agentReference(at url: URL) -> (label: String, text: String)? {
        guard url.pathExtension == "plist", let data = try? Data(contentsOf: url),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let label = plist["Label"] as? String, !label.hasPrefix("com.apple.") else { return nil }
        let arguments = plist["ProgramArguments"] as? [String] ?? []
        let program = plist["Program"] as? String
        return (label, ([program].compactMap { $0 } + arguments).joined(separator: "\n"))
    }

    func shellMentions(of folder: URL) -> [(file: String, line: Int)] {
        Self.shellFiles.flatMap { file -> [(String, Int)] in
            guard let text = try? String(contentsOf: homeDirectory.appendingPathComponent(file), encoding: .utf8) else { return [] }
            return text.components(separatedBy: "\n").enumerated().compactMap { index, line in
                mentions(folder, in: line + "/") || mentions(folder, in: line) ? (file, index + 1) : nil
            }
        }
    }

    static func children(of folder: URL) -> [URL] {
        (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
    }
}
