import BMAP
import SwiftUI

/// The headphones' name and battery, or why they aren't shown.
struct HeadphoneHeader: View {
    @Environment(HeadphoneController.self) private var headphones

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "headphones")
                .font(.title2)
                .foregroundStyle(headphones.status == .connected ? .primary : .secondary)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.headline).lineLimit(1)
                Text(subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            if let battery = headphones.battery {
                BatteryView(percent: battery)
            } else if headphones.status == .searching {
                ProgressView().controlSize(.small)
            } else if headphones.status == .notFound {
                Button("Retry") { headphones.connect() }
                    .controlSize(.small)
            }
        }
    }

    private var title: String {
        switch headphones.status {
        case .connected: headphones.name ?? headphones.model?.name ?? "Headphones"
        case .searching: "Looking for headphones…"
        case .notFound: "No headphones connected"
        }
    }

    private var subtitle: String {
        switch headphones.status {
        case .connected:
            if let model = headphones.model, !model.isVerified { return "\(model.name) · untested model" }
            return headphones.currentMode?.displayName ?? headphones.model?.name ?? ""
        case .searching: return "Connecting over Bluetooth"
        case .notFound: return "Connect them in Bluetooth settings"
        }
    }
}

struct BatteryView: View {
    let percent: Int

    var body: some View {
        HStack(spacing: 4) {
            Text("\(percent)%").monospacedDigit()
            Image(systemName: symbol)
        }
        .font(.callout)
        .foregroundStyle(percent <= 10 ? .red : .secondary)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Battery \(percent) percent")
    }

    private var symbol: String {
        switch percent {
        case 88...: "battery.100"
        case 63..<88: "battery.75"
        case 38..<63: "battery.50"
        case 13..<38: "battery.25"
        default: "battery.0"
        }
    }
}
