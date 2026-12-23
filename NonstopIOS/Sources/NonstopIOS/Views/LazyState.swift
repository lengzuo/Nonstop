import SwiftUI

/// `@State` for a view model: the first read builds the value, and only once for the life of the view.
///
/// `State(initialValue:)` and `@State var vm = ViewModel()` run their expression each time the
/// parent runs its body, and then discard the result.
@MainActor
@propertyWrapper
struct LazyState<Value>: DynamicProperty {
    @State private var storage: Storage
    @State private var revision = 0

    init(wrappedValue: @autoclosure @escaping @MainActor () -> Value) {
        _storage = State(initialValue: Storage(make: wrappedValue))
    }

    var wrappedValue: Value {
        get {
            _ = revision
            return storage.value
        }
        nonmutating set {
            storage.value = newValue
            revision &+= 1
        }
    }

    @MainActor
    private final class Storage {
        private let make: @MainActor () -> Value
        lazy var value: Value = make()

        init(make: @escaping @MainActor () -> Value) {
            self.make = make
        }
    }
}
