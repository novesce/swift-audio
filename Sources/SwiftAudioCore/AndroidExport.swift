// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import CoreFoundation

/// RootlessJamesDSP v3 presets contain Android SharedPreferences XML and an embedded EEL script.
public enum SwiftAudioAndroidExport {
  public static let samsungKickName = "Tactile Spatial · Samsung Kick"

  /// Preserve supported EQ, dynamics and spatial routing. Reject other active effects before writing.
  public static func archive(_ preset: SwiftAudioPreset) throws -> Data {
    try archive(Data(contentsOf: preset.url), named: preset.name)
  }

  public static func archive(_ data: Data, named name: String) throws -> Data {
    try archive(data, named: name, samsungKick: false)
  }

  private static func archive(_ data: Data, named name: String, samsungKick: Bool) throws -> Data {
    try SwiftAudioLibrary.checkedName(name)
    try SwiftAudioLibrary.validPreset(data)
    let document = try JSONSerialization.jsonObject(with: data) as! [String: Any]
    let output = document["output"] as! [String: Any]
    let order = output["plugins_order"] as! [String]
    var initialization = [String]()
    var processing = [String]()
    var ceiling = -1.0
    var release = 35.0
    var foundLimiter = false
    var foundSpatial = false
    for (index, key) in order.enumerated() {
      let config = output[key] as! [String: Any]
      if config["bypass"] as? Bool == true { continue }
      let effect = String(key.prefix { $0 != "#" })
      switch effect {
      case "equalizer", "midside_equalizer":
        guard !foundLimiter else { throw unsupported("EQ after the limiter") }
        let midSide = effect == "midside_equalizer"
        let channels = midSide ? ["mid", "side"] : ["left", "right"]
        guard config["mode"] as? String == "IIR",
          config["decramp"] as? String == "Off",
          let count = config["num-bands"] as? Int, (1...32).contains(count),
          try number(config, "balance", default: 0) == 0,
          try channels.allSatisfy({ try number(config, "pitch-" + $0, default: 0) == 0 })
        else { throw unsupported("this EQ mode, balance or pitch setting") }
        let gain = pow(10, (try number(config, "input-gain", default: 0)
          + number(config, "output-gain", default: 0)) / 20)
        processing += ["spl0 *= \(gain); spl1 *= \(gain);"]
        if midSide {
          processing += ["mid = (spl0 + spl1) * 0.5; side = (spl0 - spl1) * 0.5;"]
        }
        let split = config["split-channels"] as? Bool == true
        for (channel, label) in channels.enumerated() {
          let bankKey = channel == 1 && !split ? channels[0] : label
          guard let bank = config[bankKey] as? [String: Any] else {
            throw unsupported("a missing EQ channel")
          }
          let sample = midSide ? label : "spl\(channel)"
          for band in 0..<count {
            guard let controls = bank["band\(band)"] as? [String: Any],
              let type = controls["type"] as? String else { throw unsupported("an invalid EQ band") }
            if type == "Off" { continue }
            guard let kind = ["Bell", "Hi-pass", "Lo-pass", "Lo-shelf", "Hi-shelf"].firstIndex(of: type),
              controls["mode"] as? String == "APO (DR)",
              controls["slope"] as? String == "x1",
              controls["solo"] as? Bool != true,
              controls["mute"] as? Bool != true else { throw unsupported("EQ band \(type)") }
            let hz = try number(controls, "frequency")
            let db = try number(controls, "gain")
            let q = try number(controls, "q")
            guard hz > 0, hz <= 192_000, abs(db) <= 60, q >= 0.01, q <= 100 else {
              throw unsupported("out-of-range EQ controls")
            }
            let id = "eq\(index)_\(channel)_\(band)"
            initialization.append("\(id).configure(\(kind), \(hz), \(db), \(q));")
            processing.append("\(sample) = \(id).process(\(sample));")
          }
        }
        if midSide { processing += ["spl0 = mid + side; spl1 = mid - side;"] }
      case "multiband_compressor":
        guard !foundLimiter else { throw unsupported("bass control after the final limiter") }
        let control = try BassPeakControl(config)
        let script = control.eel("bass\(index)", memory: 32768 + index * 4096)
        initialization.append(script.initialization)
        processing.append(script.processing)
      case "convolver":
        guard !foundLimiter, !foundSpatial,
          config["kernel-name"] as? String == AndroidSpatial.kernelName,
          config["autogain"] as? Bool == false,
          try number(config, "ir-width") == 100,
          try number(config, "input-gain", default: 0) == 0,
          try number(config, "output-gain", default: 0) == 0,
          try number(config, "dry") == 0,
          try number(config, "wet") == 0
        else { throw unsupported("this convolver configuration") }
        let spatial = try AndroidSpatial()
        initialization.append(spatial.initialization)
        processing.append(spatial.processing)
        foundSpatial = true
      case "limiter":
        guard !foundLimiter,
          try number(config, "stereo-link", default: 100) == 100,
          config["sidechain-type"] as? String == "Internal",
          config["gain-boost"] as? Bool != true,
          config["alr"] as? Bool != true else { throw unsupported("this limiter configuration") }
        foundLimiter = true
        let outputGain = try number(config, "output-gain", default: 0)
        ceiling = try number(config, "threshold") + outputGain
        release = try number(config, "release")
        guard (-60 ... -0.1).contains(ceiling), (1.5...500).contains(release) else {
          throw unsupported("out-of-range limiter controls")
        }
        let gain = pow(10, (try number(config, "input-gain", default: 0) + outputGain) / 20)
        processing += ["spl0 *= \(gain); spl1 *= \(gain);"]
      case "level_meter": break
      default: throw unsupported(effect)
      }
    }

    guard !initialization.isEmpty else { throw unsupported("a preset without active native EQ") }
    if samsungKick {
      guard foundSpatial, foundLimiter else {
        throw unsupported("Samsung Kick without the Tactile Spatial filter and limiter")
      }
      initialization.append(SamsungKickLimiter.initialization)
      processing.append(SamsungKickLimiter.processing)
      release = 1.5
    }
    // The importer only updates slider parameters when a script filename already exists.
    // A new filename makes repeated imports replace the complete generated filter.
    let scriptName = "SwiftAudio-" + UUID().uuidString + ".eel"
    let script = """
      desc: Swift Audio · \(name)
      //tags: equalizer dynamics stereo\(foundSpatial ? " spatial" : "")
      // Exported from the EasyEffects chain. JamesDSP supplies its own output limiter.
      // SPDX-License-Identifier: GPL-3.0-only

      @init
      \(filterFunctions)
      \(initialization.joined(separator: "\n"))

      @sample
      \(processing.joined(separator: "\n"))

      """
    var files: [(String, String)] = [
      ("dsp_liveprog.xml", preferences([
        "<boolean name=\"liveprog_enable\" value=\"true\" />",
        "<string name=\"liveprog_file\">Liveprog/\(scriptName)</string>",
      ])),
      ("dsp_output_control.xml", preferences([
        "<float name=\"limiter_threshold\" value=\"\(ceiling)\" />",
        "<float name=\"limiter_release\" value=\"\(release)\" />",
        "<float name=\"output_postgain\" value=\"0.0\" />",
      ])),
    ]
    // Loading a preset replaces these namespaces, clearing a listener's previous effects.
    for (namespace, enable) in [
      ("bass", "bass"), ("compander", "compander"), ("convolver", "convolver"),
      ("crossfeed", "bs2b_crossfeed"), ("ddc", "ddc"), ("equalizer", "eq"),
      ("graphiceq", "geq"), ("parametriceq", "peq"), ("reverb", "reverb"),
      ("stereowide", "stereowide"), ("tube", "tube"),
    ] {
      files.append(("dsp_\(namespace).xml", preferences([
        "<boolean name=\"\(enable)_enable\" value=\"false\" />",
      ])))
    }
    files += [
      ("liveprog", script),
      ("metadata", "version=3\nmin_version_code=26\nliveprog_included=true\n"),
    ]
    return tar(files)
  }

