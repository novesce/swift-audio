// SPDX-License-Identifier: GPL-3.0-only

/// Adds short, stereo-linked gain windows after the Tactile Spatial chain.
/// At 48 kHz the attack and release each use 48 samples, with 96 samples of
/// lookahead. JamesDSP's output limiter still catches peaks at its own ceiling.
enum SamsungKickLimiter {
  // The four 512-word buffers start above the EQ, spatial FIR and bass buffers
  // of the AirPods Max 2 Tactile Spatial base preset.
  static let initialization = """
    // Rate-scaled Hermite gain windows for the Samsung output.
    kick_mask = 511;
    kick_pre = min(95,max(1,floor(srate * 48 / 48000)));
    kick_post = min(240,max(1,floor(srate * 48 / 48000)));
    kick_latency = min(120,floor(srate * .002));
    kick_threshold = 10 ^ (-1.45 / 20);
    kick_left = 65536; kick_right = 66048; kick_gains = 66560; kick_weights = 67072;
    kick_pos = 0; kick_i = 0;
    loop(512, kick_gains[kick_i] = 1; kick_i += 1;);
    kick_k = -kick_pre;
    loop(kick_pre + kick_post + 1,
      kick_u = kick_k < 0 ? 1 + kick_k / kick_pre : 1 - kick_k / kick_post;
      kick_weights[kick_k + kick_pre] = kick_u * kick_u * (3 - 2 * kick_u);
      kick_k += 1;
    );
    """

  static let processing = """
    // Schedule a short gain window around each peak and delay both ears together.
    kick_peak = max(abs(spl0),abs(spl1)) * kick_gains[kick_pos];
    kick_peak > kick_threshold ? (
      kick_amount = 1 - kick_threshold / kick_peak;
      kick_k = 0;
      loop(kick_pre + kick_post + 1,
        kick_i = (kick_pos + kick_k - kick_pre) & kick_mask;
        kick_gains[kick_i] *= 1 - kick_amount * kick_weights[kick_k];
        kick_k += 1;
      );
    );
    kick_left[kick_pos] = spl0; kick_right[kick_pos] = spl1;
    kick_read = (kick_pos - kick_latency) & kick_mask;
    spl0 = kick_left[kick_read] * kick_gains[kick_read];
    spl1 = kick_right[kick_read] * kick_gains[kick_read];
    kick_gains[kick_read] = 1;
    kick_pos = (kick_pos + 1) & kick_mask;
    """
}
