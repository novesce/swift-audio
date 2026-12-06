// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import XCTest

@testable import SwiftAudioCore

final class LibraryTests: XCTestCase {
  private var temporary: URL!
  override func setUpWithError() throws {
    temporary = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: temporary, withIntermediateDirectories: true)
  }
  override func tearDownWithError() throws { try FileManager.default.removeItem(at: temporary) }

  func testBundleExportsAndInterruptionSafety() throws {
    let presets = try SwiftAudioLibrary.catalog()
    XCTAssertEqual(presets.count, Set(presets.map(\.name)).count)
    XCTAssertTrue(presets.contains { $0.name == "Universal · Tactile" })
    XCTAssertTrue(presets.contains { $0.name.contains("Galaxy Buds4 Pro") })
    for preset in presets {
      let file = try SwiftAudioLibrary.install(preset, to: temporary)
      let original = try Data(contentsOf: preset.url)
      XCTAssertEqual(try Data(contentsOf: file), original)
      XCTAssertThrowsError(
        try SwiftAudioLibrary.write(Data("{}".utf8), named: preset.name, to: temporary))
      XCTAssertEqual(try Data(contentsOf: file), original)
    }
    XCTAssertThrowsError(
      try SwiftAudioLibrary.install(SwiftAudioPreset(name: "../escaped", url: presets[0].url), to: temporary))
    XCTAssertFalse(
      FileManager.default.fileExists(atPath: temporary.appendingPathComponent("escaped.json").path))
  }

  func testLegacyAndShortNamesLoadTheSamePreset() throws {
    let aliases = try SwiftAudioLibrary.presetAliases()
    let catalog = try SwiftAudioLibrary.catalog()
    XCTAssertTrue(Set(aliases.values).isSubset(of: Set(catalog.map(\.name))))
    XCTAssertEqual(aliases.count, Set(aliases.values).count)
    for (old, new) in aliases {
      let preset = try SwiftAudioLibrary.bundledPreset(named: new)
      XCTAssertEqual(try SwiftAudioLibrary.bundledPreset(named: old), preset)
      XCTAssertEqual(try SwiftAudioLibrary.bundledPreset(named: new.replacingOccurrences(of: " · ", with: " - ")), preset)
      XCTAssertEqual(preset.url.deletingPathExtension().lastPathComponent, new)
    }
  }

  func testTactileSpatialPreservesTheTactileChainAndInstallsItsImpulse() throws {
    let root = try SwiftAudioLibrary.resourceRoot()
    let kernel = "Swift Audio Tactile Spatial"
    let source = root.appendingPathComponent("data/irs/\(kernel).irs")
    let impulse = try SwiftAudioDSP.readWAV(source)
    XCTAssertEqual(impulse.rate, 48000)
    XCTAssertEqual(impulse.channels.count, 4)
    let paths = try XCTUnwrap(impulse.channels.first)
    XCTAssertEqual(paths, impulse.channels[3])
    XCTAssertEqual(paths.map(-), impulse.channels[1])
    XCTAssertEqual(paths.map(-), impulse.channels[2])
    XCTAssertLessThan(abs(paths.reduce(0, +)), 1e-6)
    let peak = try XCTUnwrap(paths.indices.max { abs(paths[$0]) < abs(paths[$1]) })
    XCTAssertGreaterThan(peak, 8)
    XCTAssertLessThan(peak, 48)
    XCTAssertGreaterThan(abs(paths[peak]), 0.002)
    for hz in stride(from: 20.0, through: 160, by: 2) {
      let response = paths.enumerated().reduce(FFTValue(1)) { sum, item in
        sum + FFTValue(2 * item.element) * SwiftAudioDSP.oscillator(hz * Double(item.offset), impulse.rate)
      }
      XCTAssertLessThan(abs(20 * log10(response.magnitude)), 0.02)
    }
    for device in ["AirPods Max 2", "Universal"] {
      let base = try SwiftAudioLibrary.bundledPreset(named: "\(device) · Tactile")
      let preset = try SwiftAudioLibrary.bundledPreset(named: "\(device) · Tactile Spatial")
      let installed = try SwiftAudioLibrary.install(preset, to: temporary)
      let installedImpulse = temporary.appendingPathComponent("irs/\(kernel).irs")
      XCTAssertEqual(try Data(contentsOf: source), try Data(contentsOf: installedImpulse))
      func output(_ file: URL) throws -> [String: Any] {
        let doc = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
        return try XCTUnwrap(doc["output"] as? [String: Any])
      }
      var spatial = try output(installed)
      let effects = try XCTUnwrap(spatial["plugins_order"] as? [String])
      let convolver = try XCTUnwrap(effects.firstIndex(of: "convolver#0"))
      XCTAssertEqual(effects.dropFirst(convolver + 1).first, "limiter#0")
      let config = try XCTUnwrap(spatial.removeValue(forKey: "convolver#0") as? [String: Any])
      XCTAssertEqual(config["kernel-name"] as? String, kernel)
      XCTAssertEqual(config["autogain"] as? Bool, false)
      XCTAssertEqual(config["dry"] as? Double, 0)
      XCTAssertEqual(config["wet"] as? Double, 0)
      XCTAssertEqual(config["ir-width"] as? Int, 100)
      spatial["plugins_order"] = effects.filter { $0 != "convolver#0" }
      XCTAssertEqual(spatial as NSDictionary, try output(base.url) as NSDictionary)
    }
  }

  func testCatalogPrefersRenamedFileOnUpgrade() throws {
    let old = "Blend Tight Kick Galaxy S26+ Vocals (Universal)"
    let new = "Universal · Tight Kick"
    let data = temporary.appendingPathComponent("data")
    let presets = temporary.appendingPathComponent("presets")
    for dir in [data, presets] {
      try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }
    try JSONEncoder().encode([old: new]).write(to: data.appendingPathComponent("preset-names.json"))
    let current = presets.appendingPathComponent(new + ".json")
    try Data().write(to: current)
    try Data().write(to: presets.appendingPathComponent(old + ".json"))
    XCTAssertEqual(try SwiftAudioLibrary.catalog(in: temporary), [SwiftAudioPreset(name: new, url: current)])
  }

  func testCLIParsing() throws {
    let options = try SwiftAudioArguments.parse([
      "--atmos", "--angle=45", "--bass", "-2", "--name", "Living room",
    ])
    XCTAssertEqual(
      options.values, ["atmos": "0.75", "angle": "45", "bass": "-2", "name": "Living room"])
    XCTAssertEqual(try SwiftAudioArguments.parse(["--surround", "0"]).values["surround"], "0")
    for invalid in [
      ["--hp", "left", "--universal"], ["--unknown"], ["--hp"], ["--ir-rate", "--tight-kick"],
      ["--tight-kick=yes"], ["--angle", "30.1"], ["--name", "../gone"],
    ] {
      XCTAssertThrowsError(try SwiftAudioArguments.parse(invalid), "\(invalid)")
    }
  }

  func testCalibrationImport() throws {
    let file = temporary.appendingPathComponent("headphone.txt")
    let text =
      "Preamp: -12 dB\nChannel: L R\nFilter 1: OFF PK Fc 100 Hz Gain 8 dB Q 1\nFilter 2: ON PK Fc 1.5 kHz Gain 3 dB Q 1.2\nGraphicEQ: 20 -1; 20000 -1\n"
    try XCTUnwrap(text.data(using: .utf16)).write(to: file)
    let curve = try ASH.eqCurve(file)
    XCTAssertEqual(curve[2048], 2, accuracy: 0.00001)
    XCTAssertEqual(curve[0], -1, accuracy: 0.00001)
    for invalid in [
      "Channel: L\nFilter: ON PK Fc 400 Hz Gain 3 dB Q 1",
      "Filter: ON PK Fc 130 Hz Gain NaN dB Q 1", "GraphicEQ: 10 1; 10 2",
      "Filter: ON PK Fc 120 Hz Gain 3 dB",
    ] {
      try invalid.write(to: file, atomically: true, encoding: .utf8)
      XCTAssertThrowsError(try ASH.eqCurve(file))
    }
  }

  func testStereoSpectrogramMeasuresOppositeAndIndependentTones() {
    func tone(_ hz: Double, _ amp: Double) -> [Double] {
      (0..<SwiftAudioSpectrogram.size).map { sin(2 * .pi * hz * Double($0) / 48000) * amp }
    }
    let left = tone(1500, 0.5)
    let right = tone(6000, 0.25)
    let same = SwiftAudioSpectrogram.power(left: left, right: left)
    XCTAssertEqual(same, SwiftAudioSpectrogram.power(left: left, right: left.map(-)))
    let stereo = SwiftAudioSpectrogram.power(left: left, right: right)
    for (hz, amp) in [(1500.0, 0.5), (6000.0, 0.25)] {
      let row = SwiftAudioSpectrogram.edges.firstIndex(where: { $0 > hz })! - 1
      XCTAssertEqual(stereo[row], amp * amp, accuracy: 1e-6)
    }
    XCTAssertEqual(
      SwiftAudioSpectrogram.power(left: tone(22500, 1), right: tone(22500, 1)).max()!, 0, accuracy: 1e-10
    )
  }

  func testMonitorTracksActualOutputLink() throws {
    let headset: [String: Any] = [
      "name": "headset", "monitor_source": "ear-tap", "properties": ["node.name": "bluez.1"],
    ]
    let speaker: [String: Any] = ["name": "speaker", "monitor_source": "room-tap"]
    let sinks = [headset, speaker, ["name": "easyeffects_sink", "monitor_source": "pre"]]
    func node(_ id: Int, _ name: String) -> [String: Any] {
      ["id": id, "type": "PipeWire:Interface:Node", "info": ["props": ["node.name": name]]]
    }
    func link(_ id: Int) -> [String: Any] {
      [
        "type": "PipeWire:Interface:Link",
        "info": ["input-node-id": id, "output-node-id": 1, "state": "active"],
      ]
    }
    let graph = [node(1, "ee_soe_output_level"), node(2, "bluez.1"), node(3, "speaker"), link(2)]
    XCTAssertEqual(
      try SwiftAudioSpectrogram.monitor(sinks: sinks, defaultSink: "speaker", graph: graph), "ear-tap")
    XCTAssertThrowsError(
      try SwiftAudioSpectrogram.monitor(sinks: sinks, defaultSink: "speaker", graph: graph + [link(3)]))
    XCTAssertEqual(
      try SwiftAudioSpectrogram.monitor(sinks: [speaker, headset], defaultSink: "speaker", graph: []),
      "room-tap")
    XCTAssertThrowsError(
      try SwiftAudioSpectrogram.monitor(sinks: sinks, defaultSink: "speaker", graph: []))
  }

  func testSavedTactileAndCombinedPreserveListeningControls() throws {
    let root = try SwiftAudioLibrary.resourceRoot()
    for profile in ["combined", "tactile"] {
      let options = try SwiftAudioArguments.parse([
        "--tight-kick", "--hp", "AirPods Max 2", "--bass-profile", profile, "--compute", "cpu",
      ])
      let item = try XCTUnwrap(SwiftAudioGenerator.generate(options, resources: root).first)
      let original = try Data(contentsOf: root.appendingPathComponent("presets/\(item.name).json"))
      let expected = try XCTUnwrap(JSONSerialization.jsonObject(with: original) as? NSDictionary)
      XCTAssertEqual(try JSONSerialization.jsonObject(with: item.data) as? NSDictionary, expected)

      let universal = try SwiftAudioArguments.parse([
        "--tight-kick", "--universal", "--bass-profile", profile, "--compute", "cpu",
      ])
      let exported = try XCTUnwrap(SwiftAudioGenerator.generate(universal, resources: root).first)
      let output = try XCTUnwrap(
        (JSONSerialization.jsonObject(with: exported.data) as? [String: NSDictionary])?["output"])
      let ref = try XCTUnwrap(expected["output"] as? NSDictionary)
      for key in ["midside_equalizer#0", "limiter#0"] {
        XCTAssertEqual(output[key] as? NSDictionary, ref[key] as? NSDictionary)
      }
      XCTAssertEqual(
        output["plugins_order"] as? [String],
        ["midside_equalizer#0", "equalizer#0"]
          + (profile == "tactile" ? ["equalizer#1", "multiband_compressor#2"] : []) + ["limiter#0", "level_meter#0"])
      if profile == "tactile" {
        let saved = try SwiftAudioLibrary.bundledPreset(named: "Universal · Tactile")
        let target = try XCTUnwrap(
          (JSONSerialization.jsonObject(with: Data(contentsOf: saved.url)) as? [String: NSDictionary])?["output"])
        XCTAssertEqual(output["equalizer#1"] as? NSDictionary, target["equalizer#1"] as? NSDictionary)
        XCTAssertEqual(output["multiband_compressor#2"] as? NSDictionary, ref["multiband_compressor#2"] as? NSDictionary)
      }
    }
  }

  func testTactileClarityPreservesBassAndCenterSideRouting() throws {
    func output(_ name: String) throws -> [String: Any] {
      let preset = try SwiftAudioLibrary.bundledPreset(named: name)
      let json = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: preset.url)) as? [String: Any])
      return try XCTUnwrap(json["output"] as? [String: Any])
    }
    let airpods = try output("AirPods Max 2 · Tactile")
    let universal = try output("Universal · Tactile")
    let combined = try output("AirPods Max 2 · Combined Bass")
    let eq = try XCTUnwrap(airpods["midside_equalizer#0"] as? [String: Any])
    let base = try XCTUnwrap(combined["midside_equalizer#0"] as? [String: Any])
    XCTAssertEqual(eq as NSDictionary, universal["midside_equalizer#0"] as? NSDictionary)
    var limiter = try XCTUnwrap(airpods["limiter#0"] as? [String: Any])
    XCTAssertEqual(limiter["release"] as? Double, 10)
    limiter["release"] = 35.0
    XCTAssertEqual(limiter as NSDictionary, combined["limiter#0"] as? NSDictionary)
    XCTAssertEqual(eq["input-gain"] as? Double, base["input-gain"] as? Double)
    XCTAssertEqual(eq["output-gain"] as? Double, base["output-gain"] as? Double)
    XCTAssertEqual(eq["num-bands"] as? Int, 32)
    for channel in ["mid", "side"] {
      let bank = try XCTUnwrap(eq[channel] as? [String: [String: Any]])
      let original = try XCTUnwrap(base[channel] as? [String: [String: Any]])
      // Combined Bass's original filters and the existing Galaxy vocal EQ stay intact.
      for index in 0..<28 where !(21...23).contains(index) {
        XCTAssertEqual(bank["band\(index)"]! as NSDictionary, original["band\(index)"]! as NSDictionary)
      }
      XCTAssertEqual(bank["band21"]?["frequency"] as? Double, 105)
      XCTAssertEqual(bank["band21"]?["gain"] as? Double, 1.1)
      let additions = try (28...31).compactMap { index -> NativeBand? in
        let b = try XCTUnwrap(bank["band\(index)"])
        let kind = try XCTUnwrap(b["type"] as? String)
        if kind == "Off" { return nil }
        return NativeBand(kind, try XCTUnwrap(b["frequency"] as? Double),
                          try XCTUnwrap(b["gain"] as? Double), try XCTUnwrap(b["q"] as? Double))
      }
      for rate in [44100, 48000, 88200, 96000, 176400, 192000] {
        let sections = additions.map { $0.coefficients(rate) }
        func response(_ hz: Double) -> FFTValue {
          let z = SwiftAudioDSP.oscillator(hz, rate)
          return sections.reduce(FFTValue(1)) { $0 * $1.response(z) }
        }
        for hz in stride(from: 20.0, through: 125, by: 0.5) {
          XCTAssertLessThan(abs(20 * log10(response(hz).magnitude)), 0.12)
          let before = response(hz - 0.05), after = response(hz + 0.05)
          let phaseDelta = atan2(after.i, after.r) - atan2(before.i, before.r)
          XCTAssertLessThan(abs(1000 * phaseDelta / (2 * .pi * 0.1)), 0.2)
        }
        if channel == "mid" {
          XCTAssertGreaterThan(20 * log10(response(700).magnitude), 1.25)
          XCTAssertGreaterThan(20 * log10(response(2700).magnitude), 1.75)
          for hz in stride(from: 900.0, through: 4500, by: 10) {
            XCTAssertLessThan(20 * log10(response(hz).magnitude), 3.5)
          }
        }
      }
      if channel == "side" {
        XCTAssertEqual(bank["band28"]?["type"] as? String, "Off")
        XCTAssertEqual(bank["band29"]?["type"] as? String, "Off")
        XCTAssertEqual(bank["band30"]?["type"] as? String, "Off")
      }
    }
  }

  func testTactileTrebleRestorationMatchesStockAtDesignRate() throws {
    for name in ["AirPods Max 2 · Tactile", "Universal · Tactile"] {
      let preset = try SwiftAudioLibrary.bundledPreset(named: name)
      let document = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: preset.url)) as? [String: Any])
      let output = try XCTUnwrap(document["output"] as? [String: Any])
      let order = try XCTUnwrap(output["plugins_order"] as? [String])
      let restore = try XCTUnwrap(output["equalizer#1"] as? [String: Any])
      XCTAssertEqual(restore["left"] as? NSDictionary, restore["right"] as? NSDictionary)
      let restoreBank = try XCTUnwrap(restore["left"] as? [String: [String: Any]])
      let rate = 48000
      func gain(_ config: [String: Any], _ channel: String, _ hz: Double) throws -> Double {
        let bank = try XCTUnwrap(config[channel] as? [String: [String: Any]])
        return try bank.values.reduce((config["input-gain"] as? Double ?? 0)
          + (config["output-gain"] as? Double ?? 0)) { value, b in
          let kind = try XCTUnwrap(b["type"] as? String)
          if kind == "Off" { return value }
          let filter = DSPBiquad(kind, try XCTUnwrap(b["frequency"] as? Double),
            try XCTUnwrap(b["gain"] as? Double), try XCTUnwrap(b["q"] as? Double), rate)
          return value + filter.db(at: hz, rate: rate)
        }
      }
      XCTAssertFalse(restoreBank.isEmpty)
      let clarityBands = restoreBank.filter { key, _ in
        (Int(key.dropFirst("band".count)) ?? -1) >= 6
      }
      XCTAssertFalse(clarityBands.isEmpty)
      for hz in stride(from: 20.0, through: 125, by: 1) {
        XCTAssertLessThan(abs(try gain(restore, "left", hz)), 0.07)
      }
      for designRate in [44100, 48000, 88200, 96000, 176400, 192000] {
        let filters = try clarityBands.values.map { band in
          DSPBiquad(try XCTUnwrap(band["type"] as? String),
            try XCTUnwrap(band["frequency"] as? Double), try XCTUnwrap(band["gain"] as? Double),
            try XCTUnwrap(band["q"] as? Double), designRate)
        }
        func delta(_ hz: Double) -> Double {
          filters.reduce(0) { $0 + $1.db(at: hz, rate: designRate) }
        }
        for hz in stride(from: 20.0, through: 160, by: 1) {
          XCTAssertLessThan(abs(delta(hz)), 0.10)
        }
        for hz in stride(from: 1000.0, through: 3000, by: 20) {
          XCTAssertLessThan(abs(delta(hz)), 0.15)
        }
        XCTAssertGreaterThan(delta(420), 1.1)
        XCTAssertLessThan(delta(420), 1.5)
      }
      for channel in ["mid", "side"] {
        for hz in stride(from: 6000.0, through: 16000, by: 100) {
          var total = 0.0
          for key in order where key.contains("equalizer#") {
            let config = try XCTUnwrap(output[key] as? [String: Any])
            total += try gain(config, key.hasPrefix("midside") ? channel : "left", hz)
          }
          XCTAssertLessThan(abs(total), 0.8, "\(name) \(channel) at \(hz) Hz")
        }
      }
    }
  }
}
