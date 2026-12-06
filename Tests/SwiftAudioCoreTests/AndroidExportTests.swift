// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import FoundationXML
import XCTest
@testable import SwiftAudioCore

final class AndroidExportTests: XCTestCase {
  private var temporary: URL!

  override func setUpWithError() throws {
    temporary = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: temporary, withIntermediateDirectories: true)
  }

  override func tearDownWithError() throws {
    try FileManager.default.removeItem(at: temporary)
  }

  private func entry(_ name: String, in url: URL) throws -> String {
    String(decoding: try SystemTool.run("tar", ["-xOf", url.path, name]), as: UTF8.self)
  }

  func testImportablePresetsRetainMidSideBassVocalsAndLimiter() throws {
    for name in ["AirPods Max 2 · Combined Bass", "AirPods Max 2 · Tactile",
                 "Universal · Combined Bass", "Universal · Galaxy Vocals"] {
      let preset = try SwiftAudioLibrary.bundledPreset(named: name)
      let url = temporary.appendingPathComponent(name + ".tar")
      try SwiftAudioAndroidExport.write(preset, to: url)
      let entries = String(decoding: try SystemTool.run("tar", ["-tf", url.path]), as: UTF8.self)
        .split(separator: "\n").map(String.init)
      XCTAssertEqual(entries.count, 15)
      XCTAssertEqual(Set(entries).count, entries.count)
      for entryName in entries where entryName.hasSuffix(".xml") {
        let xml = try entry(entryName, in: url)
        XCTAssertTrue(XMLParser(data: Data(xml.utf8)).parse(), entryName)
      }
      let script = try entry("liveprog", in: url)
      XCTAssertTrue(script.contains("mid = (spl0 + spl1) * 0.5"))
      XCTAssertTrue(script.contains("spl0 = mid + side; spl1 = mid - side;"))
      XCTAssertTrue(script.contains("srate * 0.49"))
      let output = try XCTUnwrap((JSONSerialization.jsonObject(with: Data(contentsOf: preset.url)) as? [String: Any])?["output"] as? [String: Any])
      let order = try XCTUnwrap(output["plugins_order"] as? [String])
      for (index, effect) in order.enumerated() where effect.contains("equalizer#") {
        let config = try XCTUnwrap(output[effect] as? [String: Any])
        let count = try XCTUnwrap(config["num-bands"] as? Int)
        let channels = effect.hasPrefix("midside") ? ["mid", "side"] : ["left", "right"]
        for channel in 0..<2 {
          let key = channel == 1 && config["split-channels"] as? Bool != true ? channels[0] : channels[channel]
          let bank = try XCTUnwrap(config[key] as? [String: [String: Any]])
          for band in 0..<count {
            let b = try XCTUnwrap(bank["band\(band)"])
            guard let type = b["type"] as? String, type != "Off" else { continue }
            let kind = try XCTUnwrap(["Bell", "Hi-pass", "Lo-pass", "Lo-shelf", "Hi-shelf"].firstIndex(of: type))
            let hz = try XCTUnwrap(b["frequency"] as? Double)
            let gain = try XCTUnwrap(b["gain"] as? Double)
            let q = try XCTUnwrap(b["q"] as? Double)
            XCTAssertTrue(script.contains("eq\(index)_\(channel)_\(band).configure(\(kind), \(hz), \(gain), \(q));"))
          }
        }
      }
      XCTAssertTrue(try entry("dsp_bass.xml", in: url).contains("value=\"false\""))
      XCTAssertTrue(try entry("dsp_output_control.xml", in: url).contains("name=\"output_postgain\" value=\"0.0\""))
      let threshold = name.contains("Galaxy Vocals") ? "-1.0" : "-1.5"
      XCTAssertTrue(try entry("dsp_output_control.xml", in: url).contains("name=\"limiter_threshold\" value=\"\(threshold)\""))
      XCTAssertEqual(try entry("metadata", in: url), "version=3\nmin_version_code=26\nliveprog_included=true\n")
    }
  }

  func testRepeatedExportsInstallFreshScripts() throws {
    let preset = try SwiftAudioLibrary.bundledPreset(named: "AirPods Max 2 · Combined Bass")
    let url = temporary.appendingPathComponent("preset.tar")
    try SwiftAudioAndroidExport.write(preset, to: url)
    let first = try entry("dsp_liveprog.xml", in: url)
    try SwiftAudioAndroidExport.write(preset, to: url)
    let second = try entry("dsp_liveprog.xml", in: url)
    XCTAssertNotEqual(first, second)
    XCTAssertTrue(first.contains("Liveprog/SwiftAudio-"))
    XCTAssertTrue(first.contains(".eel</string>"))
  }

  func testUnsupportedEffectsFailBeforeReplacingAnExistingExport() throws {
    let data = Data("""
      {"output":{"plugins_order":["compressor#0"],"compressor#0":{"bypass":false}}}
      """.utf8)
    let input = temporary.appendingPathComponent("unsupported.json")
    try data.write(to: input)
    let output = temporary.appendingPathComponent("keep.tar")
    let original = Data("keep this export".utf8)
    try original.write(to: output)
    XCTAssertThrowsError(try SwiftAudioAndroidExport.write(SwiftAudioPreset(name: "Unsupported", url: input), to: output))
    XCTAssertEqual(try Data(contentsOf: output), original)
    XCTAssertThrowsError(try SwiftAudioAndroidExport.archive(data, named: "../escape"))
  }

  func testMalformedAndReorderedEffectsAreRejected() throws {
    let preset = try SwiftAudioLibrary.bundledPreset(named: "AirPods Max 2 · Combined Bass")
    var document = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: preset.url)) as? [String: Any])
    var output = try XCTUnwrap(document["output"] as? [String: Any])
    var eq = try XCTUnwrap(output["midside_equalizer#0"] as? [String: Any])
    let originalEQ = eq
    eq["input-gain"] = true
    output["midside_equalizer#0"] = eq
    document["output"] = output
    XCTAssertThrowsError(try SwiftAudioAndroidExport.archive(JSONSerialization.data(withJSONObject: document), named: "Invalid"))
    output["midside_equalizer#0"] = originalEQ
    output["plugins_order"] = ["limiter#0", "midside_equalizer#0"]
    document["output"] = output
    XCTAssertThrowsError(try SwiftAudioAndroidExport.archive(JSONSerialization.data(withJSONObject: document), named: "Reordered"))
  }
}
