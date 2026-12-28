/// The devices activated at one store. Each belongs to the store where it was activated, even if its
/// owner is now working in another.
public struct DeviceGroup<Device> {
    public let store: String
    public var devices: [Device]

    public init(store: String, devices: [Device]) {
        self.store = store
        self.devices = devices
    }

    /// Stores with devices, the one of the device in use first.
    public static func shown(_ groups: [Self], isCurrent: (Device) -> Bool) -> [Self] {
        let filled = groups.filter { !$0.devices.isEmpty }
        return filled.filter { $0.devices.contains(where: isCurrent) } + filled.filter { !$0.devices.contains(where: isCurrent) }
    }
}
