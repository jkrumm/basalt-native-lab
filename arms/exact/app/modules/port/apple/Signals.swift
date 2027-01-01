import Darwin
import Foundation
import os

/// The three signposts of the port, in Points of Interest. Each is also a line of the file the driver reads:
/// `Documents/lab/results.jsonl` on the iPhone, the file `LAB_SIGNPOSTS` names on the Mac.
enum Signal: String {
  case ready = "lab.ready"
  case presented = "lab.presented"
  case stall = "lab.stall"

  private static let signposter = OSSignposter(
    subsystem: "com.jkrumm.basaltlab", category: .pointsOfInterest)

  func post(_ screen: String = "") {
    switch self {
    case .ready: Self.signposter.emitEvent("lab.ready", "\(screen, privacy: .public)")
    case .presented: Self.signposter.emitEvent("lab.presented")
    case .stall: Self.signposter.emitEvent("lab.stall")
    }
    DriverFile.signals?.append(["signpost": .name(rawValue), "t": .decimal(Clock.now())])
  }
}

/// Milliseconds of `mach_continuous_time`, the clock the drivers stamp their inputs with.
enum Clock {
  static func now() -> Double {
    var timebase = mach_timebase_info_data_t()
    mach_timebase_info(&timebase)
    return Double(mach_continuous_time()) * Double(timebase.numer) / Double(timebase.denom) / 1_000_000
  }

  /// When the kernel created this process; nil when it does not say.
  static func processStart() -> Double? {
    var name = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
    var info = kinfo_proc()
    var size = MemoryLayout<kinfo_proc>.stride
    var wall = timeval()
    guard sysctl(&name, u_int(name.count), &info, &size, nil, 0) == 0, gettimeofday(&wall, nil) == 0
    else { return nil }
    let started = info.kp_proc.p_un.__p_starttime
    let age =
      Double(wall.tv_sec - started.tv_sec) * 1000 + Double(wall.tv_usec - started.tv_usec) / 1000
    return now() - age
  }
}

/// A JSON Lines file a driver reads. A line is stamped by the caller and written in order on the file's queue, off the
/// main thread.
final class DriverFile: Sendable {
  enum Value {
    case name(String)
    case decimal(Double)

    fileprivate var json: String {
      switch self {
      case .name(let text): "\"\(text)\""
      case .decimal(let number): String(format: "%.1f", number)
      }
    }
  }

  private let url: URL
  private let queue: DispatchQueue

  init(_ url: URL) {
    self.url = url
    queue = DispatchQueue(label: "com.jkrumm.basaltlab.\(url.lastPathComponent)", qos: .utility)
  }

  #if os(iOS)
    static let signals: DriverFile? = DriverFile(URL.documentsDirectory.appending(path: "lab/results.jsonl"))
  #else
    static let signals = ProcessInfo.processInfo.environment["LAB_SIGNPOSTS"].map {
      DriverFile(URL(fileURLWithPath: $0))
    }
  #endif

  /// Empties the file, creating its folder.
  func restart() {
    queue.async { [url] in
      Self.reporting {
        try FileManager.default.createDirectory(
          at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data().write(to: url)
      }
    }
  }

  func append(_ fields: KeyValuePairs<String, Value>) {
    let line = Self.line(fields)
    queue.async { [url] in
      Self.reporting {
        if !FileManager.default.fileExists(atPath: url.path) { try Data().write(to: url) }
        let handle = try FileHandle(forWritingTo: url)
        defer { try? handle.close() }
        try handle.seekToEnd()
        try handle.write(contentsOf: Data(line.utf8))
      }
    }
  }

  static func line(_ fields: KeyValuePairs<String, Value>) -> String {
    "{" + fields.map { "\"\($0.key)\":\($0.value.json)" }.joined(separator: ",") + "}\n"
  }

  /// Waits until every line asked for is on disk.
  func flush() {
    queue.sync {}
  }

  private static func reporting(_ work: () throws -> Void) {
    do {
      try work()
    } catch {
      FileHandle.standardError.write(Data("lab: driver file: \(error)\n".utf8))
    }
  }
}
