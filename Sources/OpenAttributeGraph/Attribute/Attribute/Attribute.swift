public import OpenAttributeGraphCxx

/// A reactive property wrapper that automatically tracks dependencies and manages value updates.
///
/// `Attribute` is the core building block of the OpenAttributeGraph reactive system. When you wrap a
/// property with `@Attribute`, it becomes reactive and can automatically track dependencies and
/// propagate changes.
///
///     @Attribute var count: Int = 0
///     @Attribute var doubledCount: Int = count * 2
///
///     count = 5 // doubledCount automatically becomes 10
///
/// ## Key Features
///
/// - Automatic dependency tracking: Attributes automatically discover their dependencies
/// - Efficient updates: Only affected attributes are recomputed when changes occur
/// - Type safety: Full Swift type safety with compile-time checking
/// - Dynamic member lookup: Access nested properties as reactive attributes
/// - Property wrapper syntax: Clean, declarative syntax using `@Attribute`
///
/// ## Property Wrapper Usage
///
/// Use `@Attribute` to make any Swift value reactive:
///
///     struct CounterView {
///         @Attribute var count: Int = 0
///
///         var body: some View {
///             Button("Count: \(count)") {
///                 count += 1
///             }
///         }
///     }
///
/// ## Dynamic Member Lookup
///
/// Access nested properties as separate attributes:
///
///     @Attribute var person: Person = Person(name: "Alice", age: 30)
///     let nameAttribute: Attribute<String> = person.name
///     let ageAttribute: Attribute<Int> = person.age
///
/// ## Integration with Rules
///
/// Create computed attributes using ``Rule`` or ``StatefulRule``:
///
///     struct DoubledRule: Rule {
///         typealias Value = Int
///         let source: Attribute<Int>
///
///         func value() -> Int {
///             source.wrappedValue * 2
///         }
///     }
///
///     let doubled = Attribute(DoubledRule(source: count))
@frozen
@propertyWrapper
@dynamicMemberLookup
public struct Attribute<Value> {
    public var identifier: AnyAttribute

    // MARK: - Initializer

    /// Creates an attribute from a type-erased identifier.
    ///
    /// - Parameter identifier: The type-erased attribute identifier
    public init(identifier: AnyAttribute) {
        self.identifier = identifier
    }

    /// Creates an attribute by copying another attribute.
    ///
    /// - Parameter attribute: The attribute to copy
    public init(_ attribute: Attribute<Value>) {
        self = attribute
    }

    /// Creates an attribute with an initial value.
    ///
    /// - Parameter value: The initial value for the attribute
    public init(value: Value) {
        self = withUnsafePointer(to: value) { valuePointer in
            withUnsafePointer(to: External<Value>()) { bodyPointer in
                Attribute(body: bodyPointer, value: valuePointer, flags: .external) {
                    External<Value>._update
                }
            }
        }
    }

    public init(type _: Value.Type) {
        self = withUnsafePointer(to: External<Value>()) { bodyPointer in
            Attribute(body: bodyPointer, value: nil, flags: .external) {
                External<Value>._update
            }
        }
    }

    public init<Body: _AttributeBody>(
        body: UnsafePointer<Body>,
        value: UnsafePointer<Value>?,
        flags: _AttributeType.Flags = [],
        update: AttributeUpdateBlock
    ) {
        // [wasm32] swiftwasm/swift#5569 was a Swift 5.9.1 bug; on 6.3.2 the real path runs.
        guard let context = Subgraph.currentGraphContext else {
            fatalError("attempting to create attribute with no subgraph: \(Value.self)")
        }
        let index = Graph.typeIndex(
            ctx: context,
            body: Body.self,
            valueType: Metadata(Value.self),
            flags: flags,
            update: update
        )
        identifier = OAGGraphCreateAttribute(index: index, body: body, value: value)
    }

    // MARK: - propertyWrapper

    /// The current value of the attribute.
    public var wrappedValue: Value {
        unsafeAddress {
            OAGGraphGetValue(identifier, type: Value.self)
                .value
                .assumingMemoryBound(to: Value.self)
        }
        nonmutating set { _ = setValue(newValue) }
    }

    /// The attribute itself when accessed with the `$` prefix.
    public var projectedValue: Attribute<Value> {
        get { self }
        set { self = newValue }
    }

    // MARK: - dynamicMemberLookup

    public subscript<Member>(dynamicMember keyPath: KeyPath<Value, Member>) -> Attribute<Member> {
        self[keyPath: keyPath]
    }

    public subscript<Member>(keyPath keyPath: KeyPath<Value, Member>) -> Attribute<Member> {
        if let offset = MemoryLayout<Value>.offset(of: keyPath) {
            return unsafeOffset(at: offset, as: Member.self)
        } else {
            return Attribute<Member>(Focus(root: self, keyPath: keyPath))
        }
    }

    public subscript<Member>(offset body: (inout Value) -> PointerOffset<Value, Member>) -> Attribute<Member> {
        unsafeOffset(at: PointerOffset.offset(body).byteOffset, as: Member.self)
    }

    // MARK: - Transform

    public func unsafeCast<V>(to type: V.Type) -> Attribute<V> {
        identifier.unsafeCast(to: type)
    }

    public func unsafeOffset<Member>(at offset: Int, as _: Member.Type) -> Attribute<Member> {
        Attribute<Member>(
            identifier: identifier.create(
                offset: offset,
                size: numericCast(MemoryLayout<Member>.size)
            )
        )
    }

