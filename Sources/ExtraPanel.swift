import SwiftUI
import UniformTypeIdentifiers
import UIKit
import Translation

@available(iOS 15.0, *)
private struct ExtraFile: FileDocument {
    static var readableContentTypes: [UTType] { [.json, .plainText] }
    let data: Data
    init(_ data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw ExtraPlugin.Issue.invalid }
        self.data = data
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

@available(iOS 15.0, *)
public enum ExtraPanel {
    public static func show(from root: UIViewController?, text: String? = nil, details: String? = nil, apply: ((String) -> Void)? = nil) {
        guard let root else { return }
        var parent = root
        while let child = parent.presentedViewController, !child.isBeingDismissed { parent = child }
        let controller = UIHostingController(rootView: ExtraHome(text: text, details: details, apply: apply))
        controller.modalPresentationStyle = .formSheet
        parent.present(controller, animated: true)
    }
}

@available(iOS 15.0, *)
private struct ExtraHome: View {
    @Environment(\.dismiss) private var dismiss
    let text: String?
    let details: String?
    let apply: ((String) -> Void)?
    var body: some View {
        NavigationView {
            Group {
                if let text {
                    Workbench(input: text, details: details, apply: apply.map { update in
                        { result in update(result); dismiss() }
                    })
                } else {
                    ExtraSettings()
                }
            }
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Готово") { dismiss() } } }
        }
        .navigationViewStyle(.stack)
        .tint(Color(red: 0.94, green: 0.16, blue: 0.22))
    }
}

@available(iOS 15.0, *)
private struct Flag: View {
    let title: String
    @AppStorage var enabled: Bool
    init(_ key: String, _ title: String, _ initial: Bool = false) {
        self.title = title
        self._enabled = AppStorage(wrappedValue: initial, "extragram." + key)
    }
    var body: some View { Toggle(title, isOn: $enabled) }
}

@available(iOS 15.0, *)
private struct ExtraSettings: View {
    @ObservedObject private var library = ExtraLibrary.shared
    @AppStorage("extragram.accent") private var accent = 0
    @AppStorage("extragram.jump") private var jump = 0
    var body: some View {
        Form {
            Section {
                NavigationLink(destination: LibraryView()) {
                    Label("Плагины (\(library.enabled.count) из \(library.all.count))", systemImage: "puzzlepiece.extension.fill")
                }
                NavigationLink(destination: Workbench(input: "", details: nil, apply: nil)) {
                    Label("Обработать текст", systemImage: "wand.and.stars")
                }
                Flag("safe", "Безопасный режим")
            } footer: {
                Text("Удерживайте сообщение и выберите extragram. В чате напишите .x и пробел перед текстом, затем нажмите обычную кнопку отправки для предпросмотра. Безопасный режим отключает загруженные плагины.")
            }
            Section("Список чатов") {
                Flag("stories", "Скрыть истории")
                Flag("online", "Скрыть индикатор онлайн")
                Flag("lines", "Убрать разделители")
                Flag("dates", "Скрыть время в списке")
                Flag("mute", "Скрыть значок без звука")
                Flag("square", "Скруглённые квадратные аватары")
            }
            Section("Профиль и настройки") {
                Flag("ids", "Показывать ID в профиле")
                Flag("phone", "Скрыть свой номер в профиле")
                Flag("wallet", "Скрыть кошелёк")
                Flag("apps", "Скрыть мини-приложения")
                Flag("support", "Скрыть блок помощи")
            }
            Section("Сообщения и жесты") {
                Flag("noSwipe", "Отключить свайп для ответа")
                Flag("both", "Ответ свайпом в обе стороны")
                Flag("short", "Короткий свайп для ответа")
                Flag("double", "Отключить реакцию двойным тапом")
                Flag("reactions", "Скрыть реакции в меню")
                Flag("share", "Скрыть боковую кнопку пересылки")
                Flag("seconds", "Показывать секунды в сообщениях")
                Flag("small", "Компактные стикеры")
                Flag("details", "Показывать данные сообщения")
                Flag("noMenu", "Скрыть extragram в меню сообщения")
            }
            Section("Медиа") {
                Picker("Кнопки плеера", selection: $jump) {
                    Text("Менять трек").tag(0)
                    ForEach([10, 15, 30], id: \.self) { Text("Перемотка на \($0) с").tag($0) }
                }
                Flag("camera", "Убрать камеру из галереи")
                Flag("download", "Больше параллельных загрузок")
                Text("Для больших файлов приложение запросит до 12 частей вместо 8. Может увеличить расход батареи. Скорость зависит от сети.").font(.footnote).foregroundColor(.secondary)
            }
            Section {
                Picker("Акцент", selection: $accent) {
                    Text("Графит").tag(0)
                    Text("Рубин").tag(1)
                    Text("Мята").tag(2)
                    Text("Сирень").tag(3)
                    Text("Янтарь").tag(4)
                }
            } header: { Text("Тёмная графитовая тема") }
              footer: { Text("Параметры действуют для всех аккаунтов на устройстве. После изменений оформления и жестов закройте и снова откройте приложение. Скрытие номера не меняет настройки приватности Telegram.") }
        }
        .navigationTitle("extragram")
    }
}

@available(iOS 15.0, *)
private struct LibraryView: View {
    @ObservedObject private var library = ExtraLibrary.shared
    @AppStorage("extragram.compact") private var compact = false
    @State private var importing = false
    @State private var exporting = false
    @State private var file: ExtraFile?
    @State private var creating = false
    @State private var draft = """
    {
      "api": 1,
      "id": "hello",
      "name": "Приветствие",
      "description": "Добавляет приветствие перед текстом.",
      "script": "return (arg || 'Привет') + ', ' + text;"
    }
    """
    @State private var candidate: ExtraPlugin?
    @State private var error = ""
    @State private var search = ""
    @State private var selected: ExtraPlugin?
    var body: some View {
        List {
            Section {
                Button { importing = true } label: { Label("Установить из файла JSON", systemImage: "plus.circle.fill") }
                DisclosureGroup("Создать плагин", isExpanded: $creating) {
                    TextEditor(text: $draft).font(.system(.caption, design: .monospaced))
                        .textInputAutocapitalization(.never).disableAutocorrection(true)
                        .frame(minHeight: 180).accessibilityLabel("JSON плагина")
                    Button("Проверить и открыть") { review(Data(draft.utf8)) }
                }
                Toggle("Компактный список", isOn: $compact)
                if !error.isEmpty { Text(error).foregroundColor(.red) }
            } footer: { Text("Свайп вправо закрепляет плагин, влево удаляет добавленный. Нажмите на название, чтобы посмотреть или сохранить код. Импортируйте только доверенные файлы.") }
            ForEach(library.all.filter { search.isEmpty || $0.name.localizedCaseInsensitiveContains(search) || $0.id.contains(search.lowercased()) }) { plugin in
                HStack {
                    Button { selected = plugin } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(verbatim: plugin.name).foregroundColor(.primary)
                            if !compact { Text(verbatim: plugin.description).font(.caption).foregroundColor(.secondary) }
                        }
                    }.buttonStyle(.borderless)
                    Spacer()
                    if library.pinned.contains(plugin.id) { Image(systemName: "pin.fill").accessibilityLabel("Закреплено") }
                    Toggle(plugin.name, isOn: Binding(get: { !library.disabled.contains(plugin.id) },
                        set: { library.toggle(plugin.id, on: $0) })).labelsHidden()
                }
                .swipeActions(edge: .leading) {
                    let pinned = library.pinned.contains(plugin.id)
                    Button(pinned ? "Открепить" : "Закрепить") { library.pin(plugin.id, on: !pinned) }.tint(.orange)
                }
                .swipeActions {
                    if library.added.contains(where: { $0.id == plugin.id }) {
                        Button("Удалить", role: .destructive) {
                            do { try library.remove(plugin.id) } catch { self.error = error.localizedDescription }
                        }
                    }
                }
            }
        }
        .navigationTitle("Плагины")
        .searchable(text: $search)
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            do {
                let url = try result.get()
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                let file = try FileHandle(forReadingFrom: url)
                defer { try? file.close() }
                review(try file.read(upToCount: 65537) ?? Data())
            } catch { self.error = error.localizedDescription }
        }
        .sheet(item: $selected, onDismiss: { candidate = nil }) { plugin in
            NavigationView {
                Form {
                    Section(plugin.id) { Text(verbatim: plugin.description) }
                    Section("JavaScript") { Text(verbatim: plugin.script).font(.system(.caption, design: .monospaced)).textSelection(.enabled) }
                    if candidate != nil {
                        Text("Код получает выбранный текст. Ошибочный скрипт может зависнуть или исчерпать память. После установки плагин выключен.")
                        Button("Установить выключенным") {
                            do { try library.install(plugin); creating = false } catch { self.error = error.localizedDescription }
                            selected = nil
                        }
                    }
                    Button("Сохранить JSON в Файлы") {
                        do {
                            let data = try JSONEncoder().encode(plugin)
                            _ = try ExtraPlugin.decode(data)
                            file = ExtraFile(data)
                            exporting = true
                        } catch { self.error = error.localizedDescription; selected = nil }
                    }
                }.navigationTitle(plugin.name)
                    .toolbar { Button("Закрыть") { selected = nil } }
                    .fileExporter(isPresented: $exporting, document: file, contentType: .json, defaultFilename: plugin.id) { outcome in
                        if case let .failure(issue) = outcome { error = issue.localizedDescription; selected = nil }
                    }
            }.navigationViewStyle(.stack)
        }
    }

    private func review(_ data: Data) {
        do {
            let plugin = try ExtraPlugin.decode(data)
            guard !library.all.contains(where: { $0.id == plugin.id }) else {
                self.error = "Этот ID уже занят. Для обновления сначала удалите старую версию."
                return
            }
            self.error = ""
            candidate = plugin
            selected = plugin
        } catch { self.error = error.localizedDescription }
    }
}

