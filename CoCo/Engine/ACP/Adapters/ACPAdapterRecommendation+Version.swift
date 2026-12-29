nonisolated extension ACPAdapterRecommendation {

    /// What npm is asked for: that very version, or its newest when none is given.
    func installArguments(of version: ACPAdapterVersion?) -> [String] {
        guard let version else { return installArguments }

        return ["install", "-g", "\(packageName)@\(version)"]
    }

    /// The same, as it would be typed.
    func installCommand(of version: ACPAdapterVersion?) -> String {
        (["npm"] + installArguments(of: version)).joined(separator: " ")
    }
}
