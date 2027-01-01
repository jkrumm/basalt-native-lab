#if os(iOS)
  import Darwin
  import Foundation

  /// The process's own `phys_footprint`, once a second in `Documents/lab-footprint.jsonl`.
  @MainActor
  enum Footprint {
    private static let file = DriverFile(URL.documentsDirectory.appending(path: "lab-footprint.jsonl"))
    private static var timer: (any DispatchSourceTimer)?

    static func start() {
      file.restart()
      timer = makeTimer(to: file)
    }

    nonisolated private static func makeTimer(to file: DriverFile) -> any DispatchSourceTimer {
      let timer = DispatchSource.makeTimerSource(queue: .global(qos: .utility))
      timer.schedule(deadline: .now(), repeating: 1, leeway: .milliseconds(100))
      timer.setEventHandler {
        guard let mib = mib() else { return }
        file.append(["t": .decimal(Clock.now()), "mib": .decimal(mib)])
      }
      timer.resume()
      return timer
    }

    /// Nil when the kernel does not answer.
    nonisolated private static func mib() -> Double? {
      var info = task_vm_info_data_t()
      var count = mach_msg_type_number_t(
        MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
      let status = withUnsafeMutablePointer(to: &info) {
        $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
          task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
        }
      }
      return status == KERN_SUCCESS ? Double(info.phys_footprint) / 1_048_576 : nil
    }
  }
#endif
