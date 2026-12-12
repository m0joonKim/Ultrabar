import Foundation
import MacAudio

@MainActor
public enum Discovery {
    /// Bluetooth audio devices playing sound for this Mac, by address.
    ///
    /// CoreAudio decides what counts as connected: IOBluetooth's own
    /// `isConnected` misreports devices this process didn't connect.
    public static func connectedAudioDevices() -> [(address: String, name: String)] {
        AudioDevices.outputs().compactMap { output in
            output.bluetoothAddress.map { ($0, output.name) }
        }
    }

    /// Connects to the first connected audio device that answers as a known
    /// Bose model, trying `preferred` first.
    public static func findHeadphones(preferring preferred: String? = nil) async -> Headphones? {
        var candidates = connectedAudioDevices().map(\.address)
        Log.discovery.info("Candidates: \(candidates.count)")
        if let preferred = preferred.map(normalized), let index = candidates.firstIndex(of: preferred) {
            candidates.insert(candidates.remove(at: index), at: 0)
        }
        for address in candidates {
            if let headphones = await connect(to: address) {
                return headphones
            }
        }
        return nil
    }

    /// Tries twice: the headphones turn the channel away for a moment, such
    /// as while they speak a voice prompt.
    private static func connect(to address: String) async -> Headphones? {
        for attempt in 1...2 {
            let headphones = Headphones(address: address)
            do {
                let identity = try await headphones.connect()
                if HeadphoneModel.model(for: identity.productID) != nil { return headphones }
                headphones.disconnect()
                return nil // Answers, but isn't a model this app knows.
            } catch {
                Log.discovery.error("Attempt \(attempt) failed: \(String(describing: error), privacy: .public)")
                headphones.disconnect()
                if attempt == 1 { try? await Task.sleep(for: .seconds(1.5)) }
            }
        }
        return nil
    }

    /// An address in the form CoreAudio and IOBluetooth use, "AA:BB:CC:DD:EE:FF".
    public nonisolated static func normalized(_ address: String) -> String {
        address.replacingOccurrences(of: "-", with: ":").uppercased()
    }
}