  /// Atomically save one importable .tar file. Existing files survive failed conversion.
  @discardableResult public static func write(_ preset: SwiftAudioPreset, to url: URL) throws -> URL {
    try writeArchive(archive(preset), to: url)
  }

  /// Export the Samsung listening profile from the AirPods Max 2 Tactile Spatial tuning.
  @discardableResult public static func writeSamsungKick(to url: URL) throws -> URL {
    let base = try SwiftAudioLibrary.bundledPreset(named: "AirPods Max 2 · Tactile Spatial")
    let data = try archive(Data(contentsOf: base.url), named: samsungKickName, samsungKick: true)
    return try writeArchive(data, to: url)
  }

  private static func writeArchive(_ data: Data, to url: URL) throws -> URL {
    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try data.write(to: url, options: .atomic)
    return url
  }

  private static func unsupported(_ detail: String) -> SwiftAudioError {
    SwiftAudioError("Android export cannot preserve \(detail). Choose a supported preset such as Tactile, Tactile Spatial, Combined Bass, Tight Kick or Galaxy Vocals.")
  }

  private static func number(_ config: [String: Any], _ key: String, default fallback: Double? = nil) throws -> Double {
    if config[key] == nil, let fallback { return fallback }
    guard let value = config[key] as? NSNumber,
      CFGetTypeID(value) != CFBooleanGetTypeID(), value.doubleValue.isFinite else {
      throw unsupported("invalid \(key)")
    }
    return value.doubleValue
  }