@available(iOS 15.0, *)
private struct Workbench: View {
    @ObservedObject private var library = ExtraLibrary.shared
    @AppStorage("extragram.safe") private var safe = false
    @AppStorage("extragram.compact") private var compact = false
    @State private var translating = false
    @State private var exporting = false
    @State var input: String
    let details: String?
    let apply: ((String) -> Void)?
    @State private var busy = false
    @State private var result: String?
    @State private var error = ""
    @State private var copied = false
    @State private var search = ""
    @State private var argument = ""

    var body: some View {
        Form {
            if let details, !details.isEmpty {
                Section("Данные сообщения") { Text(verbatim: details).textSelection(.enabled) }
            }
            Section("Текст") {
                TextEditor(text: $input).frame(minHeight: 72, maxHeight: 160).disabled(busy)
                    .accessibilityLabel("Текст для обработки")
                    .onChange(of: input) { _ in result = nil; copied = false }
                if busy { ProgressView() }
                if !input.isEmpty {
                    HStack {
                        if #available(iOS 17.4, *) {
                            Button("Перевести") { translating = true }
                                .translationPresentation(isPresented: $translating, text: input) { translated in
                                    result = translated
                                    copied = false
                                    error = ""
                                }
                        }
                        Spacer()
                        Button("Сохранить TXT") { exporting = true }
                    }.buttonStyle(.borderless).disabled(busy)
                }
                if !error.isEmpty { Text(error).foregroundColor(.red) }
            }
            if let result {
                Section("Результат") {
                    Text(verbatim: result).textSelection(.enabled)
                    Button(copied ? "Скопировано" : "Скопировать") {
                        UIPasteboard.general.string = result
                        copied = true
                    }
                    Button("Продолжить обработку") { input = result; self.result = nil }
                    if let apply {
                        Button("Заменить черновик") { apply(result) }.disabled(result.isEmpty || result.utf16.count > 4096)
                    }
                }
            }
            Section("Запустить плагин") {
                TextField("Поиск по названию или ID", text: $search)
                TextField("Параметр плагина (необязательно)", text: $argument)
                    .textInputAutocapitalization(.never)
                ForEach(library.available(safe: safe, query: search)) { plugin in
                    Button {
                        busy = true
                        copied = false
                        error = ""
                        result = nil
                        plugin.perform(input, argument: argument) { outcome in
                            busy = false
                            do { result = try outcome.get() } catch { self.error = error.localizedDescription }
                        }
                    } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(verbatim: plugin.name)
                            if !compact { Text(verbatim: plugin.description).font(.caption).foregroundColor(.secondary) }
                        }
                    }.disabled(busy)
                }
                NavigationLink("Управление плагинами", destination: LibraryView())
            }
        }.navigationTitle("extragram")
        .fileExporter(isPresented: $exporting, document: ExtraFile(Data(input.utf8)), contentType: .plainText, defaultFilename: "extragram.txt") { outcome in
            if case let .failure(issue) = outcome { error = issue.localizedDescription }
        }
    }
}
