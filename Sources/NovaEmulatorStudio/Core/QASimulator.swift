import Foundation

@MainActor
final class QASimulator: ObservableObject {
    @Published var logcatLines: [String] = []
    @Published var lastActionResult: String = ""

    private var logcatProcess: Process?

    func sendSmsOtp(serial: String, sender: String, message: String) async {
        let res = await ShellRunner.run(
            executable: ShellRunner.adbPath,
            arguments: ["-s", serial, "emu", "sms", "send", sender, message]
        )
        lastActionResult = res.exitCode == 0 ? "SMS sent from \(sender)" : res.output
    }

    func simulateIncomingCall(serial: String, number: String) async {
        let res = await ShellRunner.run(
            executable: ShellRunner.adbPath,
            arguments: ["-s", serial, "emu", "gsm", "call", number]
        )
        lastActionResult = res.exitCode == 0 ? "Incoming call from \(number)" : res.output
    }

    func endCall(serial: String, number: String) async {
        let res = await ShellRunner.run(
            executable: ShellRunner.adbPath,
            arguments: ["-s", serial, "emu", "gsm", "cancel", number]
        )
        lastActionResult = res.exitCode == 0 ? "Ended call \(number)" : res.output
    }

    func setGpsLocation(serial: String, latitude: Double, longitude: Double) async {
        let res = await ShellRunner.run(
            executable: ShellRunner.adbPath,
            arguments: ["-s", serial, "emu", "geo", "fix", "\(longitude)", "\(latitude)"]
        )
        lastActionResult = res.exitCode == 0 ? "GPS set to \(latitude), \(longitude)" : res.output
    }

    func setNetworkSpeed(serial: String, profile: String) async {
        let res = await ShellRunner.run(
            executable: ShellRunner.adbPath,
            arguments: ["-s", serial, "emu", "network", "speed", profile]
        )
        lastActionResult = res.exitCode == 0 ? "Network profile: \(profile)" : res.output
    }

    func setBattery(serial: String, level: Int, charging: Bool) async {
        let lvl = await ShellRunner.run(
            executable: ShellRunner.adbPath,
            arguments: ["-s", serial, "emu", "power", "capacity", "\(level)"]
        )
        let ac = await ShellRunner.run(
            executable: ShellRunner.adbPath,
            arguments: ["-s", serial, "emu", "power", "ac", charging ? "on" : "off"]
        )
        lastActionResult = (lvl.exitCode == 0 && ac.exitCode == 0)
            ? "Battery \(level)% (\(charging ? "Charging" : "Discharging"))"
            : "\(lvl.output) \(ac.output)"
    }

    func triggerFingerprint(serial: String, matched: Bool) async {
        let fingerId = matched ? "1" : "99"
        let res = await ShellRunner.run(
            executable: ShellRunner.adbPath,
            arguments: ["-s", serial, "emu", "finger", "touch", fingerId]
        )
        lastActionResult = res.exitCode == 0
            ? (matched ? "Fingerprint touch (valid)" : "Fingerprint touch (unrecognized)")
            : res.output
    }

    func sendKeyboardText(serial: String, text: String) async {
        let escaped = escapeForAdbInputText(text)
        let res = await ShellRunner.run(
            executable: ShellRunner.adbPath,
            arguments: ["-s", serial, "shell", "input", "text", escaped]
        )
        lastActionResult = res.exitCode == 0 ? "Sent keyboard text to phone" : res.output
    }

    func sendKeyEvent(serial: String, keyCode: Int) async {
        let res = await ShellRunner.run(
            executable: ShellRunner.adbPath,
            arguments: ["-s", serial, "shell", "input", "keyevent", "\(keyCode)"]
        )
        lastActionResult = res.exitCode == 0 ? "Sent key \(keyCode)" : res.output
    }

    private func escapeForAdbInputText(_ input: String) -> String {
        var out = ""
        for ch in input {
            if ch == " " {
                out += "%s"
            } else if "\"'\\&|;<>()$`".contains(ch) {
                out += "\\\(ch)"
            } else {
                out.append(ch)
            }
        }
        return out
    }

    func startLogcat(serial: String) {
        stopLogcat()
        logcatLines = []
        let process = Process()
        process.executableURL = URL(fileURLWithPath: ShellRunner.adbPath)
        process.arguments = ["-s", serial, "logcat", "-v", "time", "-T", "40"]
        process.environment = ShellRunner.baseEnvironment()

        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe

        pipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard !data.isEmpty, let chunk = String(data: data, encoding: .utf8) else { return }
            let newLines = chunk.components(separatedBy: .newlines).filter { !$0.isEmpty }
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.logcatLines.append(contentsOf: newLines)
                if self.logcatLines.count > 250 {
                    self.logcatLines.removeFirst(self.logcatLines.count - 250)
                }
            }
        }

        try? process.run()
        logcatProcess = process
    }

    func stopLogcat() {
        logcatProcess?.terminate()
        logcatProcess = nil
    }
}
