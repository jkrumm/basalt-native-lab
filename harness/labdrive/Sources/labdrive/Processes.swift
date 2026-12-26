import AppKit
import Darwin
import LabdriveCore

typealias SetDisclaim = @convention(c) (UnsafeMutablePointer<posix_spawnattr_t?>, Int32) -> Int32

/// macOS judges a program's privacy grants by its responsible process, which a shell's child inherits from the terminal.
/// A disclaimed process answers for itself, so the grants of labdrive.app hold from any terminal and an arm never borrows them.
let setDisclaim: SetDisclaim? = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "responsibility_spawnattrs_setdisclaim")
    .map { unsafeBitCast($0, to: SetDisclaim.self) }

func withCStrings<R>(_ strings: [String], _ body: ([UnsafeMutablePointer<CChar>?]) -> R) -> R {
    let pointers = strings.map { strdup($0) }
    defer { pointers.forEach { free($0) } }
    return body(pointers + [nil])
}

/// Replaces this process with itself, disclaimed. Returns when there is nothing to do or the system refuses.
func disclaimSelf() {
    let mark = "LABDRIVE_DISCLAIMED"
    guard getenv(mark) == nil, let setDisclaim, let path = Bundle.main.executablePath else { return }
    setenv(mark, "1", 1)
    var attr: posix_spawnattr_t?
    posix_spawnattr_init(&attr)
    defer { posix_spawnattr_destroy(&attr) }
    guard setDisclaim(&attr, 1) == 0 else { return }
    posix_spawnattr_setflags(&attr, Int16(POSIX_SPAWN_SETEXEC))
    _ = withCStrings([path] + CommandLine.arguments.dropFirst()) { argv in posix_spawn(nil, path, nil, &attr, argv, environ) }
}

/// A started app under test.
final class ArmProcess {
    let pid: pid_t
    /// mach_continuous_time just before the exec, ms: where cold and warm start begin.
    let execMs: Double

    /// Starts a .app's executable (or a bare one) with its output in `log`.
    init(app: URL, arguments: [String], environment: [String: String] = [:], log: URL) throws {
        let executable = try Self.executable(of: app)
        // Before the stamp, so the launch's time holds none of it.
        Desktop.leaveFront(launching: true)
        var attr: posix_spawnattr_t?
        posix_spawnattr_init(&attr)
        defer { posix_spawnattr_destroy(&attr) }
        _ = setDisclaim?(&attr, 1)
        posix_spawnattr_setflags(&attr, Int16(POSIX_SPAWN_CLOEXEC_DEFAULT))
        var files: posix_spawn_file_actions_t?
        posix_spawn_file_actions_init(&files)
        defer { posix_spawn_file_actions_destroy(&files) }
        posix_spawn_file_actions_addopen(&files, 0, "/dev/null", O_RDONLY, 0)
        posix_spawn_file_actions_addopen(&files, 1, log.path, O_WRONLY | O_CREAT | O_TRUNC, 0o644)
        posix_spawn_file_actions_adddup2(&files, 1, 2)

        let env = ProcessInfo.processInfo.environment.merging(environment) { _, new in new }.filter { $0.key != "LABDRIVE_DISCLAIMED" }
        var child: pid_t = 0
        let (stamp, status) = withCStrings([executable.path] + arguments) { argv in
            withCStrings(env.map { "\($0.key)=\($0.value)" }) { envp in
                let stamp = Clock.now()
                return (stamp, posix_spawn(&child, executable.path, &files, &attr, argv, envp))
            }
        }
        guard status == 0 else { throw LabError.failed("cannot start \(app.lastPathComponent): \(String(cString: strerror(status)))") }
        pid = child
        execMs = stamp
    }

    static func executable(of app: URL) throws -> URL {
        if app.pathExtension == "app" {
            guard let url = Bundle(url: app)?.executableURL else { throw LabError.notRun("\(app.lastPathComponent) is not built") }
            return url
        }
        guard FileManager.default.isExecutableFile(atPath: app.path) else { throw LabError.notRun("\(app.lastPathComponent) is not built") }
        return app
    }

    private var reaped = false

    /// Also collects the exit status, so a dead arm is no zombie.
    var isRunning: Bool {
        if !reaped, waitpid(pid, nil, WNOHANG) == pid { reaped = true }
        return !reaped
    }

    /// Asks the app to quit, then insists.
    func quit() {
        guard isRunning else { return }
        NSRunningApplication(processIdentifier: pid)?.terminate()
        if gone(within: 3000) { return }
        kill(pid, SIGTERM)
        if gone(within: 2000) { return }
        kill(pid, SIGKILL)
        _ = gone(within: 2000)
    }

    private func gone(within ms: Double) -> Bool {
        let deadline = Clock.now() + ms
        while isRunning {
            if Clock.now() > deadline { return false }
            Clock.sleep(ms: 20)
        }
        return true
    }

    /// A launch starts with the arm's process dead.
    static func quitRunning(bundleID: String) throws {
        let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
        running.forEach { $0.terminate() }
        let deadline = Clock.now() + 5000
        for app in running {
            while kill(app.processIdentifier, 0) == 0 {
                if Clock.now() > deadline { throw LabError.failed("an open \(bundleID) does not quit") }
                Clock.sleep(ms: 50)
            }
        }
    }
}

/// Runs a tool to its end and returns its exit status with stdout and stderr.
func runTool(_ tool: URL, _ arguments: [String], cwd: URL? = nil) throws -> (status: Int32, out: String, err: String) {
    let p = Process()
    p.executableURL = tool
    p.arguments = arguments
    p.currentDirectoryURL = cwd
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("labdrive-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: dir) }
    func sink(_ name: String) throws -> (URL, FileHandle) {
        let url = dir.appendingPathComponent(name)
        FileManager.default.createFile(atPath: url.path, contents: nil)
        return (url, try FileHandle(forWritingTo: url))
    }
    // Files, not pipes: a tool that fills one pipe while the other is read would hang.
    let (outURL, out) = try sink("out"), (errURL, err) = try sink("err")
    p.standardInput = FileHandle.nullDevice
    p.standardOutput = out
    p.standardError = err
    try p.run()
    p.waitUntilExit()
    return (p.terminationStatus, try String(contentsOf: outURL, encoding: .utf8), try String(contentsOf: errURL, encoding: .utf8))
}
