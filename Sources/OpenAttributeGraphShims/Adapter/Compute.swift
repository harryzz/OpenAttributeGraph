//
//  Compute.swift
//  OpenAttributeGraphShims

#if OPENATTRIBUTEGRAPH_COMPUTE

@_exported public import Compute

public typealias OAGAttributeInfo = IAGAttributeInfo
public typealias OAGCachedValueOptions = CachedValueOptions
public typealias OAGChangedValueFlags = IAGChangedValueFlags
public typealias OAGInputOptions = IAGInputOptions
public typealias OAGValue = IAGChangedValue
public typealias OAGValueOptions = IAGValueOptions

extension AnyAttribute {
    public typealias Flags = Subgraph.Flags

    public var subgraph2: Subgraph? { nil }
}

extension Subgraph {
    public typealias ChildFlags = AnyAttribute.Flags

    // Identity APIs OpenSwiftUI expects from the backend. On Darwin `Subgraph` is a CF class
    // (uses ObjectIdentifier); on the bridged/value-type Compute backend it's a pointer-sized
    // ref, so identity == its storage-pointer bits (matches the existing unsafeBitCast usage).
    public func isIdentical(to other: Subgraph) -> Bool {
        unsafeBitCast(self, to: UnsafeRawPointer.self) == unsafeBitCast(other, to: UnsafeRawPointer.self)
    }

    public var rawIdentity: UInt {
        UInt(bitPattern: unsafeBitCast(self, to: UnsafeRawPointer.self))
    }
}

extension Graph {
    public static func startProfiling() {
        startProfiling(nil)
    }

    public static func stopProfiling() {
        stopProfiling(nil)
    }

    public func startProfiling() {
        Self.startProfiling(self)
    }

    public func stopProfiling() {
        Self.stopProfiling(self)
    }

    public func resetProfile() {
        // TODO: placeholder
    }

    // AttributeGraph's `Graph.archiveJSON(name: String?)` static API (OpenSwiftUI's
    // AppGraph calls it). Profiling-archive is unsupported on the Compute backend
    // (the instance method is a fatalError stub); no-op since AppGraph only reaches
    // here under launch-profiling options, which are off in normal runs.
    public static func archiveJSON(name: String?) {
        _ = name
    }
}

extension _AttributeBody {
    public typealias Flags = _AttributeType.Flags
}

extension CachedValueOptions {
    public static var _1: CachedValueOptions = .unprefetched
}

public let attributeGraphVendor = AttributeGraphVendor.compute

#endif
