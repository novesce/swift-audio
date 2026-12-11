// SPDX-License-Identifier: GPL-3.0-only
import Adwaita
import SwiftAudioCore
import Foundation

@MainActor
final class SwiftAudioWindow {
    let window: ApplicationWindow
    private let pages = ViewStack()
    private let device = ComboRow()
    private let presetRow = ComboRow()
    private let detail = Label("")
    private let feedback = Label("")
    private let applyButton = Button(label: "Apply preset")
    private let installButton = Button(label: "Install only")
    private let androidButton = Button(label: "Export Android…")
    private let libraryTools = Box(orientation: .horizontal, spacing: 8)
    private var presets: [SwiftAudioPreset] = []
    private var bundledURLs: Set<URL> = []
    private var aliases: [String: String] = [:]
    private var devices: [String] = []
    private var choices: [SwiftAudioPreset] = []

    init(app: Application) {
        window = ApplicationWindow(application: app, title: "Swift Audio", width: 620, height: 480)
        pages.addTitledWithIcon(libraryPage(), name: "library", title: "Presets", iconName: "audio-headphones-symbolic")
        pages.addTitledWithIcon(designerPage(), name: "designer", title: "Designer", iconName: "preferences-system-symbolic")
        let switcher = ViewSwitcher()
        switcher.stack = pages
        let bar = HeaderBar()
        bar.titleWidget = switcher
        let content = Box(orientation: .vertical, spacing: 0)
        pages.vexpand = true
        content.append(pages)
        feedback.wrap = true
        feedback.selectable = true
        feedback.xalign = 0
        feedback.setMargins(16)
        feedback.visible = false
        content.append(feedback)
        window.setContent(ToolbarView(content: content, topBar: bar))
        do {
            presets = try SwiftAudioLibrary.catalog()
            bundledURLs = Set(presets.map { $0.url.standardizedFileURL })
            aliases = try SwiftAudioLibrary.presetAliases()
            // Keep installed edits distinct from the bundled versions.
            let folder = SwiftAudioLibrary.defaultDirectory.appendingPathComponent("output")
            if FileManager.default.fileExists(atPath: folder.path) {
                let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.isRegularFileKey],
                                                                       options: .skipsHiddenFiles)
                for url in files where url.pathExtension.lowercased() == "json" {
                    if try url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true {
                        presets.append(SwiftAudioPreset(name: url.deletingPathExtension().lastPathComponent, url: url))
                    }
                }
            }
        } catch {
            report(error.localizedDescription, isError: true)
        }
        reloadLibrary(prefer: nil)
    }

    private func libraryPage() -> Widget {
        let group = PreferencesGroup(title: "Preset library")
        device.title = "Collection"
        presetRow.title = "Preset"
        presetRow.useSubtitle = true
        presetRow.enableSearch = true
        group.add(device)
        group.add(presetRow)
        device.onNotify(.selected) { [weak self] in self?.reloadPresets() }
        presetRow.onNotify(.selected) { [weak self] in self?.updateSelection() }
        detail.wrap = true
        detail.xalign = 0
        detail.addCSSClass(.dimLabel)
        let open = Button(label: "Open file…")
        open.onClicked { [weak self] in self?.openFile() }
        installButton.onClicked { [weak self] in self?.useSelection(apply: false) }
        applyButton.onClicked { [weak self] in self?.useSelection(apply: true) }
        applyButton.addCSSClass(.suggestedAction)
        libraryTools.append(open)
        libraryTools.append(installButton)
        libraryTools.append(applyButton)
        androidButton.halign = .start
        androidButton.tooltipText = "Export native EQ and limiter settings for RootlessJamesDSP"
        androidButton.onClicked { [weak self] in self?.exportAndroid() }
        return page([group, detail, libraryTools, androidButton])
    }

    private func page(_ widgets: [Widget]) -> Widget {
        let box = Box(orientation: .vertical, spacing: 18)
        box.setMargins(20)
        for widget in widgets { box.append(widget) }
        let clamp = Clamp()
        clamp.maximumSize = 700
        clamp.child = box
        return ScrolledWindow(child: clamp)
    }

    private func displayName(_ preset: SwiftAudioPreset) -> String {
        aliases[preset.name] ?? preset.name
    }

    private func collection(_ preset: SwiftAudioPreset) -> String {
        if preset.url.deletingLastPathComponent().standardizedFileURL.path ==
            SwiftAudioLibrary.defaultDirectory.appendingPathComponent("output").standardizedFileURL.path {
            return "Installed"
        }
        guard bundledURLs.contains(preset.url.standardizedFileURL) else { return "Opened" }
        let name = displayName(preset)
        guard let divider = name.range(of: " · ") else { return "Other" }
        return String(name[..<divider.lowerBound])
    }

    private func reloadLibrary(prefer selected: SwiftAudioPreset?) {
        devices = Array(Set(presets.map(collection))).sorted()
        device.setModel(StringList(devices))
        let preferred = selected.map(collection) ?? "Universal"
        if !devices.isEmpty { device.selected = devices.firstIndex(of: preferred) ?? 0 }
        reloadPresets()
        if let selected, let index = choices.firstIndex(of: selected) { presetRow.selected = index }
        updateSelection()
    }

    private func reloadPresets() {
        let group = devices.indices.contains(device.selected) ? devices[device.selected] : nil
        choices = presets.filter { collection($0) == group }.sorted {
            let left = displayName($0), right = displayName($1)
            if left != right { return left < right }
            let firstLegacy = aliases[$0.name] != nil
            let secondLegacy = aliases[$1.name] != nil
            if firstLegacy != secondLegacy { return !firstLegacy }
            return $0.url.path < $1.url.path
        }
        let byDisplayName = Dictionary(grouping: choices, by: displayName)
        let byFileName = Dictionary(grouping: choices, by: \.name)
        let names = choices.map { preset in
            let full = displayName(preset)
            var label = full
            if bundledURLs.contains(preset.url.standardizedFileURL), let group, full.hasPrefix(group + " · ") {
                label = String(full.dropFirst((group + " · ").count))
            }
            if (byDisplayName[full]?.count ?? 0) > 1, aliases[preset.name] != nil {
                label = "Legacy · " + label
            }
            if (byFileName[preset.name]?.count ?? 0) > 1 {
                label += " (\(preset.url.deletingLastPathComponent().path))"
            }
            return label
        }
        presetRow.setModel(StringList(names))
        if !choices.isEmpty { presetRow.selected = 0 }
        updateSelection()
    }

    private func updateSelection() {
        let selected = choices.indices.contains(presetRow.selected) ? choices[presetRow.selected] : nil
        presetRow.tooltipText = selected?.url.path
        installButton.sensitive = selected != nil
        applyButton.sensitive = selected != nil
        androidButton.sensitive = selected != nil
        guard let selected else {
            detail.text = "Open an EasyEffects output preset or create one in Designer."
            return
        }
        if displayName(selected).hasSuffix(" · Tactile"), bundledURLs.contains(selected.url.standardizedFileURL) {
            detail.text = "Layered bass and 105 Hz kick attack, with clearer vocals, restored treble detail and separate bass peak control."
        } else if displayName(selected).hasSuffix(" · Tactile Spatial"), bundledURLs.contains(selected.url.standardizedFileURL) {
            switch displayName(selected) {
            case "Laptop Speakers · Tactile Spatial":
                detail.text = "Deep bass harmonics, kick punch and a wider stereo image for built-in laptop speakers."
            case "Desktop Speakers · Tactile Spatial":
                detail.text = "Bass weight, kick punch and gentle stereo widening for a full-range stereo pair."
            default:
                detail.text = "Tactile with measured timing cues for panned sounds. Best suited to stereo music on headphones."
            }
        } else if displayName(selected).hasSuffix(" · Combined Bass"), bundledURLs.contains(selected.url.standardizedFileURL) {
            detail.text = "Tight Kick with extra weight around 72 Hz, body around 125 Hz and a low-mid cut."
        } else {
            detail.text = effectSummary(selected.url)
        }
    }

    private func effectSummary(_ url: URL) -> String {
        guard let data = try? Data(contentsOf: url),
              let document = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let output = document["output"] as? [String: Any],
              let order = output["plugins_order"] as? [String] else {
            return "Unable to read the effects in this preset."
        }
        let names = ["midside_equalizer": "Mid/side EQ", "equalizer": "Stereo EQ", "level_meter": "Level meter"]
        return order.map { plugin in
            let key = String(plugin.prefix { $0 != "#" })
            return names[key] ?? key.replacingOccurrences(of: "_", with: " ").capitalized
        }.joined(separator: " → ")
    }

    private func useSelection(apply: Bool) {
        guard choices.indices.contains(presetRow.selected) else { return }
        let preset = choices[presetRow.selected]
        let title = displayName(preset)
        perform(message: apply ? "Applying preset…" : "Installing preset…") {
            if apply {
                try SwiftAudioLibrary.apply(preset)
                return ("Applied \(title).", nil)
            }
            let url = try SwiftAudioLibrary.install(preset)
            return ("Installed \(title) in EasyEffects.", SwiftAudioPreset(name: preset.name, url: url))
        }
    }

    private func openFile() {
        let picker = FileDialog()
        picker.title = "Open an EasyEffects output preset"
        picker.setFilters([FileFilter(name: "EasyEffects presets", suffixes: ["json"])])
        picker.open(parent: window) { [weak self] result in
            guard let self else { return }
            do {
                guard let path = try result.get() else { return }
                let url = URL(fileURLWithPath: path)
                try SwiftAudioLibrary.validPreset(Data(contentsOf: url))
                let preset = SwiftAudioPreset(name: url.deletingPathExtension().lastPathComponent, url: url)
                self.select(preset)
                self.report("Opened \(self.displayName(preset)).")
            } catch {
                self.report(error.localizedDescription, isError: true)
            }
        }
    }

    private func exportAndroid() {
        guard choices.indices.contains(presetRow.selected) else { return }
        let preset = choices[presetRow.selected]
        let picker = FileDialog()
        picker.title = "Export for RootlessJamesDSP"
        picker.initialName = preset.name + ".tar"
        picker.setFilters([FileFilter(name: "RootlessJamesDSP presets", suffixes: ["tar"])])
        picker.save(parent: window) { [weak self] result in
            guard let self else { return }
            do {
                guard let path = try result.get() else { return }
                let url = URL(fileURLWithPath: path)
                self.perform(message: "Exporting Android preset…") {
                    try SwiftAudioAndroidExport.write(preset, to: url)
                    return ("Exported \(url.path). Import it in RootlessJamesDSP’s Presets menu. EQ is preserved; JamesDSP supplies the limiter.", nil)
                }
            } catch {
                self.report(error.localizedDescription, isError: true)
            }
        }
    }

    private func designerPage() -> Widget {
        let group = PreferencesGroup(title: "Preset designer")
        let target = ComboRow()
        target.title = "Output"
        let targets = DesignOutput.allCases
        target.setModel(StringList(targets.map(\.rawValue)))
        group.add(target)
        let tuning = ComboRow()
        tuning.title = "Tuning"
        tuning.setModel(StringList(targets[0].tunings.map(\.rawValue)))
        group.add(tuning)
        target.onNotify(.selected) { [weak target, weak tuning] in
            guard let target, let tuning, targets.indices.contains(target.selected) else { return }
            let profiles = targets[target.selected].tunings
            tuning.setModel(StringList(profiles.map(\.rawValue)))
            tuning.selected = 0
            tuning.sensitive = profiles.count > 1
        }
        let level = SpinRow(title: "Level trim (dB)", min: -12, max: 6, step: 0.5)
        level.digits = 1
        level.value = 0
        group.add(level)
        let label = EntryRow(title: "Custom label (optional)")
        group.add(label)
        let generate = Button(label: "Generate and install")
        generate.addCSSClass(.suggestedAction)
        generate.halign = .start
        generate.onClicked { [weak self] in
            guard targets.indices.contains(target.selected) else { return }
            let output = targets[target.selected]
            guard output.tunings.indices.contains(tuning.selected) else { return }
            var args = output.arguments(for: output.tunings[tuning.selected])
            if level.value != 0 { args += ["--level", String(level.value)] }
            let name = label.text.trimmingCharacters(in: .whitespacesAndNewlines)
            if !name.isEmpty { args += ["--name", name] }
            let tokens = args
            self?.perform(message: "Generating preset…") {
                let options = try SwiftAudioArguments.parse(tokens)
                let results = try SwiftAudioGenerator.generate(options, resources: SwiftAudioLibrary.resourceRoot())
                guard let preset = results.first, results.count == 1 else {
                    throw SwiftAudioError("The designer expected one output preset.")
                }
                let url = try SwiftAudioLibrary.write(preset.data, named: preset.name)
                return ("Installed \(preset.name). Select Apply preset to listen.", SwiftAudioPreset(name: preset.name, url: url))
            }
        }
        return page([group, generate])
    }

    private func select(_ preset: SwiftAudioPreset) {
        if !presets.contains(preset) { presets.append(preset) }
        reloadLibrary(prefer: preset)
        pages.visibleChildName = "library"
    }

    private func perform(message: String, operation: @escaping @Sendable () throws -> (String, SwiftAudioPreset?)) {
        pages.sensitive = false
        report(message)
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let result = Result { try operation() }
            MainContext.idle { [weak self] in
                guard let self else { return }
                self.pages.sensitive = true
                switch result {
                case let .success((message, preset)):
                    if let preset { self.select(preset) }
                    self.report(message)
                case let .failure(error):
                    self.report(error.localizedDescription, isError: true)
                }
            }
        }
    }

    private func report(_ message: String, isError: Bool = false) {
        if isError { feedback.addCSSClass(.error) } else { feedback.removeCSSClass(.error) }
        feedback.text = message
        feedback.visible = true
    }
}
