// SPDX-License-Identifier: GPL-3.0-only
import SwiftAudioCore
import Foundation
import Glibc

private func locate(_ name: String) throws -> SwiftAudioPreset {
  let url = URL(fileURLWithPath: (name as NSString).expandingTildeInPath)
  if url.pathExtension.lowercased() == "json", FileManager.default.fileExists(atPath: url.path) {
    return SwiftAudioPreset(name: url.deletingPathExtension().lastPathComponent, url: url)
  }
  return try SwiftAudioLibrary.bundledPreset(named: name)
}

private func run(_ args: [String]) throws {
  switch args.first {
  case "-h", "--help", "help":
    print(SwiftAudioArguments.help)
  case "spectrogram":
    try SwiftAudioSpectrogram.run(Array(args.dropFirst()))
  case "list":
    guard args.count == 1 else { throw SwiftAudioError("Usage: swift-audio list") }
    for item in try SwiftAudioLibrary.catalog() { print(item.name) }
  case "export-android":
    guard args.count >= 2 else {
      throw SwiftAudioError("Usage: swift-audio export-android NAME [--out DIR]")
    }
    let options = try SwiftAudioArguments.parse(Array(args.dropFirst(2)))
    guard options.flags.isEmpty, Set(options.values.keys).isSubset(of: ["out"]) else {
      throw SwiftAudioError("Usage: swift-audio export-android NAME [--out DIR]")
    }
    let folder = destination(options) ?? URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
    let name = args[1].replacingOccurrences(of: " - ", with: " · ")
    let url: URL
    if name == SwiftAudioAndroidExport.samsungKickName {
      url = try SwiftAudioAndroidExport.writeSamsungKick(to: folder.appendingPathComponent(name + ".tar"))
    } else {
      let item = try locate(args[1])
      url = try SwiftAudioAndroidExport.write(item, to: folder.appendingPathComponent(item.name + ".tar"))
    }
    print(url.path)
    print("Import this file in RootlessJamesDSP’s Presets menu. The archive includes the generated DSP, and JamesDSP handles output limiting.")
  case "install", "apply":
    guard args.count >= 2 else { throw SwiftAudioError("Supply a preset name or a JSON file.") }
    let item = try locate(args[1])
    if args[0] == "apply" {
      guard args.count == 2 else { throw SwiftAudioError("Usage: swift-audio apply NAME") }
      try SwiftAudioLibrary.apply(item)
      print("Loaded \(item.name) in EasyEffects.")
    } else {
      let options = try SwiftAudioArguments.parse(Array(args.dropFirst(2)))
      guard options.flags.isEmpty, Set(options.values.keys).isSubset(of: ["ee-dir", "out"]) else {
        throw SwiftAudioError("Usage: swift-audio install NAME [--out DIR]")
      }
      let url = try SwiftAudioLibrary.install(item, to: destination(options))
      print(url.path)
    }
  default:
    let options = try SwiftAudioArguments.parse(args)
    if options.flags.contains("list-rooms") {
      for room in try SwiftAudioArguments.listRooms() { print(room) }
      return
    }
    if let query = options.values["find-hp"] {
      for hp in try SwiftAudioArguments.findHeadphones(query) { print(hp) }
      return
    }
    let rendered = try SwiftAudioGenerator.generate(options, resources: SwiftAudioLibrary.resourceRoot())
    for preset in rendered {
      let url = try SwiftAudioLibrary.write(preset.data, named: preset.name, to: destination(options))
      print(url.path)
    }
  }
}

private func destination(_ options: GenerationOptions) -> URL? {
  (options.values["out"] ?? options.values["ee-dir"]).map {
    URL(fileURLWithPath: ($0 as NSString).expandingTildeInPath)
  }
}

do { try run(Array(CommandLine.arguments.dropFirst())) } catch {
  FileHandle.standardError.write(Data("Swift Audio: \(error.localizedDescription)\n".utf8))
  exit(EXIT_FAILURE)
}
