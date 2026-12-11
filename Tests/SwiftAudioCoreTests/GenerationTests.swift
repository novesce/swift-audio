import Foundation
// SPDX-License-Identifier: GPL-3.0-only
import XCTest

@testable import SwiftAudioCore

final class GenerationTests: XCTestCase {
  private func design(_ args: [String]) throws -> (name: String, body: [String: Any]) {
    let opts = try SwiftAudioArguments.parse(args)
    let rendered = try SwiftAudioGenerator.generate(opts, resources: SwiftAudioLibrary.resourceRoot())
    let result = try XCTUnwrap(rendered.first)
    let object = try XCTUnwrap(JSONSerialization.jsonObject(with: result.data) as? [String: Any])
    return (result.name, try XCTUnwrap(object["output"] as? [String: Any]))
  }

  func testUniversalStockResponseAndLimiterVariants() throws {
    let args = ["--tight-kick", "--compute", "cpu", "--universal"]
    let stock = try design(args)
    XCTAssertEqual(stock.name, "Universal · Tight Kick")
    let file = try SwiftAudioLibrary.resourceRoot().appendingPathComponent("presets/\(stock.name).json")
    let saved = try XCTUnwrap(
      JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: NSDictionary])
    XCTAssertEqual(stock.body as NSDictionary, saved["output"])
    let limited = try design(args + ["--limiter"])
    XCTAssertEqual(
      limited.body["plugins_order"] as? [String],
      ["midside_equalizer#0", "limiter#0", "level_meter#0"])
    let originalEQ = try XCTUnwrap(stock.body["midside_equalizer#0"] as? [String: Any])
    let limitedEQ = try XCTUnwrap(limited.body["midside_equalizer#0"] as? [String: Any])
    for bank in ["mid", "side"] {
      XCTAssertEqual(originalEQ[bank] as? NSDictionary, limitedEQ[bank] as? NSDictionary)
    }
    let trim = try design(args + ["--no-limiter", "--level", "-2"])
    let trimmedEQ = try XCTUnwrap(trim.body["midside_equalizer#0"] as? [String: Any])
    XCTAssertEqual(
      try XCTUnwrap(trimmedEQ["input-gain"] as? Double),
      try XCTUnwrap(originalEQ["input-gain"] as? Double) - 2, accuracy: 1e-8)
    XCTAssertEqual(limited.name, "Universal · Tight Kick (Limiter)")
    XCTAssertEqual(trim.name, "Universal · Tight Kick (No Limiter)")
  }

  func testDeviceChainsAndAlternateGraphRate() throws {
    let laptop = try design(["--laptop-sharp", "--speakers", "laptop"])
    XCTAssertEqual(
      laptop.body["plugins_order"] as? [String],
      ["filter#0", "compressor#0", "equalizer#0", "limiter#0"])
    let binaural = try design(["--binaural"])
    XCTAssertEqual(laptop.name, "Laptop · Sharp")
    XCTAssertEqual(binaural.name, "Universal · Binaural")
    XCTAssertNil(binaural.body["crossfeed#0"])
    let custom = try design([
      "--tight-kick", "--universal", "--ir-rate", "96000", "--compute", "cpu",
    ])
    XCTAssertEqual(custom.name, "Universal · Tight Kick (96 kHz)")
    XCTAssertEqual(
      custom.body["plugins_order"] as? [String], ["midside_equalizer#0", "level_meter#0"])
    let settings = try XCTUnwrap(custom.body["midside_equalizer#0"] as? [String: Any])
    let gain = try XCTUnwrap(settings["input-gain"] as? Double)
    let bound = try SwiftAudioDSP.headroom(
      [("midside_equalizer#0", settings)], rate: 96000, transients: true)
    XCTAssertLessThanOrEqual(20 * log10(bound) + gain, -0.99)
  }

  func testGeneratedNamesDistinguishTuningsAndKeepCustomLabels() throws {
    let base = ["--tight-kick", "--compute", "cpu"]
    let universal = base + ["--universal"]
    XCTAssertEqual(try design(universal + ["--binaural"]).name, "Universal · Binaural Kick")
    XCTAssertEqual(
      try design(universal + ["--clear-mids"]).name, "Universal · Tight Kick (Clear Mids)")
    XCTAssertEqual(
      try design(universal + ["--original-mids"]).name, "Universal · Tight Kick (Original Mids)")
    XCTAssertEqual(
      try design(universal + ["--samsung-mids"]).name, "Universal · Tight Kick (Galaxy Mids)")
    let airpods = base + ["--hp", "AirPods Max 2"]
    XCTAssertEqual(try design(airpods).name, "AirPods Max 2 · Tight Kick")
    XCTAssertEqual(
      try design(airpods + ["--bass-profile", "tactile"]).name, "AirPods Max 2 · Tactile")
    XCTAssertEqual(
      try design(airpods + ["--name", "Studio Pair", "--bass-profile", "combined"]).name,
      "Studio Pair · Combined Bass")
  }

  func testSpeakerTactileSpatialMatchesBundledPresets() throws {
    for target in ["laptop", "desktop"] {
      let preset = try design([
        "--tight-kick", "--speakers", target, "--bass-profile", "tactile-spatial",
      ])
      XCTAssertEqual(preset.name, "\(target.capitalized) Speakers · Tactile Spatial")
      let bundled = try SwiftAudioLibrary.bundledPreset(named: preset.name)
      let chain = try unpack(bundled.url)
      let saved = try XCTUnwrap(blockData(bundled.url)["output"] as? NSDictionary)
      XCTAssertEqual(preset.body as NSDictionary, saved)
      let bassEffects = target == "laptop" ? ["bass_enhancer#0"] : []
      XCTAssertEqual(chain.map(\.0), bassEffects + [
        "midside_equalizer#0", "multiband_compressor#2", "limiter#0", "level_meter#0",
      ])
      if target == "laptop" {
        let enhancer = try XCTUnwrap(preset.body["bass_enhancer#0"] as? Settings)
        XCTAssertEqual(enhancer["bypass"] as? Bool, false)
        XCTAssertEqual(enhancer["listen"] as? Bool, false)
        XCTAssertEqual(enhancer["floor-active"] as? Bool, true)
      }
      let eq = try XCTUnwrap(preset.body["midside_equalizer#0"] as? Settings)
      let mid = try XCTUnwrap(eq["mid"] as? [String: NSDictionary])
      let side = try XCTUnwrap(eq["side"] as? [String: NSDictionary])
      let wideningBand = "band\(mid.count - 1)"
      XCTAssertEqual(mid[wideningBand]?["type"] as? String, "Off")
      XCTAssertEqual(side[wideningBand]?["type"] as? String, "Bell")
      XCTAssertEqual(mid.filter { $0.key != wideningBand }, side.filter { $0.key != wideningBand })
      XCTAssertEqual(mid["band0"]?["frequency"] as? Double, target == "laptop" ? 84 : 28)
      XCTAssertEqual(mid["band1"]?["frequency"] as? Double, target == "laptop" ? 110 : 72)
      XCTAssertEqual(mid["band1"]?["gain"] as? Double, target == "laptop" ? 5.5 : 4)
      let trim = try XCTUnwrap(eq["input-gain"] as? Double)
      XCTAssertEqual(trim, target == "laptop" ? -0.3 : 0)
      let limiter = try XCTUnwrap(preset.body["limiter#0"] as? Settings)
      XCTAssertEqual(limiter["bypass"] as? Bool, false)
      XCTAssertEqual(limiter["threshold"] as? Double, -1.5)
      XCTAssertEqual(limiter["output-gain"] as? Double, -0.5)
    }
  }

  func testUnsupportedSwitchesFailBeforeGenerating() throws {
    for invalid in [
      ["--bass-profile", "tactile"],
      ["--tight-kick", "--speakers", "laptop", "--bass-profile", "combined"],
      ["--tight-kick", "--universal", "--bass-profile", "tactile-spatial"],
      ["--tight-kick", "--universal", "--bass-profile", "tactile", "--clear-mids"],
      ["--tight-kick", "--hp", "AirPods Max", "--no-limiter"], ["--atmos", "--surround"],
      ["--laptop-sharp", "--speakers", "desktop"], ["--tight-kick", "--ir-rate", "32000"],
    ] {
      XCTAssertThrowsError(try design(invalid), "\(invalid)")
    }
  }
}
