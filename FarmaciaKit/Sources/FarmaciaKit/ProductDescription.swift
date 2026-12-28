/// A product's description from Square, as Detalles shows it.
public enum ProductDescription {
    /// nil when it only repeats the name, or when `role` may not see costs: some descriptions have them typed in.
    public static func shown(_ text: String?, name: String, role: StaffRole?) -> String? {
        guard let text, !text.isEmpty, text != name else { return nil }
        switch role {
        case .owner, .manager, .accountant: return text
        case .cashier, .unknown, nil: return nil
        }
    }
}
