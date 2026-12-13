import SwiftUI
import IOBluetooth
import CoreBluetooth

struct Headset: Identifiable, Equatable, Sendable {
    let id:String
    let name:String
    let connected:Bool
    let audio:Bool
    let cells:[String:Int]
    var airPods:Bool { name.localizedCaseInsensitiveContains("AirPods") || cells["L"] != nil || cells["R"] != nil }
    var battery:Int? { [cells["L"],cells["R"],cells["Battery"]].compactMap { $0 }.min() }
    var detail:String {
        let levels = ["L","R","Case","Battery"].compactMap { key in cells[key].map { "\(key) \($0)%" } }.joined(separator:"  ")
        if levels.isEmpty { return connected ? "Connected" : "Not connected" }
        return connected ? levels : "Last seen • " + levels
    }
}

struct BluetoothReport: Sendable {
    let powered: Bool
    let devices: [Headset]
    var preferred:Headset? { devices.first(where:{ $0.airPods }) ?? devices.first(where:{ $0.audio }) }
    static func parse(_ data:Data) -> Self? {
        guard let root = try? JSONSerialization.jsonObject(with:data) as? [String:Any],
              let info = (root["SPBluetoothDataType"] as? [[String:Any]])?.first,
              let controller = info["controller_properties"] as? [String:Any],
              let state = controller["controller_state"] as? String, ["attrib_on","attrib_off"].contains(state) else { return nil }
        var devices = [Headset]()
        var seen = Set<String>()
        for key in ["device_connected","device_not_connected"] {
            for row in info[key] as? [[String:[String:Any]]] ?? [] {
                for (name,record) in row {
                    guard let address = record["device_address"] as? String,
                          address.range(of:"^([0-9a-fA-F]{2}[:-]){5}[0-9a-fA-F]{2}$",options:.regularExpression) != nil,
                          seen.insert(address).inserted else { continue }
                    var cells = [String:Int]()
                    for (field,short) in [("Left","L"),("Right","R"),("Case","Case"),("Main","Battery"),("","Battery")] {
                        guard let raw = record["device_batteryLevel"+field] else { continue }
                        let digits = String(describing:raw).trimmingCharacters(in:CharacterSet(charactersIn:"% "))
                        if let level = Int(digits), (0...100).contains(level) { cells[short] = level }
                    }
                    let type = (record["device_minorType"] as? String ?? "").lowercased()
                    let audio = ["headphone","headset","speaker","audio","earbud"].contains { type.contains($0) }
                    devices.append(Headset(id:address,name:name,connected:key=="device_connected",audio:audio,cells:cells))
                }
            }
        }
        func rank(_ d:Headset) -> Int { (d.airPods ? 0 : d.audio ? 2 : 4) + (d.connected ? 0 : 1) }
        return Self(powered:state=="attrib_on",devices:devices.sorted { (rank($0),$0.name) < (rank($1),$1.name) })
    }
    static func read() -> Self? {
        let process = Process(), pipe = Pipe()
        process.executableURL = URL(fileURLWithPath:"/usr/sbin/system_profiler")
        process.arguments = ["SPBluetoothDataType","-json","-timeout","6"]
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return nil }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return process.terminationStatus == 0 ? parse(data) : nil
    }
}

@MainActor final class BluetoothWidget: ObservableObject, IntegratedWidget {
    let id = Integration.bluetooth.rawValue
    let gate = IntegrationGate()
    var changingDeviceOrSending:Bool { busy }
    func clearReadings() {
        report = nil
        message = nil
        changedAt = .distantPast
    }
    let title = "Bluetooth"
    @Published private(set) var report:BluetoothReport?
    @Published private(set) var busy = false
    @Published private(set) var message:String?
    @Published private(set) var scanning = false
    @Published var shortcut = "⌃⌥A"
    private var changedAt = Date.distantPast
    var summary:String {
        guard let report else { return "Bluetooth" }
        if !report.powered { return "BT off" }
        if let device = report.preferred {
            if device.connected,let battery = device.battery { return "\(battery)%" }
            return device.airPods ? "AirPods" : "Audio"
        }
        return "Bluetooth"
    }
    func refresh() {
        guard let grant = gate.grant else { return }
        guard !scanning, !busy, Date().timeIntervalSince(changedAt) > 2 else { return }
        scanning = true
        Task {
            let current = await Task.detached(priority:.utility) { BluetoothReport.read() }.value
            if !busy, grant == gate.grant {
                report = current
                if current == nil { message = "Couldn’t read Bluetooth. Check Settings." }
                changedAt = Date()
            }
            scanning = false
        }
    }
    // The optional radio setter is not public. Resolve it at runtime and
    // confirm changes using System Information. Never toggle implicitly.
    nonisolated static var radioSetter:(@convention(c) (Int32) -> Void)? {
        guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern:-2),"IOBluetoothPreferenceSetControllerPowerState") else { return nil }
        return unsafeBitCast(symbol,to:(@convention(c) (Int32) -> Void).self)
    }
    func change(_ device:Headset? = nil) {
        guard gate.enabled, !busy, let report else { return }
        guard ![.denied,.restricted].contains(CBManager.authorization) else {
            message = "Allow Sightbar in Privacy & Security → Bluetooth."
            return
        }
        busy = true
        message = device.map { $0.connected ? "Disconnecting…" : "Connecting…" } ?? "Updating Bluetooth…"
        Task {
            let (current,success) = await Task.detached(priority:.userInitiated) { () -> (BluetoothReport?,Bool) in
                if let device {
                    guard report.powered, report.devices.contains(device),
                          let target = IOBluetoothDevice(addressString:device.id) else { return (BluetoothReport.read(),false) }
                    if device.connected { _ = target.closeConnection() }
                    else { _ = target.openConnection() }
                } else if let setter = Self.radioSetter { setter(report.powered ? 0 : 1) }
                else { return (BluetoothReport.read(),false) }
                var observed:BluetoothReport?
                for _ in 0..<7 {
                    try? await Task.sleep(for:.milliseconds(650))
                    observed = BluetoothReport.read()
                    if let device {
                        if let actual = observed?.devices.first(where:{ $0.id == device.id }), actual.connected != device.connected { return (observed,true) }
                    } else if let observed, observed.powered != report.powered { return (observed,true) }
                }
                return (observed,false)
            }.value
            self.report = current ?? report
            busy = false
            changedAt = Date()
            message = success ? nil : device == nil ? "Use Bluetooth Settings to change power." : "Change unconfirmed. Check range and Bluetooth access."
        }
    }
    func badge() -> AnyView { AnyView(BluetoothBadge(source:self)) }
    func panel(close:@escaping () -> Void) -> AnyView { AnyView(BluetoothPanel(source:self,close:close)) }
}

