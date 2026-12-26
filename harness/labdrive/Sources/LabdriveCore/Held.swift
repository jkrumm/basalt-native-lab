/// Something that can be opened now and perhaps not later: opened once, then kept while it lives. The signpost stream is
/// one: macOS opens it for an administrator only, and a right that is lent for a while lapses in the middle of a night.
public final class Held<Value> {
    private var value: Value?
    private let open: () throws -> Value
    private let alive: (Value) -> Bool

    public init(open: @escaping () throws -> Value, alive: @escaping (Value) -> Bool) {
        self.open = open
        self.alive = alive
    }

    public func get() throws -> Value {
        if let value, alive(value) { return value }
        let opened = try open()
        value = opened
        return opened
    }
}
