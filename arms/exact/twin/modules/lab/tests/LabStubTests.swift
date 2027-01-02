import Testing

/// Here for `exact module test lab` (make exact-swift-check), which compiles the stub against the types Exact generates.
@Test func stubAnswersNoPhotos() async throws {
  try await withModule { call in
    let opened = try await call("open", "{}")
    #expect(String(decoding: opened, as: UTF8.self).contains("photos"))
  }
}