private struct BluetoothBadge: View {
    @ObservedObject var source:BluetoothWidget
    var body: some View {
        HStack(spacing:6) {
            Image(systemName:source.report?.preferred?.airPods == true ? "airpodspro" : "headphones")
                .foregroundStyle(source.report?.preferred?.connected == true ? Color.lime : Color.violet)
            Text(source.summary).lineLimit(1).minimumScaleFactor(0.85)
            Image(systemName:"chevron.down").font(.system(size:10,weight:.bold)).foregroundStyle(Color.dim)
        }.font(.system(size:13,weight:.bold,design:.rounded))
    }
}
private struct BluetoothPanel: View {
    @ObservedObject var source:BluetoothWidget
    let close: () -> Void
    @State private var confirm = false
    var body: some View {
        VStack(alignment:.leading,spacing:12) {
            WidgetTitle(title:"Bluetooth",symbol:"headphones",close:close)
            HStack {
                Text(source.report.map { $0.powered ? "Bluetooth on" : "Bluetooth off" } ?? "Checking Bluetooth…").foregroundStyle(Color.dim)
                Spacer()
                if let report = source.report, BluetoothWidget.radioSetter != nil {
                    Button(confirm ? "Confirm off" : report.powered ? "Turn off" : "Turn on") {
                        if report.powered && !confirm { confirm = true }
                        else { confirm = false; source.change() }
                    }.foregroundStyle(confirm ? Color.orange : Color.lime).disabled(source.busy)
                    if confirm { Button("Cancel") { confirm = false } }
                }
            }
            ScrollView {
                VStack(spacing:7) {
                    if let report = source.report, report.devices.isEmpty {
                        Text(report.powered ? "Pair a device in Bluetooth Settings." : "Turn Bluetooth on to see devices.").foregroundStyle(Color.dim).padding(.vertical)
                    }
                    ForEach(source.report?.devices ?? []) { device in
                        HStack(spacing:8) {
                            Image(systemName:device.airPods ? "airpodspro" : device.audio ? "headphones" : "dot.radiowaves.left.and.right")
                                .font(.system(size:18)).frame(width:24).foregroundStyle(device.connected ? Color.lime : Color.violet)
                            VStack(alignment:.leading,spacing:3) {
                                Text(device.name).fontWeight(.bold).lineLimit(1)
                                Text(device.detail).font(.system(size:10)).foregroundStyle(Color.dim).fixedSize(horizontal:false,vertical:true)
                            }
                            Spacer(minLength:0)
                            Button(device.connected ? "Disconnect" : "Connect") { confirm = false; source.change(device) }
                                .font(.system(size:11,weight:.bold)).foregroundStyle(device.connected ? Color.violet : Color.ink)
                                .padding(.horizontal,9).frame(height:27)
                                .background(device.connected ? .white.opacity(0.07) : Color.lime,in:Capsule())
                                .disabled(source.busy || source.report?.powered != true)
                        }.padding(10).background(.white.opacity(0.055),in:RoundedRectangle(cornerRadius:12))
                    }
                }
            }.frame(height:179)
            Text(confirm ? "Turning off Bluetooth disconnects all devices, including keyboards and mice." : source.message ?? "Open headphones quickly with " + source.shortcut)
                .font(.caption).foregroundStyle(confirm ? Color.orange : Color.dim).frame(height:30)
            Divider()
            HStack {
                Button { source.refresh() } label: { Label("Refresh",systemImage:"arrow.clockwise") }.disabled(source.busy || source.scanning)
                Spacer()
                Button("Bluetooth Settings") {
                    NSWorkspace.shared.open(URL(string:"x-apple.systempreferences:com.apple.BluetoothSettings")!)
                }
            }.foregroundStyle(Color.violet)
        }.widgetCard().task {
            while !Task.isCancelled {
                source.refresh()
                do { try await Task.sleep(for:.seconds(5)) } catch { return }
            }
        }
    }
}
