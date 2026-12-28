import Foundation

struct AvdInstance: Identifiable, Hashable {
    var id: String { name }
    let name: String
    var runningSerial: String?
    var isRunning: Bool { runningSerial != nil }
}

@MainActor
final class EmulatorEngine: ObservableObject {
    @Published var instances: [AvdInstance] = []
    @Published var selectedAvdName: String?
    @Published var statusMessage: String = "Ready"
    @Published var isBusy: Bool = false

    let defaultNovaOsApkPath = "/Users/anjalidhungana/ASHOK/NovaOS/app/build/outputs/apk/debug/app-debug.apk"

    var selectedInstance: AvdInstance? {
        instances.first { $0.name == selectedAvdName } ?? instances.first
    }

    func refresh() async {
        guard FileManager.default.fileExists(atPath: ShellRunner.emulatorPath) else {
            instances = []
            selectedAvdName = nil
            statusMessage = "Android Emulator binary missing at \(ShellRunner.emulatorPath). Install 'emulator' and a Play Store system image via sdkmanager."
            return
        }

        let avdRes = await ShellRunner.run(executable: ShellRunner.emulatorPath, arguments: ["-list-avds"])
        guard avdRes.exitCode == 0 else {
            instances = []
            selectedAvdName = nil
            statusMessage = avdRes.output
            return
        }

        let names = avdRes.output
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }

        let adbRes = await ShellRunner.run(executable: ShellRunner.adbPath, arguments: ["devices"])
        let serials = adbRes.output
            .components(separatedBy: .newlines)
            .dropFirst()
            .compactMap { line -> String? in
                let parts = line.split(whereSeparator: \.isWhitespace)
                guard parts.count >= 2, parts[1] == "device" else { return nil }
                return String(parts[0])
            }

        var serialToAvd: [String: String] = [:]
        for serial in serials {
            let nameRes = await ShellRunner.run(
                executable: ShellRunner.adbPath,
                arguments: ["-s", serial, "emu", "avd", "name"]
            )
            let avdName = nameRes.output
                .components(separatedBy: .newlines)
                .first { !$0.isEmpty && $0 != "OK" }?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if let avdName {
                serialToAvd[avdName] = serial
            }
        }

