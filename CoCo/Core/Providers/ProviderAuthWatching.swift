/// Tells when somebody may have signed in to an agent or out of it, out of what happens and never by asking again and
/// again.
nonisolated protocol ProviderAuthWatching: Sendable {

    /// One for all the events that come together. They are for a single listener.
    var readings: AsyncStream<ProviderAuthReading> { get }

    func note(_ event: ProviderAuthEvent)
}
