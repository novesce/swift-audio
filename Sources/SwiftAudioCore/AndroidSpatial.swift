// SPDX-License-Identifier: GPL-3.0-only
import Foundation

/// The bundled matrix has paths [h, -h, -h, h]. One FIR on L-R reproduces it
/// while passing the centered signal directly and avoiding a second convolver.
struct AndroidSpatial {
  static let kernelName = "Swift Audio Tactile Spatial"
  let initialization: String

  init() throws {
    let source = try SwiftAudioLibrary.resourceRoot()
      .appendingPathComponent("data/irs/\(Self.kernelName).irs")
    let impulse = try SwiftAudioDSP.readWAV(source)
    guard impulse.rate == 48_000, impulse.channels.count == 4,
      let h = impulse.channels.first, (1...512).contains(h.count),
      h.allSatisfy({ abs($0) <= 1 }),
      h == impulse.channels[3], h.map(-) == impulse.channels[1],
      h.map(-) == impulse.channels[2] else {
      throw SwiftAudioError("Android export requires the bundled stereo difference impulse response.")
    }
    // JamesDSP's text importer searches for the next number after strtof reports
    // underflow. Encode inaudible subnormal taps as zero so it skips no exponent.
    let coefficients = h.map { value in
      let tap = Float(value)
      return tap.isNormal ? String(tap) : "0"
    }.joined(separator: ",")
    // The native FIR handles the per-sample work. Resample once, at script load,
    // and keep the coefficient gain and delay in seconds at the engine's rate.
    // These buffers are below the 32768 offset reserved for BassPeakControl.
    initialization = """
      // Filter derived from the 1994 MIT Media Laboratory KEMAR data by Bill Gardner and Keith Martin.
      // Data notice: https://sound.media.mit.edu/resources/KEMAR.html
      spatial_original = 0;
      spatial_source_count = importFLTFromStr("\(coefficients)", spatial_original);
      spatial_coefficients = spatial_original;
      spatial_count = spatial_source_count;
      spatial_ratio = min(8, max(1/6, srate / 48000));
      spatial_ratio != 1 ? (
        spatial_coefficients = 4096;
        spatial_count = ceil(spatial_source_count * spatial_ratio);
        spatial_cutoff = min(1, spatial_ratio);
        spatial_index = 0;
        loop(spatial_count,
          spatial_position = spatial_index / spatial_ratio;
          spatial_tap = floor(spatial_position) - 15;
          spatial_sum = 0;
          loop(32,
            spatial_delta = spatial_position - spatial_tap;
            spatial_tap >= 0 && spatial_tap < spatial_source_count && abs(spatial_delta) < 16 ? (
              spatial_phase = $pi * spatial_cutoff * spatial_delta;
              spatial_sinc = abs(spatial_phase) < 0.000001 ? 1 : sin(spatial_phase) / spatial_phase;
              spatial_window = 0.5 + 0.5 * cos($pi * spatial_delta / 16);
              spatial_sum += spatial_original[spatial_tap] * spatial_sinc * spatial_window;
            );
            spatial_tap += 1;
          );
          spatial_coefficients[spatial_index] = spatial_sum * spatial_cutoff / spatial_ratio;
          spatial_index += 1;
        );
      );
      spatial_history = spatial_coefficients + spatial_count;
      FIRInit(spatial_history, spatial_count);
      """
  }

  let processing = """
    spatial_delta = FIRProcess(spatial_history, spl0 - spl1, spatial_coefficients);
    spl0 += spatial_delta;
    spl1 -= spatial_delta;
    """
}
