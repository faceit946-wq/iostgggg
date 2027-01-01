import Foundation

let examples = try JSONDecoder().decode([String: [String]].self, from: Data(contentsOf: URL(fileURLWithPath: "Tests/examples.json")))
precondition(ExtraPlugin.builtins.count == examples.count && examples.count >= 15)
for p in ExtraPlugin.builtins {
    let checked = try ExtraPlugin.decode(JSONEncoder().encode(p))
    let example = examples[checked.id]!
    let text = try checked.run(example[0])
    precondition(text == example[1], checked.id)
}
let suite = UUID().uuidString
let defaults = UserDefaults(suiteName: suite)!
defer { defaults.removePersistentDomain(forName: suite) }
let lib = ExtraLibrary(defaults: defaults)
let addon = try ExtraPlugin.decode(Data(contentsOf: URL(fileURLWithPath: "Plugins/checklist.json")))
try lib.install(addon)
precondition(!lib.enabled.contains { $0.id == addon.id })
lib.toggle(addon.id, on: true)
let loaded = ExtraLibrary(defaults: defaults)
let result = try loaded.enabled.first { $0.id == addon.id }?.run("a\nb")
precondition(result == "☐ a\n☐ b")
precondition((try? loaded.install(addon)) == nil)
try loaded.remove(addon.id)
precondition(ExtraLibrary(defaults: defaults).added.isEmpty)
precondition((try? ExtraPlugin.decode(Data(repeating: 65, count: 65537))) == nil)
let test = ExtraPlugin(api: 1, id: "test", name: "test", description: "", script: "return typeof fetch + typeof window + typeof require + typeof process;")
let globals = try test.run("")
precondition(globals == "undefinedundefinedundefinedundefined")
precondition((try? test.run(String(repeating: "a", count: 32769))) == nil)
print("extragram library, import, persistence and input checks passed")
