/// EffortLabelDiff tells which words in the column of efforts are not the ones that were there.
nonisolated enum EffortLabelDiff {

    /// The places in `new` where there was another word, or none.
    static func changed(
        from old: [String],
        to new  : [String]
    ) -> [Int] {
        new.indices.filter { !old.indices.contains($0) || old[$0] != new[$0] }
    }
}
