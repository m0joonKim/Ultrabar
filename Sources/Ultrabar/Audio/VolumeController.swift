import MacAudio
import Observation

/// The Mac's output volume, following changes made with the volume keys.
@MainActor
@Observable
final class VolumeController {
    private(set) var level: Float = 0
    private(set) var isMuted = false
    private(set) var isAdjustable = false
    private(set) var output: OutputDevice?
    /// The devices sound can be sent to.
    private(set) var outputs: [OutputDevice] = []

    @ObservationIgnored private var observer: SystemVolumeObserver?
    @ObservationIgnored private var deviceListObserver: AudioDeviceListObserver?

    func start() {
        read()
        observer = SystemVolumeObserver { [weak self] in
            Task { @MainActor in self?.read() }
        }
        deviceListObserver = AudioDeviceListObserver { [weak self] in
            Task { @MainActor in self?.read() }
        }
    }

    func setOutput(_ device: OutputDevice) {
        guard AudioDevices.setDefaultOutput(device) else { return }
        read()
    }

    func setLevel(_ newLevel: Float) {
        level = newLevel
        SystemVolume.setLevel(newLevel)
        isMuted = SystemVolume.isMuted
    }

    func toggleMute() {
        SystemVolume.setMuted(!isMuted)
        read()
    }

    private func read() {
        let current = SystemVolume.level
        isAdjustable = current != nil
        level = current ?? 0
        isMuted = SystemVolume.isMuted
        output = AudioDevices.defaultOutput()
        outputs = AudioDevices.choosableOutputs()
    }
}
