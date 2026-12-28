/// "1 ud", "2 uds".
public enum Units {
    public static func text(_ count: Int) -> String { count == 1 ? "1 ud" : "\(count) uds" }
}
