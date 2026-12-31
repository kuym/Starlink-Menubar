import Foundation
import Observation

/// Which parts of the 3D view are drawn, chosen in the settings window and kept in user defaults.
/// Everything but the secondary beams (which add clutter) is shown by default.
@MainActor @Observable
final class DisplaySettings {
    static let shared = DisplaySettings()

    /// Highlight the closest satellite's beam. When off, it's drawn like the other beams.
    var showPrimaryBeam: Bool { didSet { UserDefaults.standard.set(showPrimaryBeam, forKey: Self.primaryBeamKey) } }
    /// Draw the beams to the other satellites in view.
    var showSecondaryBeams: Bool { didSet { UserDefaults.standard.set(showSecondaryBeams, forKey: Self.secondaryBeamsKey) } }
    /// Draw the obstruction map's dome of dots.
    var showObstructions: Bool { didSet { UserDefaults.standard.set(showObstructions, forKey: Self.obstructionsKey) } }

    var beams: SatelliteBeams.Options { .init(primary: showPrimaryBeam, secondary: showSecondaryBeams) }

    private static let primaryBeamKey = "showPrimaryBeam", secondaryBeamsKey = "showSecondaryBeams",
                       obstructionsKey = "showObstructions"

    private init() {
        let d = UserDefaults.standard
        d.register(defaults: [Self.primaryBeamKey: true, Self.secondaryBeamsKey: false, Self.obstructionsKey: true])
        showPrimaryBeam = d.bool(forKey: Self.primaryBeamKey)
        showSecondaryBeams = d.bool(forKey: Self.secondaryBeamsKey)
        showObstructions = d.bool(forKey: Self.obstructionsKey)
    }
}
