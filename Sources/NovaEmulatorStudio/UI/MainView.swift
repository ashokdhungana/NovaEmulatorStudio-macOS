import SwiftUI
import UniformTypeIdentifiers

struct MainView: View {
    @StateObject private var engine = EmulatorEngine()
    @StateObject private var qa = QASimulator()

    @State private var newAvdName = ""
    @State private var snapshotTag = "clean_playstore"
    @State private var enableWebcam = true
    @State private var enableKeyboard = true
    @State private var enableMicrophone = true
    @State private var keyboardInputText = ""
    @State private var cpuCores = 4
    @State private var ramMb = 3072

    // QA Controls State
    @State private var smsSender = "+15550199"
    @State private var smsBody = "Your verification code is 482910"
    @State private var callNumber = "+15550100"
    @State private var latitude = "27.7172"
    @State private var longitude = "85.3240"
    @State private var batteryLevel: Double = 85
    @State private var isCharging = true
    @State private var networkProfile = "full"
    @State private var androidIdText = ""
    @State private var isDropTargeted = false

    var body: some View {
        HSplitView {
            instanceSidebar
                .frame(minWidth: 230, maxWidth: 280)

            workspacePane
                .frame(minWidth: 420)

            qaSidebar
                .frame(minWidth: 270, maxWidth: 330)
        }
        .frame(minWidth: 980, minHeight: 680)
        .task {
            await engine.refresh()
            if let serial = engine.selectedInstance?.runningSerial {
                qa.startLogcat(serial: serial)
            }
        }
        .onChange(of: engine.selectedInstance?.runningSerial) { newSerial in
            if let serial = newSerial {
                qa.startLogcat(serial: serial)
            } else {
                qa.stopLogcat()
            }
        }
    }

    // MARK: - Left Sidebar: Multi-Instance Manager
    private var instanceSidebar: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Android Instances")
                    .font(.headline)
                Spacer()
                Button {
                    Task { await engine.refresh() }
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .buttonStyle(.borderless)
            }