  private static func preferences(_ entries: [String]) -> String {
    "<?xml version=\"1.0\" encoding=\"utf-8\" standalone=\"yes\" ?>\n<map>\n"
      + entries.joined(separator: "\n") + "\n</map>\n"
  }

  /// Small deterministic POSIX ustar writer. All entry names are fixed ASCII literals.
  private static func tar(_ files: [(String, String)]) -> Data {
    var archive = Data()
    for (name, text) in files {
      let data = Data(text.utf8)
      var header = [UInt8](repeating: 0, count: 512)
      func put(_ value: String, at offset: Int) {
        header.replaceSubrange(offset..<(offset + value.utf8.count), with: value.utf8)
      }
      put(name, at: 0)
      put("0000644", at: 100)
      put("0000000", at: 108)
      put("0000000", at: 116)
      put(String(format: "%011o", data.count), at: 124)
      put("00000000000", at: 136)
      put("        ", at: 148)
      put("0", at: 156)
      put("ustar", at: 257)
      put("00", at: 263)
      let checksum = header.reduce(0) { $0 + Int($1) }
      put(String(format: "%06o", checksum) + "\0 ", at: 148)
      archive.append(contentsOf: header)
      archive.append(data)
      archive.append(Data(repeating: 0, count: (512 - data.count % 512) % 512))
    }
    archive.append(Data(repeating: 0, count: 1024))
    return archive
  }

  // Equivalent RBJ/APO responses using trapezoidal state-variable sections.
  // This avoids cancellation of nearly equal direct-form coefficients in EEL's float VM.
  // Integrator derivation: https://cytomic.com/files/dsp/SvfLinearTrapOptimised2.pdf
  static let filterFunctions = """
    function configure(kind hz db q) local(g k a) (
      g = tan($pi * min(hz, srate * 0.49) / srate);
      k = 1 / q; a = exp(log(10) * db / 40);
      kind == 0 ? (k /= a; this.m0 = 1; this.m1 = k * (a * a - 1); this.m2 = 0;);
      kind == 1 ? (this.m0 = 1; this.m1 = -k; this.m2 = -1;);
      kind == 2 ? (this.m0 = 0; this.m1 = 0; this.m2 = 1;);
      kind == 3 ? (
        g /= sqrt(a); this.m0 = 1; this.m1 = k * (a - 1); this.m2 = a * a - 1;
      );
      kind == 4 ? (
        g *= sqrt(a); this.m0 = a * a; this.m1 = k * a * (1 - a); this.m2 = 1 - a * a;
      );
      this.a1 = 1 / (1 + g * (g + k));
      this.a2 = g * this.a1; this.a3 = g * this.a2;
      this.z1 = 0; this.z2 = 0;
    );
    function process(x) local(v1 v2 v3) (
      v3 = x - this.z2;
      v1 = this.a1 * this.z1 + this.a2 * v3;
      v2 = this.z2 + this.a2 * this.z1 + this.a3 * v3;
      this.z1 = 2 * v1 - this.z1; this.z2 = 2 * v2 - this.z2;
      this.m0 * x + this.m1 * v1 + this.m2 * v2;
    );
    """
}
