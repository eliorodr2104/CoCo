/// Something after which an agent may be signed in or out. Nothing else has the sign-ins looked at: no timer does.
nonisolated enum ProviderAuthEvent: Sendable, Hashable {

    case windowBecameKey
    /// Settings were closed, or another window took their place.
    case leftSettings
    /// A terminal was put away or its shell ended, which is where people sign in.
    case terminalClosed
    /// The person asked for it, in Settings.
    case refreshed
    /// A turn was refused for want of a sign-in.
    case signInRequired(ModelProvider)
    /// One that was taken for signed out answered.
    case answered(ModelProvider)
    /// The system told that a marker, or the folder it goes in, is not what it was.
    case markerTouched
}
