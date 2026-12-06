// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import CoreFoundation

/// Portable subset of LSP's Modern multiband compressor used to control bass peaks.
/// The upper band has unity gain. Reduction is applied through a dynamic low shelf.
struct BassPeakControl {
  let cutoff: Double
  let threshold: Double
  let ratio: Double
  let attack: Double
  let release: Double
  let knee: Double
  let lookahead: Double

  init(_ config: [String: Any]) throws {
    func invalid() -> SwiftAudioError {
      SwiftAudioError("Android export supports the Tactile bass peak controller with Modern 6 dB/oct mode, one compressed bass band and an uncompressed upper band.")
    }
    func number(_ values: [String: Any], _ key: String, _ fallback: Double? = nil) throws -> Double {
      if values[key] == nil, let fallback { return fallback }
      guard let n = values[key] as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID(),
        n.doubleValue.isFinite else { throw invalid() }
      return n.doubleValue
    }
    guard config["compressor-mode"] as? String == "Modern",
      config["slope"] as? String == "6 dB/oct",
      config["envelope-boost"] as? String == "None",
      config["stereo-split"] as? Bool != true,
      try number(config, "input-gain", 0) == 0,
      try number(config, "output-gain", 0) == 0,
      try number(config, "wet", 0) == 0,
      try number(config, "dry", -80.01) <= -80,
      try number(config, "dry-wet-balance", 100) == 100,
      let bass = config["band0"] as? [String: Any],
      let upper = config["band1"] as? [String: Any],
      bass["compressor-enable"] as? Bool == true,
      bass["compression-mode"] as? String == "Downward",
      bass["sidechain-type"] as? String == "Internal",
      bass["sidechain-mode"] as? String == "Peak",
      bass["sidechain-source"] as? String == "Max",
      bass["sidechain-custom-lowcut-filter"] as? Bool != true,
      bass["sidechain-custom-highcut-filter"] as? Bool != true,
      try number(bass, "makeup", 0) == 0,
      try number(bass, "sidechain-preamp", 0) == 0,
      try number(bass, "hold-time", 0) == 0,
      try number(bass, "release-threshold", -80.01) <= -80,
      upper["enable-band"] as? Bool == true,
      upper["compressor-enable"] as? Bool != true,
      try number(upper, "makeup", 0) == 0,
      try number(upper, "sidechain-lookahead", 0) == 0
    else { throw invalid() }
    for band in 0..<8 {
      guard let settings = config["band\(band)"] as? [String: Any],
        settings["mute"] as? Bool != true, settings["solo"] as? Bool != true else { throw invalid() }
      if band > 1, settings["enable-band"] as? Bool == true { throw invalid() }
    }
    for key in ["input-to-link", "input-to-sidechain", "link-to-input", "link-to-sidechain",
                "sidechain-to-input", "sidechain-to-link"] {
      guard try number(config, key, -80.01) <= -80 else { throw invalid() }
    }
    cutoff = try number(upper, "split-frequency")
    threshold = try number(bass, "attack-threshold")
    ratio = try number(bass, "ratio")
    attack = try number(bass, "attack-time")
    release = try number(bass, "release-time")
    knee = try number(bass, "knee")
    lookahead = try number(bass, "sidechain-lookahead")
    guard (80...400).contains(cutoff), (-20 ... -1).contains(threshold), (1...40).contains(ratio),
      (0.1...20).contains(attack), (5...250).contains(release), (-6 ... -0.1).contains(knee),
      (0.1...5).contains(lookahead) else { throw invalid() }
  }

  /// LSP uses peak detection after a one-pole bass filter, a linear attack/release
  /// envelope, and a soft-knee curve. The Modern 6 dB/oct shelf has Q = 0.5.
  /// See LSP dsp-units Compressor, Filter and DynamicFilters implementations.
  func eel(_ id: String, memory: Int) -> (initialization: String, processing: String) {
    let initialization = """
      \(id)_g = tan($pi * \(cutoff) / srate);
      \(id)_g2 = \(id)_g * \(id)_g;
      \(id)_lpb = \(id)_g / (1 + \(id)_g);
      \(id)_lpa = (\(id)_g - 1) / (1 + \(id)_g);
      \(id)_aa = exp(log(1 - sqrt(0.5)) / (srate * \(attack) / 1000));
      \(id)_ar = exp(log(1 - sqrt(0.5)) / (srate * \(release) / 1000));
      \(id)_length = max(1, floor(srate * \(lookahead) / 1000));
      \(id)_pos = 0; \(id)_env = 0; \(id)_scL = 0; \(id)_scR = 0;
      \(id)_left = \(memory); \(id)_right = \(memory + 2048);
      function \(id)_filter(x) local(y) (
        y = \(id)_b0 * x + this.z1;
        this.z1 = \(id)_b1 * x - \(id)_a1 * y + this.z2;
        this.z2 = \(id)_b2 * x - \(id)_a2 * y;
        y;
      );
      """
    let processing = """
      \(id)_l = \(id)_lpb * spl0 + \(id)_scL;
      \(id)_r = \(id)_lpb * spl1 + \(id)_scR;
      \(id)_scL = \(id)_lpb * spl0 - \(id)_lpa * \(id)_l;
      \(id)_scR = \(id)_lpb * spl1 - \(id)_lpa * \(id)_r;
      \(id)_peak = max(abs(\(id)_l), abs(\(id)_r));
      \(id)_env = \(id)_peak + (\(id)_env - \(id)_peak) * (\(id)_peak > \(id)_env ? \(id)_aa : \(id)_ar);
      \(id)_over = 20 / log(10) * log(max(1e-12, \(id)_env)) - (\(threshold));
      \(id)_knee = \(-knee);
      \(id)_reduction = \(id)_over <= -\(id)_knee ? 0 : (\(id)_over >= \(id)_knee ? \(id)_over : (\(id)_over + \(id)_knee)^2 / (4 * \(id)_knee));
      \(id)_gain = exp(-log(10) / 20 * \(1 - 1 / ratio) * \(id)_reduction);
      \(id)_root = sqrt(\(id)_gain); \(id)_fg = sqrt(\(id)_root);
      \(id)_t0 = \(id)_fg * \(id)_root * \(id)_g2;
      \(id)_t1 = 2 * \(id)_root * \(id)_g;
      \(id)_t2 = \(id)_root / \(id)_fg;
      \(id)_d0 = \(id)_g2 / \(id)_fg;
      \(id)_d1 = 2 * \(id)_g; \(id)_d2 = \(id)_fg;
      \(id)_den = \(id)_d0 + \(id)_d1 + \(id)_d2;
      \(id)_b0 = (\(id)_t0 + \(id)_t1 + \(id)_t2) / \(id)_den;
      \(id)_b1 = 2 * (\(id)_t0 - \(id)_t2) / \(id)_den;
      \(id)_b2 = (\(id)_t0 - \(id)_t1 + \(id)_t2) / \(id)_den;
      \(id)_a1 = 2 * (\(id)_d0 - \(id)_d2) / \(id)_den;
      \(id)_a2 = (\(id)_d0 - \(id)_d1 + \(id)_d2) / \(id)_den;
      \(id)_l = \(id)_left[\(id)_pos]; \(id)_r = \(id)_right[\(id)_pos];
      \(id)_left[\(id)_pos] = spl0; \(id)_right[\(id)_pos] = spl1;
      \(id)_pos = (\(id)_pos + 1) % \(id)_length;
      spl0 = \(id)L.\(id)_filter(\(id)_l);
      spl1 = \(id)R.\(id)_filter(\(id)_r);
      """
    return (initialization, processing)
  }
}
