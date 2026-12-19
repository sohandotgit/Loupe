extension String {
    /// Decodes UTF-8, replacing invalid bytes with U+FFFD.
    ///
    /// Git output and file contents are shown even when they aren't valid UTF-8, so a stray
    /// Latin-1 byte costs one replacement character instead of the whole file.
    public init(lossyUTF8 bytes: some Collection<UInt8>) {
        self.init(decoding: bytes, as: UTF8.self)
    }
}