            List(engine.instances, selection: $engine.selectedAvdName) { avd in
                HStack {
                    Circle()
                        .fill(avd.isRunning ? Color.green : Color.secondary.opacity(0.4))
                        .frame(width: 9, height: 9)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(avd.name)
                            .font(.subheadline.weight(.medium))
                        Text(avd.runningSerial ?? "Stopped")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                .tag(avd.name)
                .contextMenu {
                    if !avd.isRunning {
                        Button("Start (Play Store + Webcam + Mic + Keyboard)") {
                            engine.startInstance(
                                avd,
                                enableWebcam: enableWebcam,
                                enableKeyboard: enableKeyboard,
                                enableMicrophone: enableMicrophone,
                                cores: cpuCores,
                                ramMb: ramMb
                            )
                        }
                    } else {
                        Button("Stop") {
                            Task { await engine.stopInstance(avd) }
                        }
                    }
                    Divider()
                    Button("Delete AVD", role: .destructive) {
                        Task { await engine.deleteAvd(avd) }
                    }
                }
            }
            .listStyle(.inset)

            Divider()

            VStack(alignment: .leading, spacing: 8) {
                Text("New Play Store AVD")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                HStack {
                    TextField("Name (e.g. PixelQA)", text: $newAvdName)
                        .textFieldStyle(.roundedBorder)
                    Button("Create") {
                        let name = newAvdName
                        newAvdName = ""
                        Task { await engine.createAvd(name: name) }
                    }
                    .disabled(newAvdName.trimmingCharacters(in: .whitespaces).isEmpty || engine.isBusy)
                }
            }
        }
        .padding(12)
    }

    // MARK: - Center: Instance Workspace & Logcat
    private var workspacePane: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let avd = engine.selectedInstance {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(avd.name)
                            .font(.title2.weight(.semibold))
                        Text(avd.isRunning ? "Running on \(avd.runningSerial ?? "") • Play Store Enabled" : "Stopped")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if avd.isRunning {
                        Button("Stop") {
                            Task { await engine.stopInstance(avd) }
                        }
                        .buttonStyle(.bordered)
                    } else {
                        Button("Boot (Webcam + Mic + Keyboard)") {
                            engine.startInstance(
                                avd,
                                enableWebcam: enableWebcam,
                                enableKeyboard: enableKeyboard,
                                enableMicrophone: enableMicrophone,
                                cores: cpuCores,
                                ramMb: ramMb
                            )
                            Task {
                                try? await Task.sleep(nanoseconds: 4_000_000_000)
                                await engine.refresh()
                            }
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }

                // Hardware / Launch Options
                GroupBox("Virtual Hardware, Camera, Mic & Laptop Keyboard") {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 14) {
                            Toggle("MacBook Webcam -> Camera", isOn: $enableWebcam)
                            Toggle("Mac Mic -> Phone Mic", isOn: $enableMicrophone)
                            Toggle("Laptop Keyboard (hw.keyboard)", isOn: $enableKeyboard)
                        }
                        HStack(spacing: 16) {
                            Spacer()
                            Picker("CPU", selection: $cpuCores) {
                                Text("2 Cores").tag(2)
                                Text("4 Cores").tag(4)
                                Text("6 Cores").tag(6)
                            }
                            .frame(width: 120)
                            Picker("RAM", selection: $ramMb) {
                                Text("2 GB").tag(2048)
                                Text("3 GB").tag(3072)
                                Text("4 GB").tag(4096)
                            }
                            .frame(width: 120)
                        }
                    }
                    .padding(4)
                }

                if let serial = avd.runningSerial {
                    // Quick Actions
                    GroupBox("Play Store, NovaOS & Camera") {
                        HStack(spacing: 10) {
                            Button("Install & Launch NovaOS") {
                                Task { await engine.installAndLaunchNovaOS(serial: serial) }
                            }
                            .buttonStyle(.borderedProminent)

                            Button("Open Play Store") {
                                Task { await engine.openPlayStore(serial: serial) }
                            }
                            Button("Open Camera") {
                                Task { await engine.openAndroidCamera(serial: serial) }
                            }
                            Button("Android ID") {
                                Task { androidIdText = await engine.fetchAndroidId(serial: serial) }
                            }
                        }
                        .padding(4)
                        if !androidIdText.isEmpty {
                            Text("Device Android ID: \(androidIdText)")
                                .font(.caption.monospaced())
                                .textSelection(.enabled)
                                .padding(.top, 4)
                        }
                    }

                    // Laptop Keyboard -> Phone Input
                    GroupBox("Laptop Keyboard -> Phone Input") {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                TextField("Type text to send to phone...", text: $keyboardInputText)
                                    .textFieldStyle(.roundedBorder)
                                    .onSubmit {
                                        let text = keyboardInputText
                                        guard !text.isEmpty else { return }
                                        keyboardInputText = ""
                                        Task { await qa.sendKeyboardText(serial: serial, text: text) }
                                    }
                                Button("Send Text") {
                                    let text = keyboardInputText
                                    guard !text.isEmpty else { return }
                                    keyboardInputText = ""
                                    Task { await qa.sendKeyboardText(serial: serial, text: text) }
                                }
                            }
                            HStack(spacing: 8) {
                                Button("Enter") { Task { await qa.sendKeyEvent(serial: serial, keyCode: 66) } }
                                Button("Backspace") { Task { await qa.sendKeyEvent(serial: serial, keyCode: 67) } }
                                Button("Back") { Task { await qa.sendKeyEvent(serial: serial, keyCode: 4) } }
                                Button("Home") { Task { await qa.sendKeyEvent(serial: serial, keyCode: 3) } }
                                Button("Recents") { Task { await qa.sendKeyEvent(serial: serial, keyCode: 187) } }
                            }
                        }
                        .padding(4)
                    }

                    // Snapshots + APK Drop
                    HStack(spacing: 12) {
                        GroupBox("Snapshots") {
                            HStack {
                                TextField("Snapshot tag", text: $snapshotTag)
                                    .textFieldStyle(.roundedBorder)
                                Button("Save") {
                                    Task { await engine.saveSnapshot(serial: serial, tag: snapshotTag) }
                                }
                                Button("Load") {
                                    Task { await engine.loadSnapshot(serial: serial, tag: snapshotTag) }
                                }
                            }
                            .padding(4)
                        }

                        GroupBox("APK Installer") {
                            Text(isDropTargeted ? "Drop .apk to install" : "Drag & drop .apk here")
                                .font(.caption)
                                .foregroundStyle(isDropTargeted ? .blue : .secondary)
                                .frame(maxWidth: .infinity, minHeight: 28)
                                .background(
                                    RoundedRectangle(cornerRadius: 8)
                                        .strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [4]))
                                        .foregroundStyle(isDropTargeted ? Color.blue : Color.secondary.opacity(0.4))
                                )
                                .onDrop(of: [.fileURL], isTargeted: $isDropTargeted) { providers in
                                    guard let provider = providers.first else { return false }
                                    provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                                        if let data = item as? Data,
                                           let url = URL(dataRepresentation: data, relativeTo: nil) {
                                            Task { @MainActor in
                                                await engine.installApk(serial: serial, apkPath: url.path)
                                            }
                                        }
                                    }
                                    return true
                                }
                        }
                    }

                    // Live Logcat
                    GroupBox("Live Logcat (\(qa.logcatLines.count) lines)") {
                        ScrollView {
                            LazyVStack(alignment: .leading, spacing: 2) {
                                ForEach(Array(qa.logcatLines.enumerated()), id: \.offset) { _, line in
                                    Text(line)
                                        .font(.system(size: 11, design: .monospaced))
                                        .textSelection(.enabled)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                } else {
                    Spacer()
                    Text("Click 'Boot with Mac Webcam' to launch this Play Store Android phone.")
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .center)
                    Spacer()
                }
            } else {
                Text("No AVDs found. Create a Play Store AVD in the left sidebar.")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

            HStack {
                Text(engine.statusMessage)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                if !qa.lastActionResult.isEmpty {
                    Text(qa.lastActionResult)
                        .font(.caption)
                        .foregroundStyle(.blue)
                }
            }
        }
        .padding(14)
    }

    // MARK: - Right Sidebar: QA Simulation
    private var qaSidebar: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("QA Simulation")
                    .font(.headline)

                let serial = engine.selectedInstance?.runningSerial

                GroupBox("SMS / OTP Simulator") {
                    VStack(alignment: .leading, spacing: 8) {
                        TextField("Sender", text: $smsSender)
                            .textFieldStyle(.roundedBorder)
                        TextField("Message", text: $smsBody)
                            .textFieldStyle(.roundedBorder)
                        Button("Send SMS") {
                            guard let serial else { return }
                            Task { await qa.sendSmsOtp(serial: serial, sender: smsSender, message: smsBody) }
                        }
                        .disabled(serial == nil)
                    }
                    .padding(4)
                }

                GroupBox("Voice Call (RIL)") {
                    VStack(alignment: .leading, spacing: 8) {
                        TextField("Caller Number", text: $callNumber)
                            .textFieldStyle(.roundedBorder)
                        HStack {
                            Button("Incoming Call") {
                                guard let serial else { return }
                                Task { await qa.simulateIncomingCall(serial: serial, number: callNumber) }
                            }
                            Button("End") {
                                guard let serial else { return }
                                Task { await qa.endCall(serial: serial, number: callNumber) }
                            }
                        }
                        .disabled(serial == nil)
                    }
                    .padding(4)
                }

                GroupBox("GPS Location") {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            TextField("Lat", text: $latitude).textFieldStyle(.roundedBorder)
                            TextField("Lon", text: $longitude).textFieldStyle(.roundedBorder)
                        }
                        HStack {
                            Button("Apply GPS") {
                                guard let serial,
                                      let lat = Double(latitude),
                                      let lon = Double(longitude) else { return }
                                Task { await qa.setGpsLocation(serial: serial, latitude: lat, longitude: lon) }
                            }
                            Button("SF") {
                                latitude = "37.7749"; longitude = "-122.4194"
                                guard let serial else { return }
                                Task { await qa.setGpsLocation(serial: serial, latitude: 37.7749, longitude: -122.4194) }
                            }
                            Button("Tokyo") {
                                latitude = "35.6762"; longitude = "139.6503"
                                guard let serial else { return }
                                Task { await qa.setGpsLocation(serial: serial, latitude: 35.6762, longitude: 139.6503) }
                            }
                        }
                        .disabled(serial == nil)
                    }
                    .padding(4)
                }

                GroupBox("Network & Battery") {
                    VStack(alignment: .leading, spacing: 8) {
                        Picker("Speed", selection: $networkProfile) {
                            Text("5G / Full").tag("full")
                            Text("4G LTE").tag("lte")
                            Text("3G UMTS").tag("umts")
                            Text("2G EDGE").tag("edge")
                        }
                        .onChange(of: networkProfile) { next in
                            guard let serial else { return }
                            Task { await qa.setNetworkSpeed(serial: serial, profile: next) }
                        }
                        .disabled(serial == nil)

                        HStack {
                            Text("Battery: \(Int(batteryLevel))%")
                                .font(.caption)
                            Slider(value: $batteryLevel, in: 0...100, step: 5)
                        }
                        Toggle("AC Charging", isOn: $isCharging)
                        Button("Apply Battery") {
                            guard let serial else { return }
                            Task { await qa.setBattery(serial: serial, level: Int(batteryLevel), charging: isCharging) }
                        }
                        .disabled(serial == nil)
                    }
                    .padding(4)
                }

                GroupBox("Biometrics") {
                    HStack {
                        Button("Fingerprint Pass") {
                            guard let serial else { return }
                            Task { await qa.triggerFingerprint(serial: serial, matched: true) }
                        }
                        Button("Fail") {
                            guard let serial else { return }
                            Task { await qa.triggerFingerprint(serial: serial, matched: false) }
                        }
                    }
                    .disabled(serial == nil)
                    .padding(4)
                }
            }
            .padding(12)
        }
    }
}
