#if os(macOS)
import Darwin
import Foundation

/// Starts a login shell in a terminal of its own.
///
/// It takes two steps, as neither does it all. `forkpty` gives the child its terminal, which `posix_spawn` cannot: `fish`
/// has no jobs without it. Then the child turns into the shell with `posix_spawn`, and not with `execve`: that closes
/// every file but the terminal in the child itself, whatever the app opened meanwhile, and goes to the folder that was
/// checked, not to one that took its place. When any of it fails no shell starts, and the child says why.
nonisolated enum ShellLauncher {

    struct Shell: Sendable {

        let login   : LoginShell
        let pid     : pid_t
        let terminal: PseudoTerminal
    }

    /// Off the main thread: a folder can be on a disk that takes its time, or need the person's permission first.
    /// `nil` when `process` was told to end before the shell was up.
    @concurrent
    static func launch(
        _ options: TerminalLaunchOptions,
        resolver : any LoginShellResolving,
        size     : winsize,
        process  : ShellProcess,
        onExit   : @escaping @Sendable () -> Void
    ) async throws(ShellLaunchFailure) -> Shell? {
        // To be gone to, not listed: that is all a shell needs.
        let path   = options.cwd.path(percentEncoded: false)
        let folder = open(path, O_SEARCH | O_DIRECTORY | O_CLOEXEC)
        guard folder >= 0 else { throw .folder(path, errno: errno) }
        defer { close(folder) }

        let login       = resolver.resolve(override: options.shellOverride)
        let environment = TerminalEnvironment.variables(for: login, overrides: options.environmentOverrides)
        var terminal: PseudoTerminal?
        let pid = try process.start(onExit: onExit) { () throws(ShellLaunchFailure) in
            let (pid, descriptor) = try fork(into: login, environment: environment, folder: folder, size: size)
            terminal = PseudoTerminal(descriptor: descriptor)
            return pid
        }
        guard let pid, let terminal else { return nil }

        return Shell(login: login, pid: pid, terminal: terminal)
    }

    private static func fork(
        into login : LoginShell,
        environment: [String: String],
        folder     : Int32,
        size       : winsize
    ) throws(ShellLaunchFailure) -> (pid: pid_t, terminal: Int32) {
        let name = login.name
        func check(_ code: Int32) throws(ShellLaunchFailure) {
            if code != 0 { throw .shell(name, errno: code) }
        }

        // All the child needs is ready before there is one: with the app's other threads gone, it can only make plain
        // system calls, and none that may take memory.
        let actions = UnsafeMutablePointer<posix_spawn_file_actions_t?>.allocate(capacity: 1)
        actions.initialize(to: nil)
        defer { actions.deallocate() }
        try check(posix_spawn_file_actions_init(actions))
        defer { posix_spawn_file_actions_destroy(actions) }
        try check(posix_spawn_file_actions_addfchdir(actions, folder))
        for descriptor in STDIN_FILENO ... STDERR_FILENO {
            try check(posix_spawn_file_actions_addinherit_np(actions, descriptor))
        }

        let attributes = UnsafeMutablePointer<posix_spawnattr_t?>.allocate(capacity: 1)
        attributes.initialize(to: nil)
        defer { attributes.deallocate() }
        try check(posix_spawnattr_init(attributes))
        defer { posix_spawnattr_destroy(attributes) }
        // Nor does the shell take over which signals the app ignores or holds back.
        var every = sigset_t()
        var none  = sigset_t()
        sigfillset(&every)
        sigemptyset(&none)
        try check(posix_spawnattr_setsigdefault(attributes, &every))
        try check(posix_spawnattr_setsigmask(attributes, &none))
        try check(posix_spawnattr_setflags(attributes, Int16(
            POSIX_SPAWN_SETEXEC | POSIX_SPAWN_CLOEXEC_DEFAULT | POSIX_SPAWN_SETSIGDEF | POSIX_SPAWN_SETSIGMASK
        )))

        let path      = strdup(login.path)
        let arguments = strings([login.execName])
        let variables = strings(environment.map { "\($0.key)=\($0.value)" })
        let failure   = UnsafeMutablePointer<Int32>.allocate(capacity: 1)
        failure.initialize(to: 0)
        defer {
            free(path)
            for list in [arguments, variables] {
                list.forEach { free($0) }
                list.deallocate()
            }
            failure.deallocate()
        }
        guard let path, let argv = arguments.baseAddress, let envp = variables.baseAddress else { throw .shell(name, errno: ENOMEM) }

        // The child writes here why it could not turn into the shell. It closes by itself when it can.
        var report: (read: Int32, write: Int32) = (-1, -1)
        let isOpen = withUnsafeMutablePointer(to: &report) {
            $0.withMemoryRebound(to: Int32.self, capacity: 2) { pipe($0) == 0 }
        }
        guard isOpen else { throw .shell(name, errno: errno) }
        defer { close(report.read) }
        for descriptor in [report.read, report.write] {
            _ = fcntl(descriptor, F_SETFD, FD_CLOEXEC)
        }

        let output = report.write
        var size   = size
        var main   = Int32(-1)
        let pid    = forkpty(&main, nil, nil, &size)
        if pid == 0 {
            failure.pointee = tcgetpgrp(STDIN_FILENO) == getpid() ? posix_spawn(nil, path, actions, attributes, argv, envp) : ENOTTY
            _ = write(output, failure, MemoryLayout<Int32>.size)
            _exit(127)
        }
        let code = errno
        close(output)
        guard pid > 0 else { throw .shell(name, errno: code) }

        // For what else the app starts. The shell itself never has it.
        _ = fcntl(main, F_SETFD, FD_CLOEXEC)
        var count: Int
        repeat {
            count = read(report.read, failure, MemoryLayout<Int32>.size)
        } while count < 0 && errno == EINTR
        guard count == 0 else {
            close(main)
            waitpid(pid, nil, 0)
            throw .shell(name, errno: count > 0 ? failure.pointee : EIO)
        }
        return (pid, main)
    }

    /// `strings` as C has them, with the `nil` at the end.
    private static func strings(_ strings: [String]) -> UnsafeMutableBufferPointer<UnsafeMutablePointer<CChar>?> {
        let list = UnsafeMutableBufferPointer<UnsafeMutablePointer<CChar>?>.allocate(capacity: strings.count + 1)
        _ = list.initialize(from: strings.map { strdup($0) } + [nil])
        return list
    }
}
#endif
