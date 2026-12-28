import Foundation

struct ShellResult {
    let exitCode: Int32
    let output: String
}

enum ShellRunner {
    static let androidHome: String = {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        return ProcessInfo.processInfo.environment["ANDROID_HOME"] ?? "\(home)/Library/Android/sdk"
    }()

    static let javaHome: String = {
        let brewJdk17 = "/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home"
        if FileManager.default.fileExists(atPath: brewJdk17) {
            return brewJdk17
        }
        return ProcessInfo.processInfo.environment["JAVA_HOME"] ?? ""
    }()

    static var adbPath: String { "\(androidHome)/platform-tools/adb" }
    static var emulatorPath: String { "\(androidHome)/emulator/emulator" }
    static var avdManagerClasspath: String {
        "/opt/homebrew/share/android-commandlinetools/cmdline-tools/latest/lib/avdmanager-classpath.jar"
    }

    static func baseEnvironment() -> [String: String] {
        var env = ProcessInfo.processInfo.environment
        env["ANDROID_HOME"] = androidHome
        env["ANDROID_SDK_ROOT"] = androidHome
        if !javaHome.isEmpty {
            env["JAVA_HOME"] = javaHome
        }
        return env
    }

    static func run(
        executable: String,
        arguments: [String],
        input: String? = nil
    ) async -> ShellResult {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: executable)
                process.arguments = arguments
                process.environment = baseEnvironment()

                let pipe = Pipe()
                process.standardOutput = pipe
                process.standardError = pipe

                if let input {
                    let inPipe = Pipe()
                    process.standardInput = inPipe
                    if let data = input.data(using: .utf8) {
                        inPipe.fileHandleForWriting.write(data)
                    }
                    try? inPipe.fileHandleForWriting.close()
                }

                do {
                    try process.run()
                    let data = pipe.fileHandleForReading.readDataToEndOfFile()
                    process.waitUntilExit()
                    let text = String(data: data, encoding: .utf8) ?? ""
                    continuation.resume(returning: ShellResult(exitCode: process.terminationStatus, output: text.trimmingCharacters(in: .whitespacesAndNewlines)))
                } catch {
                    continuation.resume(returning: ShellResult(exitCode: -1, output: error.localizedDescription))
                }
            }
        }
    }

    static func spawnDetached(executable: String, arguments: [String]) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        process.environment = baseEnvironment()
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
    }
}
