// SPDX-License-Identifier: GPL-3.0-only
import Foundation

public struct SwiftAudioError: LocalizedError, CustomStringConvertible {
  public let description: String
  public var errorDescription: String? { description }
  public init(_ message: String) { description = message }
}

/// Invoke a desktop tool without a shell. Drain stdout before waiting (the ASH index exceeds a pipe buffer).
enum SystemTool {
  static func location(_ name: String) -> URL? {
    let paths = ProcessInfo.processInfo.environment["PATH"] ?? "/usr/local/bin:/usr/bin:/bin"
    return paths.split(separator: ":").map {
      URL(fileURLWithPath: String($0)).appendingPathComponent(name)
    }
    .first { FileManager.default.isExecutableFile(atPath: $0.path) }
  }

  @discardableResult
  static func run(_ name: String, _ arguments: [String]) throws -> Data {
    guard let executable = location(name) else {
      throw SwiftAudioError("Install \(name) to use this command.")
    }
    let process = Process()
    process.executableURL = executable
    process.arguments = arguments
    let output = Pipe()
    process.standardOutput = output
    try process.run()
    let result = output.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    guard process.terminationStatus == 0 else {
      throw SwiftAudioError("\(name) failed with exit status \(process.terminationStatus).")
    }
    return result
  }

  /// Run a command that normally returns at once. Returns false when it is still running after
  /// `seconds`; the process is then left running on its own.
  static func finishes(_ name: String, _ arguments: [String], within seconds: Double) throws -> Bool {
    guard let executable = location(name) else {
      throw SwiftAudioError("Install \(name) to use this command.")
    }
    let process = Process()
    process.executableURL = executable
    process.arguments = arguments
    process.standardInput = FileHandle.nullDevice
    process.standardOutput = FileHandle.nullDevice
    process.standardError = FileHandle.nullDevice
    try process.run()
    let deadline = Date().addingTimeInterval(seconds)
    while process.isRunning {
      if Date() >= deadline { return false }
      Thread.sleep(forTimeInterval: 0.1)
    }
    guard process.terminationStatus == 0 else {
      throw SwiftAudioError("\(name) failed with exit status \(process.terminationStatus).")
    }
    return true
  }
}

public struct SwiftAudioPreset: Sendable, Hashable {
  public let name: String
  public let url: URL
  public init(name: String, url: URL) {
    self.name = name
    self.url = url
  }
}

public enum SwiftAudioLibrary {
  private static let fm = FileManager.default
  public static func resourceRoot() throws -> URL {
    let env = ProcessInfo.processInfo.environment
    var candidates: [URL] = []
    if let override = env["SWIFT_AUDIO_RESOURCE_DIR"], !override.isEmpty {
      candidates = [URL(fileURLWithPath: override)]
    } else {
      // Executable-relative discovery supports both user and distro installations.
      let executable = URL(fileURLWithPath: try fm.destinationOfSymbolicLink(atPath: "/proc/self/exe"))
      let parent = executable.deletingLastPathComponent()
      candidates.append(
        parent.deletingLastPathComponent().appendingPathComponent("share/swift-audio"))
      var directory = parent
      while directory.path != "/" {
        if fm.fileExists(atPath: directory.appendingPathComponent("Package.swift").path) {
          candidates.append(directory)
          break
        }
        directory.deleteLastPathComponent()
      }
      candidates.append(URL(fileURLWithPath: "/usr/share/swift-audio"))
    }
    guard
      let root = candidates.first(where: {
        fm.fileExists(atPath: $0.appendingPathComponent("data/voicings.json").path)
          && fm.fileExists(atPath: $0.appendingPathComponent("presets").path)
      })
    else {
      throw SwiftAudioError(
        "The Swift Audio preset library could not be located. Set SWIFT_AUDIO_RESOURCE_DIR to the installed data directory or repository root."
      )
    }
    return root
  }

  public static func presetAliases() throws -> [String: String] {
    try presetAliases(in: resourceRoot())
  }

  private static func presetAliases(in root: URL) throws -> [String: String] {
    let url = root.appendingPathComponent("data/preset-names.json")
    return try JSONDecoder().decode([String: String].self, from: Data(contentsOf: url))
  }

  public static func catalog() throws -> [SwiftAudioPreset] { try catalog(in: resourceRoot()) }

  public static func bundledPreset(named name: String) throws -> SwiftAudioPreset {
    let aliases = try presetAliases()
    let canonical = aliases[name] ?? name.replacingOccurrences(of: " - ", with: " · ")
    guard let item = try catalog().first(where: { $0.name == canonical }) else {
      throw SwiftAudioError("No bundled preset named '\(name)'. Use swift-audio list or supply a JSON file.")
    }
    return item
  }

