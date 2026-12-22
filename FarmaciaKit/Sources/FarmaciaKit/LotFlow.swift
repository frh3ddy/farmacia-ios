/// The expanded lot's summary line on the product detail (board `Main`).
public enum LotFlow {
    public static func text(received: Int, out: Int, left: Int) -> String {
        "\(received) \(received == 1 ? "recibida" : "recibidas") · \(out) \(out == 1 ? "salió" : "salieron") · \(left) \(left == 1 ? "queda" : "quedan")"
    }
}
