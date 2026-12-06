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
    for name in ["AirPods Max 2 · Combined Bass", "AirPods Max 2 · Tactile", "AirPods Max 2 · Tactile Spatial",
                 "Universal · Combined Bass", "Universal · Tactile", "Universal · Tactile Spatial",
                 "Universal · Galaxy Vocals"] {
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
      if name.contains("Tactile") {
        XCTAssertTrue(script.contains("_env ="))
        XCTAssertTrue(script.contains("_left["))
        XCTAssertTrue(try entry("dsp_output_control.xml", in: url).contains("name=\"limiter_release\" value=\"10.0\""))
      } else {
        XCTAssertFalse(script.contains("_env ="))
      }
      if name.hasSuffix(" · Tactile Spatial") {
        let root = try SwiftAudioLibrary.resourceRoot()
        let kernel = root.appendingPathComponent("data/irs/\(AndroidSpatial.kernelName).irs")
        let taps = try XCTUnwrap(SwiftAudioDSP.readWAV(kernel).channels.first)
        let encoded = taps.map { abs($0) >= Double(Float.leastNormalMagnitude) ? String(Float($0)) : "0" }
          .joined(separator: ",")
        XCTAssertTrue(script.contains("importFLTFromStr(\"\(encoded)\", spatial_original)"))
        let bass = try XCTUnwrap(script.range(of: "_filter(", options: .backwards))
        let spatial = try XCTUnwrap(script.range(of: "spatial_delta = FIRProcess"))
        let trim = try XCTUnwrap(script.range(of: "spl0 *=", options: .backwards))
        XCTAssertLessThan(bass.lowerBound, spatial.lowerBound)
        XCTAssertLessThan(spatial.lowerBound, trim.lowerBound)
        XCTAssertTrue(try entry("dsp_convolver.xml", in: url).contains("value=\"false\""))
      } else {
        XCTAssertFalse(script.contains("FIRProcess"))
      }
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

  func testSamsungKickRetainsAirPodsSpatialChainAndChangesPeakHandling() throws {
    let base = try SwiftAudioLibrary.bundledPreset(named: "AirPods Max 2 · Tactile Spatial")
    let original = temporary.appendingPathComponent("original.tar")
    let samsung = temporary.appendingPathComponent("samsung.tar")
    try SwiftAudioAndroidExport.write(base, to: original)
    try SwiftAudioAndroidExport.writeSamsungKick(to: samsung)
    let standardScript = try entry("liveprog", in: original)
    let samsungScript = try entry("liveprog", in: samsung)
    let standardStages = try XCTUnwrap(standardScript.components(separatedBy: "@sample\n").last)
      .trimmingCharacters(in: .whitespacesAndNewlines)
    let samsungStages = try XCTUnwrap(samsungScript.components(separatedBy: "@sample\n").last)
    XCTAssertTrue(samsungScript.hasPrefix("desc: Swift Audio · Tactile Spatial · Samsung Kick\n"))
    XCTAssertTrue(samsungStages.hasPrefix(standardStages + "\n"))
    XCTAssertTrue(samsungStages.contains("kick_read = (kick_pos - kick_latency) & kick_mask;"))
    XCTAssertFalse(standardScript.contains("kick_latency"))
    let standardOutput = try entry("dsp_output_control.xml", in: original)
    let samsungOutput = try entry("dsp_output_control.xml", in: samsung)
    XCTAssertTrue(standardOutput.contains("name=\"limiter_release\" value=\"10.0\""))
    XCTAssertEqual(samsungOutput, standardOutput.replacingOccurrences(
      of: "name=\"limiter_release\" value=\"10.0\"", with: "name=\"limiter_release\" value=\"1.5\""))
    XCTAssertEqual(try entry("metadata", in: original), try entry("metadata", in: samsung))
  }

  func testBassControlRejectsUnsupportedRoutingAndDynamics() throws {
    let preset = try SwiftAudioLibrary.bundledPreset(named: "AirPods Max 2 · Tactile")
    let json = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: preset.url)) as? [String: Any])
    let output = try XCTUnwrap(json["output"] as? [String: Any])
    let original = try XCTUnwrap(output["multiband_compressor#2"] as? [String: Any])
    XCTAssertNoThrow(try BassPeakControl(original))
    for (key, value) in [("compressor-mode", "Classic" as Any), ("slope", "12 dB/oct" as Any),
                         ("stereo-split", true as Any), ("wet", true as Any), ("dry", 0.0 as Any)] {
      var control = original
      control[key] = value
      XCTAssertThrowsError(try BassPeakControl(control), key)
    }
    for (band, key, value) in [("band0", "ratio", true as Any), ("band0", "sidechain-mode", "RMS" as Any),
                               ("band1", "compressor-enable", true as Any), ("band2", "enable-band", true as Any),
                               ("band0", "sidechain-lookahead", 100.0 as Any)] {
      var control = original
      var settings = try XCTUnwrap(control[band] as? [String: Any])
      settings[key] = value
      control[band] = settings
      XCTAssertThrowsError(try BassPeakControl(control), "\(band) \(key)")
    }
    var reordered = output
    reordered["plugins_order"] = ["midside_equalizer#0", "limiter#0", "multiband_compressor#2"]
    XCTAssertThrowsError(try SwiftAudioAndroidExport.archive(
      JSONSerialization.data(withJSONObject: ["output": reordered]), named: "Invalid order"))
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

  func testSpatialExportRejectsDifferentKernelsAndConvolverControls() throws {
    let preset = try SwiftAudioLibrary.bundledPreset(named: "AirPods Max 2 · Tactile Spatial")
    let data = try Data(contentsOf: preset.url)
    let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
    let output = try XCTUnwrap(json["output"] as? [String: Any])
    let convolver = try XCTUnwrap(output["convolver#0"] as? [String: Any])
    for (key, value) in [("kernel-name", "../Unknown" as Any), ("ir-width", 75 as Any),
                         ("wet", -6 as Any), ("dry", false as Any), ("autogain", true as Any)] {
      var modified = output
      var controls = convolver
      controls[key] = value
      modified["convolver#0"] = controls
      XCTAssertThrowsError(try SwiftAudioAndroidExport.archive(
        JSONSerialization.data(withJSONObject: ["output": modified]), named: preset.name), key)
    }
    var modified = output
    modified["plugins_order"] = ["midside_equalizer#0", "limiter#0", "convolver#0"]
    XCTAssertThrowsError(try SwiftAudioAndroidExport.archive(
      JSONSerialization.data(withJSONObject: ["output": modified]), named: preset.name))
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
