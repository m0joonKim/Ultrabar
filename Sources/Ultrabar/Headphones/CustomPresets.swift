import BMAP
import Foundation
import Observation

/// Equalizer presets the wearer saves. The headphones keep only the current
/// band values, so these live on this Mac, not in Bose's app.
@MainActor
@Observable
final class CustomPresets {
    struct Preset: Codable, Identifiable, Equatable {
        var id = UUID()
        var name: String
        var bass: Int
        var mid: Int
        var treble: Int

        var equalizer: Equalizer { Equalizer(bass: bass, mid: mid, treble: treble) }
    }

    static let maxNameLength = 20

    private(set) var presets: [Preset] {
        didSet { save() }
    }

    init() {
        presets = UserDefaults.standard.data(forKey: Preferences.customPresetsKey)
            .flatMap { try? JSONDecoder().decode([Preset].self, from: $0) } ?? []
    }

    /// The saved preset with these values, if any.
    func preset(for equalizer: Equalizer) -> Preset? {
        presets.first { $0.equalizer == equalizer }
    }

    func add(_ name: String, _ equalizer: Equalizer) {
        presets.append(Preset(name: name, bass: equalizer.bass, mid: equalizer.mid, treble: equalizer.treble))
    }

    /// Renames a preset and gives it new values.
    func update(_ preset: Preset, name: String, _ equalizer: Equalizer) {
        guard let index = presets.firstIndex(where: { $0.id == preset.id }) else { return }
        presets[index] = Preset(id: preset.id, name: name, bass: equalizer.bass, mid: equalizer.mid, treble: equalizer.treble)
    }

    func delete(_ preset: Preset) {
        presets.removeAll { $0.id == preset.id }
    }

    private func save() {
        UserDefaults.standard.set(try? JSONEncoder().encode(presets), forKey: Preferences.customPresetsKey)
    }
}