        instances = names.map { name in
            AvdInstance(name: name, runningSerial: serialToAvd[name])
        }
        if selectedAvdName == nil || !names.contains(selectedAvdName ?? "") {
            selectedAvdName = instances.first?.name
        }
    }

    func startInstance(
        _ avd: AvdInstance,
        enableWebcam: Bool = true,
        enableKeyboard: Bool = true,
        enableMicrophone: Bool = true,
        cores: Int = 4,
        ramMb: Int = 3072
    ) {
        configureAvdHardware(avdName: avd.name, enableKeyboard: enableKeyboard, enableMicrophone: enableMicrophone)
        var args = [
            "-avd", avd.name,
            "-gpu", "auto",
            "-cores", "\(cores)",
            "-memory", "\(ramMb)"
        ]
        if enableWebcam {
            args.append(contentsOf: ["-camera-back", "webcam0", "-camera-front", "webcam0"])
        }
        do {
            try ShellRunner.spawnDetached(executable: ShellRunner.emulatorPath, arguments: args)
            statusMessage = "Booting \(avd.name) (Play Store + Metal GPU\(enableWebcam ? " + Webcam" : "")\(enableMicrophone ? " + Mic" : "")\(enableKeyboard ? " + Keyboard" : ""))..."
        } catch {
            statusMessage = "Failed to launch \(avd.name): \(error.localizedDescription)"
        }
    }

    private func configureAvdHardware(avdName: String, enableKeyboard: Bool, enableMicrophone: Bool) {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let configPath = "\(home)/.android/avd/\(avdName).avd/config.ini"
        guard let raw = try? String(contentsOfFile: configPath, encoding: .utf8) else { return }

        var lines = raw.components(separatedBy: .newlines)
        func setIniKey(_ key: String, _ value: String) {
            if let idx = lines.firstIndex(where: { $0.hasPrefix("\(key)=") }) {
                lines[idx] = "\(key)=\(value)"
            } else {
                lines.append("\(key)=\(value)")
            }
        }
        setIniKey("hw.keyboard", enableKeyboard ? "yes" : "no")
        setIniKey("hw.audioInput", enableMicrophone ? "yes" : "no")
        setIniKey("hw.audioOutput", "yes")

        try? lines.joined(separator: "\n").write(toFile: configPath, atomically: true, encoding: .utf8)
    }

    func stopInstance(_ avd: AvdInstance) async {
        guard let serial = avd.runningSerial else { return }
        isBusy = true
        let res = await ShellRunner.run(executable: ShellRunner.adbPath, arguments: ["-s", serial, "emu", "kill"])
        statusMessage = res.exitCode == 0 ? "Stopped \(avd.name)" : res.output
        try? await Task.sleep(nanoseconds: 1_000_000_000)
        await refresh()
        isBusy = false
    }

    func createAvd(name: String, deviceId: String = "pixel_6") async {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: " ", with: "_")
        guard !clean.isEmpty else { return }
        isBusy = true
        statusMessage = "Creating AVD \(clean)..."
        let javaBin = "\(ShellRunner.javaHome)/bin/java"
        let res = await ShellRunner.run(
            executable: javaBin,
            arguments: [
                "-Dcom.android.sdkmanager.toolsdir=\(ShellRunner.androidHome)/cmdline-tools/latest",
                "-classpath", ShellRunner.avdManagerClasspath,
                "com.android.sdklib.tool.AvdManagerCli",
                "create", "avd",
                "-n", clean,
                "-k", "system-images;android-34;google_apis_playstore;arm64-v8a",
                "-d", deviceId,
                "--force"
            ],
            input: "no\n"
        )
        if res.exitCode == 0 {
            configureAvdHardware(avdName: clean, enableKeyboard: true, enableMicrophone: true)
        }
        statusMessage = res.exitCode == 0 ? "Created Play Store AVD: \(clean)" : res.output
        await refresh()
        isBusy = false
    }

    func deleteAvd(_ avd: AvdInstance) async {
        if avd.isRunning {
            await stopInstance(avd)
        }
        isBusy = true
        let javaBin = "\(ShellRunner.javaHome)/bin/java"
        let res = await ShellRunner.run(
            executable: javaBin,
            arguments: [
                "-Dcom.android.sdkmanager.toolsdir=\(ShellRunner.androidHome)/cmdline-tools/latest",
                "-classpath", ShellRunner.avdManagerClasspath,
                "com.android.sdklib.tool.AvdManagerCli",
                "delete", "avd", "-n", avd.name
            ]
        )
        statusMessage = res.exitCode == 0 ? "Deleted \(avd.name)" : res.output
        await refresh()
        isBusy = false
    }

    func saveSnapshot(serial: String, tag: String) async {
        let res = await ShellRunner.run(
            executable: ShellRunner.adbPath,
            arguments: ["-s", serial, "emu", "avd", "snapshot", "save", tag]
        )
        statusMessage = res.exitCode == 0 ? "Saved snapshot '\(tag)'" : res.output
    }

    func loadSnapshot(serial: String, tag: String) async {
        let res = await ShellRunner.run(
            executable: ShellRunner.adbPath,
            arguments: ["-s", serial, "emu", "avd", "snapshot", "load", tag]
        )
        statusMessage = res.exitCode == 0 ? "Loaded snapshot '\(tag)'" : res.output
    }

    func installApk(serial: String, apkPath: String) async {
        isBusy = true
        statusMessage = "Installing \(URL(fileURLWithPath: apkPath).lastPathComponent)..."
        let res = await ShellRunner.run(
            executable: ShellRunner.adbPath,
            arguments: ["-s", serial, "install", "-r", apkPath]
        )
        statusMessage = res.exitCode == 0 ? "Installed successfully!" : res.output
        isBusy = false
    }

    func installAndLaunchNovaOS(serial: String) async {
        await installApk(serial: serial, apkPath: defaultNovaOsApkPath)
        let res = await ShellRunner.run(
            executable: ShellRunner.adbPath,
            arguments: ["-s", serial, "shell", "am", "start", "-n", "com.novaos.launcher/.MainActivity"]
        )
        if res.exitCode == 0 {
            statusMessage = "NovaOS installed & launched on \(serial)"
        }
    }

    func openPlayStore(serial: String) async {
        let res = await ShellRunner.run(
            executable: ShellRunner.adbPath,
            arguments: ["-s", serial, "shell", "monkey", "-p", "com.android.vending", "-c", "android.intent.category.LAUNCHER", "1"]
        )
        statusMessage = res.exitCode == 0 ? "Opened Google Play Store" : res.output
    }

    func openAndroidCamera(serial: String) async {
        let res = await ShellRunner.run(
            executable: ShellRunner.adbPath,
            arguments: ["-s", serial, "shell", "am", "start", "-a", "android.media.action.IMAGE_CAPTURE"]
        )
        statusMessage = res.exitCode == 0 ? "Opened Android Camera" : res.output
    }

    func fetchAndroidId(serial: String) async -> String {
        let res = await ShellRunner.run(
            executable: ShellRunner.adbPath,
            arguments: ["-s", serial, "shell", "settings", "get", "secure", "android_id"]
        )
        return res.output
    }
}