    public func applying<Member>(offset: PointerOffset<Value, Member>) -> Attribute<Member> {
        unsafeOffset(at: offset.byteOffset, as: Member.self)
    }

    public func visitBody<Body: AttributeBodyVisitor>(_ visitor: inout Body) {
        identifier.visitBody(&visitor)
    }

    public func mutateBody<V>(as type: V.Type, invalidating: Bool, _ body: (inout V) -> Void) {
        identifier.mutateBody(as: type, invalidating: invalidating, body)
    }

    public func breadthFirstSearch(options: SearchOptions = [], _ body: (AnyAttribute) -> Bool) -> Bool {
        identifier.breadthFirstSearch(options: options, body)
    }

    // MARK: - Graph

    public var graph: Graph {
        identifier.graph   // [wasm32] un-stubbed (was a 5.9.1 compiler bug)
    }

    public var subgraph: Subgraph {
        identifier.subgraph   // [wasm32] un-stubbed (was a 5.9.1 compiler bug)
    }

    // MARK: - Value

    public var value: Value {
        unsafeAddress {
            OAGGraphGetValue(identifier, type: Value.self)
                .value
                .assumingMemoryBound(to: Value.self)
        }
        nonmutating set { _ = setValue(newValue) }
    }

    public var valueState: ValueState { identifier.valueState }

    public func valueAndFlags(options: OAGValueOptions = []) -> (value: Value, flags: OAGChangedValueFlags) {
        let value = OAGGraphGetValue(identifier, options: options, type: Value.self)
        return (
            value.value.assumingMemoryBound(to: Value.self).pointee,
            value.flags
        )
    }

    public func changedValue(options: OAGValueOptions = []) -> (value: Value, changed: Bool) {
        let value = OAGGraphGetValue(identifier, options: options, type: Value.self)
        return (
            value.value.assumingMemoryBound(to: Value.self).pointee,
            value.flags.contains(.changed)
        )
    }

    public func setValue(_ value: Value) -> Bool {
        withUnsafePointer(to: value) { valuePointer in
            OAGGraphSetValue(identifier, valuePointer: valuePointer)
        }
    }

    public var hasValue: Bool { identifier.hasValue }
    public func updateValue() { identifier.updateValue() }
    public func prefetchValue() { identifier.prefetchValue() }
    public func invalidateValue() { identifier.invalidateValue() }
    public func validate() { identifier.verify(type: Metadata(Value.self)) }

    // MARK: - Input

    public func addInput(_ attribute: AnyAttribute, options: OAGInputOptions = [], token: Int) {
        identifier.addInput(attribute, options: options, token: token)
    }

    public func addInput<V>(_ attribute: Attribute<V>, options: OAGInputOptions = [], token: Int) {
        identifier.addInput(attribute, options: options, token: token)
    }

    // MARK: - Flags

    public typealias Flags = AnyAttribute.Flags

    public var flags: Flags {
        get { identifier.flags }
        nonmutating set { identifier.flags = newValue }
    }

    public func setFlags(_ newFlags: Flags, mask: Flags) {
        identifier.setFlags(newFlags, mask: mask)
    }
}

extension Attribute: Hashable {}

extension Attribute: CustomStringConvertible {
    public var description: String {
        identifier.description
    }
}

// MARK: Attribute + Rule

extension Attribute {
    public init<R: Rule>(_ rule: R) where R.Value == Value {
        self = withUnsafePointer(to: rule) { pointer in
            Attribute(body: pointer, value: nil) { R._update }
        }
    }

    public init<R: StatefulRule>(_ rule: R) where R.Value == Value {
        self = withUnsafePointer(to: rule) { pointer in
            Attribute(body: pointer, value: nil) { R._update }
        }
    }
}

#if arch(wasm32)
// [wasm32] @_extern(c) binds with the C calling convention; @_silgen_name uses the
// Swift CC, which mismatches clang's C ABI on wasm (signature_mismatch).
@_extern(c, "OAGGraphCreateAttribute")
func OAGGraphCreateAttribute(index: Int, body: UnsafeRawPointer, value: UnsafeRawPointer?) -> AnyAttribute
#else
@_silgen_name("OAGGraphCreateAttribute")
@inline(__always)
@inlinable
func OAGGraphCreateAttribute(index: Int, body: UnsafeRawPointer, value: UnsafeRawPointer?) -> AnyAttribute
#endif

#if arch(wasm32)
// [wasm32] @_extern(c) can't be generic; non-generic C-ABI shim + a generic wrapper.
@_extern(c, "OAGGraphGetValue")
func _OAGGraphGetValue_c(_ attribute: AnyAttribute, _ options: OAGValueOptions, _ type: Metadata) -> OAGValue
@inline(__always)
func OAGGraphGetValue<Value>(_ attribute: AnyAttribute, options: OAGValueOptions = [], type: Value.Type = Value.self)
    -> OAGValue {
    _OAGGraphGetValue_c(attribute, options, Metadata(Value.self))
}
#else
@_silgen_name("OAGGraphGetValue")
@inline(__always)
@inlinable
func OAGGraphGetValue<Value>(_ attribute: AnyAttribute, options: OAGValueOptions = [], type: Value.Type = Value.self)
    -> OAGValue
#endif

@_silgen_name("OAGGraphSetValue")
@inline(__always)
@inlinable
func OAGGraphSetValue<Value>(_ attribute: AnyAttribute, valuePointer: UnsafePointer<Value>) -> Bool