  static func catalog(in root: URL) throws -> [SwiftAudioPreset] {
    let aliases = try presetAliases(in: root)
    var result: [String: SwiftAudioPreset] = [:]
    for dir in ["presets", "headset-presets"] {
      let folder = root.appendingPathComponent(dir)
      guard
        let files = fm.enumerator(
          at: folder, includingPropertiesForKeys: [.isRegularFileKey],
          options: [.skipsHiddenFiles])
      else { continue }
      for case let url as URL in files where url.pathExtension.lowercased() == "json" {
        guard try url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else {
          continue
        }
        let stem = url.deletingPathExtension().lastPathComponent
        let name = aliases[stem] ?? stem
        // Upgrades can leave an old bundled file next to its renamed successor.
        if name == stem || result[name] == nil {
          result[name] = SwiftAudioPreset(name: name, url: url)
        }
      }
    }
    return result.values.sorted { $0.name < $1.name }
  }

  static func checkedName(_ name: String) throws {
    guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
      ![".", ".."].contains(name), !name.contains("/"),
      name.rangeOfCharacter(from: .controlCharacters) == nil
    else {
      throw SwiftAudioError("Use a preset name without path separators or control characters.")
    }
  }

  public static func validPreset(_ data: Data) throws {
    _ = try presetOutput(data)
  }

  private static func presetOutput(_ data: Data) throws -> [String: Any] {
    guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
      let output = json["output"] as? [String: Any],
      let order = output["plugins_order"] as? [String],
      Set(order).count == order.count, order.allSatisfy({ output[$0] is [String: Any] })
    else {
      throw SwiftAudioError(
        "The file must contain an EasyEffects output preset with a valid plugins_order.")
    }
    return output
  }

  public static var defaultDirectory: URL {
    let home = fm.homeDirectoryForCurrentUser
    let flatpak = home.appendingPathComponent(
      ".var/app/com.github.wwmm.easyeffects/data/easyeffects")
    var isDirectory: ObjCBool = false
    if fm.fileExists(atPath: flatpak.path, isDirectory: &isDirectory), isDirectory.boolValue {
      return flatpak
    }
    let xdg = ProcessInfo.processInfo.environment["XDG_DATA_HOME"]
    let data = xdg.flatMap { $0.hasPrefix("/") ? URL(fileURLWithPath: $0) : nil }
    return (data ?? home.appendingPathComponent(".local/share")).appendingPathComponent(
      "easyeffects")
  }

  /// Destination is the EasyEffects data directory. Installation never changes the active preset.
  @discardableResult
  public static func write(_ data: Data, named name: String, to directory: URL? = nil) throws -> URL
  {
    try checkedName(name)
    let settings = try presetOutput(data)
    let library = directory ?? defaultDirectory
    try installBundledImpulses(for: settings, in: library)
    let output = library.appendingPathComponent("output", isDirectory: true)
    try fm.createDirectory(at: output, withIntermediateDirectories: true)
    let url = output.appendingPathComponent(name + ".json")
    try data.write(to: url, options: .atomic)
    return url
  }

  private static func installBundledImpulses(for output: [String: Any], in library: URL) throws {
    let effects = output["plugins_order"] as? [String] ?? []
    let convolvers = effects.filter { $0.hasPrefix("convolver#") }
    guard !convolvers.isEmpty, let resources = try? resourceRoot() else { return }
    for effect in convolvers {
      guard let config = output[effect] as? [String: Any], config["bypass"] as? Bool != true,
        let kernel = config["kernel-name"] as? String, (try? checkedName(kernel)) != nil else { continue }
      let filename = kernel + ".irs"
      let source = resources.appendingPathComponent("data/irs").appendingPathComponent(filename)
      // Presets imported from elsewhere can refer to a kernel already in EasyEffects.
      guard fm.fileExists(atPath: source.path) else { continue }
      let folder = library.appendingPathComponent("irs", isDirectory: true)
      let impulse = try Data(contentsOf: source)
      let destination = folder.appendingPathComponent(filename)
      if (try? Data(contentsOf: destination)) == impulse { continue }
      try fm.createDirectory(at: folder, withIntermediateDirectories: true)
      try impulse.write(to: destination, options: .atomic)
    }
  }

  @discardableResult
  public static func install(_ preset: SwiftAudioPreset, to directory: URL? = nil) throws -> URL {
    try write(Data(contentsOf: preset.url), named: preset.name, to: directory)
  }

  /// Install to the selected native/Flatpak EasyEffects library, then request playback.
  public static func apply(_ preset: SwiftAudioPreset) throws {
    try install(preset)
    let flatpak = fm.homeDirectoryForCurrentUser.appendingPathComponent(
      ".var/app/com.github.wwmm.easyeffects/data/easyeffects")
    let command: (String, [String]) =
      defaultDirectory.standardizedFileURL == flatpak.standardizedFileURL
      ? ("flatpak", ["run", "com.github.wwmm.easyeffects", "-l", preset.name])
      : ("easyeffects", ["-l", preset.name])
    // With EasyEffects already running, the request is handed over and the command returns.
    // Otherwise the command becomes EasyEffects itself and keeps running, so stop waiting,
    // leave it open and repeat the request once it is ready to receive it.
    if try SystemTool.finishes(command.0, command.1, within: 3) { return }
    for _ in 0..<5 {
      Thread.sleep(forTimeInterval: 1)
      if try SystemTool.finishes(command.0, command.1, within: 3) { return }
    }
    throw SwiftAudioError("EasyEffects started but did not confirm the preset. Select it in EasyEffects.")
  }
}
