/// "1 ud", "2 uds".
public enum Units {
    /// "0 → 1 ud", "26 → 31 uds".
    public static func change(from: Int, to: Int) -> String { "\(from) → \(text(to))" }
    public static func text(_ count: Int) -> String { count == 1 ? "1 ud" : "\(count) uds" }
}
