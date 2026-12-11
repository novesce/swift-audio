// SPDX-License-Identifier: GPL-3.0-only
/// Only offer tunings supported by the selected playback target.
enum DesignOutput: String, CaseIterable {
    case universal = "Universal headphones"
    case airpods = "AirPods Max 2"
    case laptop = "Laptop speakers"
    case desktop = "Desktop speakers"

    var tunings: [DesignTuning] {
        switch self {
        case .universal, .airpods:
            return [.tightKick, .combined, .tactile, .binaural, .noRoom, .surround, .atmos]
        case .laptop:
            return [.tightKick, .tactileSpatial, .laptopSharp]
        case .desktop:
            return [.tightKick, .tactileSpatial]
        }
    }

    func arguments(for tuning: DesignTuning) -> [String] {
        let target: [String]
        switch self {
        case .airpods: target = ["--hp", "AirPods Max 2"]
        case .universal: target = tuning.arguments.contains("--tight-kick") ? ["--universal"] : ["--hp", "none"]
        case .laptop: target = ["--speakers", "laptop"]
        case .desktop: target = ["--speakers", "desktop"]
        }
        return target + tuning.arguments
    }
}

enum DesignTuning: String {
    case tightKick = "Tight Kick"
    case combined = "Combined Bass"
    case tactile = "Tactile"
    case tactileSpatial = "Tactile Spatial"
    case binaural = "Binaural Kick"
    case noRoom = "Fidelity No Room"
    case surround = "Fidelity Surround"
    case atmos = "Atmos"
    case laptopSharp = "Sharp"

    var arguments: [String] {
        switch self {
        case .tightKick: return ["--tight-kick"]
        case .combined: return ["--tight-kick", "--bass-profile", "combined"]
        case .tactile: return ["--tight-kick", "--bass-profile", "tactile"]
        case .tactileSpatial: return ["--tight-kick", "--bass-profile", "tactile-spatial"]
        case .binaural: return ["--tight-kick", "--binaural"]
        case .noRoom: return ["--no-room", "--levels", "fidelity"]
        case .surround: return ["--surround", "0.65", "--levels", "fidelity"]
        case .atmos: return ["--atmos", "0.75", "--levels", "fidelity"]
        case .laptopSharp: return ["--laptop-sharp"]
        }
    }
}
