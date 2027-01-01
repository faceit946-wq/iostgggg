import Foundation
import JavaScriptCore
import Combine

struct ExtraPlugin: Codable, Identifiable {
    let api: Int
    let id: String
    let name: String
    let description: String
    let script: String

    static func decode(_ data: Data) throws -> ExtraPlugin {
        guard data.count <= 65536 else { throw Issue.invalid }
        let p = try JSONDecoder().decode(Self.self, from: data)
        guard p.api == 1, (1...24).contains(p.id.count),
              p.id.unicodeScalars.allSatisfy({ "abcdefghijklmnopqrstuvwxyz0123456789_-".unicodeScalars.contains($0) }),
              !p.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              p.name.count <= 48, p.description.count <= 240, !p.script.isEmpty,
              p.script.utf8.count <= 32768 else { throw Issue.invalid }
        return p
    }

    enum Issue: LocalizedError {
        case invalid, failed, long, busy
        var errorDescription: String? {
            switch self {
            case .invalid: return "Проверьте формат плагина и его размер."
            case .failed: return "Плагин завершился с ошибкой или не вернул строку."
            case .long: return "Лимит текста — 32 768 символов UTF-16."
            case .busy: return "Плагин занят или не ответил за 2 секунды. Если это повторяется, перезапустите приложение и отключите плагин."
            }
        }
    }

    func run(_ text: String, argument: String = "") throws -> String {
        guard text.utf16.count <= 32768, argument.utf16.count <= 1024 else { throw Issue.long }
        // A fresh context per invocation, with no native objects or network bindings.
        guard let context = JSContext(),
              let fn = context.evaluateScript("(function(text, arg) { 'use strict';\n" + script + "\n})"),
              context.exception == nil,
              let value = fn.call(withArguments: [text, argument]), context.exception == nil,
              value.isString, let output = value.toString() else { throw Issue.failed }
        guard output.utf16.count <= 32768 else { throw Issue.long }
        return output
    }

    private static let slot = DispatchSemaphore(value: 1)
    func perform(_ text: String, argument: String, completion: @escaping (Result<String, Error>) -> Void) {
        guard Self.slot.wait(timeout: .now()) == .success else {
            completion(.failure(Issue.busy))
            return
        }
        let deadline = DispatchTime.now() + 2
        let timeout = DispatchWorkItem { completion(.failure(Issue.busy)) }
        DispatchQueue.main.asyncAfter(deadline: deadline, execute: timeout)
        DispatchQueue.global(qos: .userInitiated).async {
            let result = Result { try self.run(text, argument: argument) }
            Self.slot.signal()
            DispatchQueue.main.async {
                guard DispatchTime.now() < deadline else { return }
                timeout.cancel()
                completion(result)
            }
        }
    }
}

final class ExtraLibrary: ObservableObject {
    static let shared = ExtraLibrary()
    private let defaults: UserDefaults
    private let key = "extragram.plugins.v1"
    @Published private(set) var added: [ExtraPlugin]
    @Published private(set) var disabled: Set<String>
    @Published private(set) var pinned: Set<String>
    var all: [ExtraPlugin] {
        let plugins = ExtraPlugin.builtins + added
        return plugins.filter { pinned.contains($0.id) } + plugins.filter { !pinned.contains($0.id) }
    }
    var enabled: [ExtraPlugin] { all.filter { !disabled.contains($0.id) } }

    func available(safe: Bool, query: String) -> [ExtraPlugin] {
        let builtinIDs = Set(ExtraPlugin.builtins.map(\.id))
        return enabled.filter { (!safe || builtinIDs.contains($0.id)) &&
            (query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) || $0.id.contains(query.lowercased())) }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.added = (defaults.array(forKey: key) as? [Data] ?? []).compactMap { try? ExtraPlugin.decode($0) }
        self.disabled = Set(defaults.stringArray(forKey: key + ".off") ?? [])
        self.pinned = Set(defaults.stringArray(forKey: key + ".pins") ?? [])
    }

    func pin(_ id: String, on: Bool) {
        if on { pinned.insert(id) } else { pinned.remove(id) }
        defaults.set(Array(pinned), forKey: key + ".pins")
    }

    func toggle(_ id: String, on: Bool) {
        if on { disabled.remove(id) } else { disabled.insert(id) }
        defaults.set(Array(disabled), forKey: key + ".off")
    }

    func install(_ plugin: ExtraPlugin) throws {
        guard added.count < 50, !all.contains(where: { $0.id == plugin.id }) else { throw ExtraPlugin.Issue.invalid }
        let data = try JSONEncoder().encode(plugin)
        let checked = try ExtraPlugin.decode(data)
        let existing = try added.map { try JSONEncoder().encode($0) }
        toggle(plugin.id, on: false)
        defaults.set(existing + [data], forKey: key)
        added.append(checked)
    }

    func remove(_ id: String) throws {
        let remaining = added.filter { $0.id != id }
        defaults.set(try remaining.map { try JSONEncoder().encode($0) }, forKey: key)
        added = remaining
        pin(id, on: false)
        toggle(id, on: true)
    }
}
