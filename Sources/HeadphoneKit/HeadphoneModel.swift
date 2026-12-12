/// A Bose model this app knows, by the product ID the headphones report.
public struct HeadphoneModel: Equatable, Sendable {
    public let productID: UInt16
    public let name: String
    /// Whether the app has been tried on this model. Others share its
    /// protocol on paper but may differ in details.
    public let isVerified: Bool

    public static let all: [HeadphoneModel] = [
        HeadphoneModel(productID: 0x4066, name: "QuietComfort Ultra Headphones", isVerified: true),
        HeadphoneModel(productID: 0x4082, name: "QuietComfort Ultra Headphones (2nd Gen)", isVerified: false),
        HeadphoneModel(productID: 0x4072, name: "QuietComfort Ultra Earbuds", isVerified: false),
        HeadphoneModel(productID: 0x4062, name: "QuietComfort Ultra Earbuds (2nd Gen)", isVerified: false),
    ]

    public static func model(for productID: UInt16) -> HeadphoneModel? {
        all.first { $0.productID == productID }
    }
}
