import CryptoKit
import UIKit
import Foundation
import CoreBluetooth
import ActivityKit

let names = ["01": "ACSM", "0D": "HKL", "10": "ZGM", "12": "DDE", "18": "EGS", "1C": "ICM", "29": "DSC", "30": "EPS", "35": "TBX",
             "40": "FEM", "43": "FLEL", "44": "FLER", "5E": "GWS", "60": "KOMBI", "61": "TCB", "63": "HU-H",
             "67": "CON", "72": "REM", "78": "IHKA"]

enum Link { case off, connecting, on }

final class OBD: NSObject, ObservableObject, CBCentralManagerDelegate, CBPeripheralDelegate {
    @Published var link = Link.off
    @Published var values = Values()
    @Published var found: [String] = []
    @Published var scanned = 0xFF      // ultima adresă verificată; cele de după rămân stinse
    @Published var progress: Double?
    @Published var faulty: [String] = []
    @Published var vin = ""
    @Published var log = ""
    @Published var backupProgress: Double?
    @Published var backupMessage = ""
    var backupCancel = false
    @Published var backupModule = ""
    @Published var codingBlocks: [String: [String]] = [:]
    @Published var clearResult = ""
    @Published var pumpLeft = 0          // secunde rămase cât merge pompa
    @Published var batteryAh: Int?
    @Published var batteryCharge: Int?
    @Published var batteryWear: Double?
    @Published var intervals: [String: String] = [:]   // scadențe service, după codul CBS
    private var measuring = false       // măsurarea turației (31 F055) este pornită
    @Published var pumpBusy = false
    @Published var pumpMessage = ""
    private var injectorsStop = false
    private var injectorsRunning = false
    private var stopRequested = false
    private var attempt = 0
    // testele țin starea aici, ca să continue când schimbi pagina
    @Published var injValues: [Double] = []
    @Published var injMessage = ""
    @Published var injBusy = false
    @Published var speedValues: [Double] = []
    @Published var speedMessage = ""
    @Published var speedBusy = false
    @Published var testLeft = 0
    @Published var canClear = false
    @Published var moduleCodes: [String: [String]] = [:]
    // erori pe ECU, pentru pagina ECU; lipsă din listă = necitit
    @Published var counts: [String: Int] = [:]

    private var central: CBCentralManager!
    private var device: CBPeripheral?
    private var writeChar: CBCharacteristic?
    private var buffer = ""
    private var pending: CheckedContinuation<String, Never>?
    private var sequence = 0
    private var locked = false
    private var started = false
    private var stopScan = false
    private var bmwMode = false
    private var activity: Activity<CarAttributes>?

    override init() {
        super.init()
        central = CBCentralManager(delegate: self, queue: .main)
        NotificationCenter.default.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in await self?.enterBackground() }
        }
    }

    // la ieșirea din aplicație oprim testele și pompa
    @MainActor private func enterBackground() async {
        stopInjectors()
        guard pumpBusy || pumpLeft > 0 else { return }
        let id = UIApplication.shared.beginBackgroundTask()
        await stopPump()
        UIApplication.shared.endBackgroundTask(id)
    }

    @MainActor func startInjectors() {
        guard !injBusy, !speedBusy else { return }
        injBusy = true; testLeft = 30
        Task { @MainActor in
            await liveInjectors { v, m in self.injValues = v; self.injMessage = m }
            injBusy = false
        }
    }

    @MainActor func startSpeeds() {
        guard !injBusy, !speedBusy else { return }
        speedBusy = true; testLeft = 60
        Task { @MainActor in
            await liveSpeeds { v, m in self.speedValues = v; self.speedMessage = m }
            speedBusy = false
        }
    }

    // MARK: conectare doar manuală
    func connect() {
        guard central.state == .poweredOn else { note("Pornește Bluetooth"); return }
        link = .connecting
        startActivity()
        central.scanForPeripherals(withServices: nil)
        attempt += 1
        let current = attempt
        DispatchQueue.main.asyncAfter(deadline: .now() + 15) {
            if self.attempt == current && self.link == .connecting {
                self.note("Conectare: adaptorul nu a răspuns în 15 s")
                self.disconnect()
            }
        }
    }

    func disconnect() {
        // întâi oprim pompa, apoi deconectăm
        if pumpBusy {
            stopRequested = true
            Task { @MainActor in
                while pumpBusy { try? await Task.sleep(for: .milliseconds(100)) }
                disconnect()
            }
            return
        }
        // întâi oprim măsurarea turației, apoi deconectăm
        if measuring {
            injectorsStop = true
            Task { @MainActor in
                while measuring { try? await Task.sleep(for: .milliseconds(100)) }
                disconnect()
            }
            return
        }
        central.stopScan()
        if let d = device { central.cancelPeripheralConnection(d) }
        reset()
    }

    private func reset() {
        if pumpLeft > 0 { pumpMessage = "Conexiune pierdută cu pompa pornită. IA CONTACTUL!" }
        pumpLeft = 0
        device = nil; writeChar = nil; started = false; link = .off
        values = Values(); progress = nil
        batteryAh = nil; batteryCharge = nil; batteryWear = nil; canClear = false
        // după deconectare nu rămâne nicio citire pe ecran (Jurnalul se păstrează)
        found = []; scanned = 0xFF; faulty = []; counts = [:]; moduleCodes = [:]; vin = ""; clearResult = ""
        intervals = [:]; injValues = []; injMessage = ""; speedValues = []; speedMessage = ""; testLeft = 0
        if pumpMessage == "Pompa oprită." { pumpMessage = "" }
        finish("")
        for a in Activity<CarAttributes>.activities {
            Task { await a.end(nil, dismissalPolicy: .immediate) }
        }
        activity = nil
    }

    private func startActivity() {
        do {
            activity = try Activity.request(attributes: CarAttributes(), content: .init(state: values, staleDate: nil))
        } catch { note("Live Activity: \(error.localizedDescription)") }
    }

    private func publish(_ change: (inout Values) -> Void) {
        guard device != nil else { return }
        var v = values
        change(&v)
        guard v != values else { return }
        values = v
        if let a = activity { Task { await a.update(.init(state: v, staleDate: nil)) } }
    }

    // MARK: Bluetooth
    func centralManagerDidUpdateState(_ c: CBCentralManager) {
        if c.state != .poweredOn { reset() }
    }
    func centralManager(_ c: CBCentralManager, didDiscover p: CBPeripheral, advertisementData: [String: Any], rssi: NSNumber) {
        let name = ((advertisementData[CBAdvertisementDataLocalNameKey] as? String) ?? p.name ?? "").lowercased()
        guard link == .connecting, device == nil, name.contains("vlinker") || name.contains("vgate") else { return }
        device = p; p.delegate = self
        c.stopScan(); c.connect(p)
    }
    func centralManager(_ c: CBCentralManager, didConnect p: CBPeripheral) { p.discoverServices(nil) }
    func centralManager(_ c: CBCentralManager, didFailToConnect p: CBPeripheral, error: Error?) { reset() }
    func centralManager(_ c: CBCentralManager, didDisconnectPeripheral p: CBPeripheral, error: Error?) {
        if p === device { reset() }
    }
    func peripheral(_ p: CBPeripheral, didDiscoverServices error: Error?) {
        for s in p.services ?? [] where !s.uuid.uuidString.hasPrefix("18") { p.discoverCharacteristics(nil, for: s) }
    }
    func peripheral(_ p: CBPeripheral, didDiscoverCharacteristicsFor s: CBService, error: Error?) {
        let preferred = ["FFF0", "FFE0", "BEEF"].contains { s.uuid.uuidString.contains($0) }
        for ch in s.characteristics ?? [] {
            if ch.properties.contains(.notify) || ch.properties.contains(.indicate) { p.setNotifyValue(true, for: ch) }
            if ch.properties.contains(.write) || ch.properties.contains(.writeWithoutResponse) {
                if writeChar == nil || preferred { writeChar = ch }
            }
        }
        if writeChar != nil && !started {
            started = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { Task { await self.run() } }
        }
    }
    func peripheral(_ p: CBPeripheral, didUpdateValueFor ch: CBCharacteristic, error: Error?) {
        guard let data = ch.value else { return }
        buffer += String(decoding: data, as: UTF8.self)
        if buffer.contains(">") { finish(buffer) }
    }

    // MARK: comenzi
    private let stamp: DateFormatter = {
        let f = DateFormatter(); f.dateFormat = "dd.MM.yyyy HH:mm:ss"; return f
    }()
    private func note(_ text: String) { log = String((log + stamp.string(from: Date()) + "  " + text + "\n").suffix(300000)) }

    private func finish(_ text: String) {
        let waiting = pending
        pending = nil; buffer = ""
        waiting?.resume(returning: text)
    }

    @MainActor @discardableResult
    private func send(_ command: String, wait: Double = 4) async -> String {
        guard let d = device, let ch = writeChar else { return "" }
        sequence += 1
        let number = sequence
        let reply: String = await withCheckedContinuation { c in
            buffer = ""; pending = c
            let type: CBCharacteristicWriteType = ch.properties.contains(.writeWithoutResponse) ? .withoutResponse : .withResponse
            d.writeValue(Data((command + "\r").utf8), for: ch, type: type)
            DispatchQueue.main.asyncAfter(deadline: .now() + wait) {
                if self.sequence == number { self.finish(self.buffer) }
            }
        }
        let clean = reply.replacingOccurrences(of: ">", with: "").replacingOccurrences(of: "\r", with: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return clean
    }

    @MainActor private func lock() async {
        while locked { try? await Task.sleep(for: .milliseconds(50)) }
        locked = true
    }

    @MainActor private func mode(bmw: Bool) async {
        if bmw == bmwMode { return }
        bmwMode = bmw
        for c in bmw ? ["ATSH6F1", "ATCAF1"] : ["ATSH7DF", "ATAR", "ATCAF1"] { await send(c) }
    }

    private func word(after marker: String, in text: String, count: Int) -> Int? {
        guard let r = text.range(of: marker) else { return nil }
        let hex = text[r.upperBound...].prefix(count)
        return hex.count == count ? Int(hex, radix: 16) : nil
    }

    @MainActor private func run() async {
        await lock()
        let hello = await send("ATZ")
        for c in ["ATE0", "ATL0", "ATS0", "ATH1", "ATSP6", "ATCAF1", "ATSH7DF", "ATST64"] { await send(c) }
        bmwMode = false
        locked = false
        guard device != nil else { return }
        if !hello.contains("ELM") {
            note("Conectare: adaptorul nu s-a identificat ← \(hello)")
            disconnect(); return
        }
        link = .on
        let session = device
        var round = 0
        while device != nil && device === session {
            await lock()
            // fără cereri OBD (7DF): cât le primesc, DDE și EGS par să ignore cererile BMW
            var engine = await readEngine()
            if engine == nil && round % 10 == 0 {
                await defineEngine()
                engine = await readEngine()
            }
            if engine == nil && round % 20 == 0 { note("motor: temperaturile nu răspund") }
            let volts = await send("ATRV")
            publish {
                $0.coolant = engine.map { Int($0.water.rounded()) }
                $0.oil = engine.map { Int($0.oil.rounded()) }
                $0.battery = Double(volts.replacingOccurrences(of: "V", with: ""))
            }
            if round % 4 == 0 {
                let t = await readTrans()
                publish { $0.trans = t }
            }
            if round % 20 == 0, let liters = await readFuel() {
                publish { $0.fuel = liters }
            }
            locked = false
            round += 1
            try? await Task.sleep(for: .milliseconds(500))
        }
    }

    // același format care merge la erori și VIN
    @MainActor private func readTrans() async -> Int? {
        let reply = await long("18", "22DA12")
        guard let data = assemble(reply, "18") else { return nil }
        return word(after: "62DA12", in: data, count: 4).map { $0 - 48 }
    }

    // KOMBI (komb01, TANKINHALT): dreapta, stânga, sumă, valoare amortizată, fiecare litri x 128
    @MainActor private func readFuel() async -> Int? {
        let reply = await long("60", "22D11F")
        guard let data = assemble(reply, "60"), data.hasPrefix("62D11F"), data.count >= 22 else {
            note("carburant: răspuns neclar \(reply)")
            return nil
        }
        let hex = Array(data.dropFirst(6))
        let v = [0, 4, 8, 12].compactMap { Int(String(hex[$0..<$0 + 4]), radix: 16) }.map { Double($0) / 128 }
        guard v.count == 4 else { return nil }
        return Int(v[3].rounded())
    }

    // DDE (d70bx7a0): valorile se grupează într-un identificator temporar (2C), apoi se citesc cu 22.
    // Nu se salvează nimic în mașină.
    @MainActor private func defineEngine() async {
        _ = await long("12", "2C03F303")
        for c in ["ATSH6F1", "ATCAF0", "ATCRA612"] { await send(c) }
        if await send("1210102C01F30342").contains("612F130") {
            await send("1221BF01024B6001")
            await send("122202461B010200")
        }
        for c in ["ATCAF1", "ATAR", "ATSH7DF"] { await send(c) }
    }

    @MainActor private func readEngine() async -> (oil: Double, sump: Double, water: Double)? {
        let reply = await long("12", "22F303")
        guard let data = assemble(reply, "12"), data.hasPrefix("62F303"), data.count >= 18 else { return nil }
        let hex = Array(data.dropFirst(6))
        let t = [0, 4, 8].compactMap { Int(String(hex[$0..<$0 + 4]), radix: 16) }.map { Double($0) * 0.01 - 100 }
        // uleiul vine din 42BF: brut × 0,1
        return t.count == 3 ? ((t[0] + 100) * 10, t[1], t[2]) : nil
    }

    // test injectoare (d70bx7a0, 5591–5596, ordinea cilindrilor): corecția pe cilindru, mg/cursă. Doar citire.
    // Citire continuă până la Oprește. Folosește identificatorul F303 ca temperaturile, deci ține lock-ul
    // cât citește (temperaturile stau pe loc) și le redefinește la final.
    func stopInjectors() { injectorsStop = true }

    @MainActor func liveInjectors(update: ([Double], String) -> Void) async {
        // cererea are 28 de octeți: primul cadru + 4 cadre de continuare
        await liveCylinders("injectoare", ["12101C2C01F30355", "1221910102559201", "1222025593010255", "1223940102559501", "12240255960102"],
                            count: 6, factor: 0.003052, offset: -100, update: update)
    }

    // turația pe cilindru de la regulatorul de mers lin (d70bx7a0, 556A–556D, ordinea de aprindere), rpm. Doar citire.
    @MainActor func liveSpeeds(update: ([Double], String) -> Void) async {
        // cererea are 20 de octeți: primul cadru + 3 cadre de continuare
        await liveCylinders("turație", ["1210142C01F30355", "12216A0102556B01", "122202556C010255", "12236D0102"],
                            count: 4, factor: 0.091554, offset: 0, measure: true, update: update)
    }

    @MainActor private func liveCylinders(_ label: String, _ frames: [String], count: Int, factor: Double, offset: Double,
                                          measure: Bool = false, update: ([Double], String) -> Void) async {
        guard link == .on else { update([], "Conectează-te mai întâi"); return }
        guard !injectorsRunning else { return }
        guard !pumpBusy else { update([], "Oprește întâi pompa."); return }
        injectorsRunning = true; injectorsStop = false
        defer { injectorsRunning = false }
        await lock()
        let session = device
        // turație: pornim măsurarea neuniformității cu regulatorul de ralanti oprit (START_SYSTEMCHECK_ZYL, LLR_AUS = 01; de confirmat pe mașină)
        var warning = ""
        if measure {
            measuring = true
            UIApplication.shared.isIdleTimerDisabled = true
            var reply = await long("12", "3101F05501")
            if reply.contains("7F317F") || reply.contains("7F317E") {
                _ = await long("12", "1003")
                reply = await long("12", "3101F05501")
            }
            if !reply.contains("7101F055") {
                note("măsurare pornire ← \(reply)")
                warning = "Pornirea măsurării nu a fost confirmată. Trimite Jurnalul." }
        }
        var last: [Double] = []
        _ = await long("12", "2C03F303")
        for c in ["ATSH6F1", "ATCAF0", "ATCRA612"] { await send(c) }
        var defined = false
        if await send(frames[0]).contains("612F130") {
            for f in frames.dropFirst().dropLast() { await send(f) }
            defined = await send(frames[frames.count - 1]).contains("6C01F303")
        }
        for c in ["ATCAF1", "ATAR", "ATSH7DF"] { await send(c) }
        if !defined { note("\(label): definire eșuată") }

        if defined {
            // adresarea se setează o singură dată, ca citirile să vină repede
            let address = ["ATSH6F1", "ATCEA12", "ATCRA612", "ATFCSH6F1", "ATFCSD12300000", "ATFCSM1"]
            for c in address { await send(c) }
            var failures = 0
            let end = Date().addingTimeInterval(measure ? 60 : 30)   // testul se oprește singur
            while !injectorsStop && device != nil && device === session && failures < 5 && Date() < end {
                testLeft = max(0, Int(end.timeIntervalSinceNow.rounded()))
                let reply = await send("22F303", wait: 8)
                if let data = assemble(reply, "12"), data.hasPrefix("62F303"), data.count >= 6 + count * 4 {
                    failures = 0
                    let hex = Array(data.dropFirst(6))
                    let words = (0..<4).map { String(hex[$0 * 4..<$0 * 4 + 4]) }
                    if words.contains("7FFF") {
                        update([], "Indisponibil: motorul nu oferă valorile acum (7FFF).")
                    } else {
                        last = words.compactMap { Int($0, radix: 16) }.map { Double($0) * factor + offset }
                        if link == .on { update(last, warning) }
                    }
                } else {
                    failures += 1
                }
                try? await Task.sleep(for: .milliseconds(100))
            }
            for c in ["ATFCSM0", "ATCEA", "ATAR", "ATSH7DF"] { await send(c) }
            if failures >= 5 {
                note("\(label): fără valori")
                update([], "Nu am primit valorile. Trimite Jurnalul.")
            } else if measure && !injectorsStop && Date() >= end {
                update(last, warning.isEmpty ? "Măsurare încheiată (60 s)." : warning)
            }
        } else {
            update([], "Nu am primit valorile. Trimite Jurnalul.")
        }
        if measure {
            var reply = ""
            for _ in 0..<3 where device != nil && !reply.contains("7102F055") {
                reply = await long("12", "3102F055")
                if !reply.contains("7102F055") { note("măsurare oprire ← \(reply)") }
            }
            if !reply.contains("7102F055") { update(last, "Oprirea măsurării nu a fost confirmată. Ia contactul.") }
            measuring = false
            UIApplication.shared.isIdleTimerDisabled = false
        }
        await defineEngine()
        locked = false
    }

    // timpii de umplere rapidă A–E (gkeb23tu, ADAPTIONSWERTE_KSF 4140), ms. Doar citire.
    @MainActor func clutches() async -> (values: [Int], message: String) {
        guard link == .on else { return ([], "Conectează-te mai întâi") }
        await lock()
        let reply = await long("18", "224140")
        locked = false
        guard let data = assemble(reply, "18"), data.hasPrefix("624140"), data.count >= 26 else {
            return ([], "Nu am primit valorile. Trimite Jurnalul.")
        }
        let hex = Array(data.dropFirst(6))
        let list = [0, 4, 8, 12, 16].compactMap { UInt16(String(hex[$0..<$0 + 4]), radix: 16) }.map { Int(Int16(bitPattern: $0)) }
        return list.count == 5 ? (list, "") : ([], "Răspuns neclar. Trimite Jurnalul.")
    }

    // presiuni de umplere A–E (gkeb23tu, ADAPTIONSWERTE_KPF 413A), mbar. Doar citire.
    @MainActor func pressures() async -> [Int] {
        guard link == .on else { return [] }
        await lock()
        let reply = await long("18", "22413A")
        locked = false
        guard let data = assemble(reply, "18"), data.hasPrefix("62413A"), data.count >= 26 else { return [] }
        let hex = Array(data.dropFirst(6))
        return [0, 4, 8, 12, 16].compactMap { UInt16(String(hex[$0..<$0 + 4]), radix: 16) }.map { Int(Int16(bitPattern: $0)) }
    }

    // ȘTERGE adaptările cutiei (ADAPTIONSWERTE_LOESCHEN 2E 4150 00)
    @MainActor func resetAdaptations() async -> String {
        guard link == .on else { return "Conectează-te mai întâi" }
        await lock()
        var reply = await long("18", "2E415000")
        if reply.contains("7F2E7F") {
            _ = await long("18", "1003")
            reply = await long("18", "2E415000")
        }
        locked = false
        note("resetare adaptări ← \(reply)")
        return reply.contains("6E4150") ? "Adaptările au fost resetate." : "Resetare neconfirmată. Trimite Jurnalul."
    }

    // înregistrare baterie nouă (d70bx7a0, 31 01 F030 00 10 00): 7 octeți, deci două cadre
    @MainActor func registerBattery() async -> String {
        guard link == .on else { return "Conectează-te mai întâi" }
        await lock()
        await mode(bmw: false)
        for c in ["ATSH6F1", "ATCAF0", "ATCRA612"] { await send(c) }
        var reply = ""
        if await send("1210073101F03000").contains("612F130") {
            reply = await send("12211000", wait: 8)
        }
        for c in ["ATCAF1", "ATAR", "ATSH7DF"] { await send(c) }
        locked = false
        note("baterie nouă ← \(reply)")
        return reply.contains("7101F030") ? "Bateria a fost înregistrată." : "Înregistrare neconfirmată. Trimite Jurnalul."
    }

    // intervale service (CBS_DATEN_LESEN 22 1001): doar citire. Bordul răspunde cu blocuri de 12 octeți:
    // cod, rest km x 10 (8000 = fără), ..., octetul 8 = luna (4 biți), octetul 9 = anul (6 biți)
    @MainActor func serviceData() async -> String {
        guard link == .on else { return "Conectează-te mai întâi" }
        await lock()
        intervals = [:]
        let reply = await long("60", "221001")
        note("service 1001 60 ← \(reply)")
        var replies = [("60", reply)]
        // plăcuțele vin de la DSC, uleiul de la DDE
        for a in ["29", "12"] {
            let other = await long(a, "221001")
            note("service 1001 \(a) ← \(other)")
            replies.append((a, other))
        }
        locked = false
        guard link == .on else { return "" }
        var answered = 0
        for (a, raw) in replies {
            guard let data = assemble(raw, a), data.hasPrefix("621001") else { continue }
            answered += 1
            let hex = Array(data.dropFirst(6))
            for start in stride(from: 0, to: hex.count - 23, by: 24) {
                let byte = { (n: Int) in Int(String(hex[(start + n * 2)..<(start + n * 2 + 2)]), radix: 16) ?? 255 }
                let month = byte(7) & 0x0F, year = byte(8) & 0x3F, km = byte(1) * 256 + byte(2)
                var parts: [String] = []
                if (1...12).contains(month) && year != 0x3F { parts.append(String(format: "%02d/%d", month, 2000 + year)) }
                if km < 0x8000 { parts.append("\(km * 10) km") }
                if !parts.isEmpty { intervals[String(format: "%02X", byte(0))] = parts.joined(separator: " / ") }
            }
        }
        return answered == 3 ? "" : "Unele module nu au răspuns. Trimite Jurnalul."
    }

    // resetare individuală CBS (komb25/d70bx7a0, CBS_RESET = 2E 1001 + 12 octeți).
    // Ordinea octeților e dedusă din șablonul din .prg. simulate = doar scrie în Jurnal.
    @MainActor func resetService(_ code: String, _ date: Date, simulate: Bool) async -> String {
        guard let id = UInt8(code, radix: 16) else { return "Cod necunoscut" }
        // plăcuțele: DSC, uleiul: DDE, restul: bord
        let a = id == 0x02 || id == 0x06 ? "29" : id == 0x01 ? "12" : "60"
        // lună/an doar pentru lichid de frână și inspecție; altfel 0F 3F = neschimbat
        var month: UInt8 = 0x0F, year: UInt8 = 0x3F
        if id == 0x03 || id == 0x20 {
            let c = Calendar(identifier: .gregorian).dateComponents([.year, .month], from: date)
            month = UInt8(c.month ?? 15); year = UInt8((c.year ?? 2063) - 2000)
        }
        let data: [UInt8] = [0x2E, 0x10, 0x01, 0x01, id, 0x64, 0x1F, 0x80, 0x00, 0x0F, 0xFF, month, year, 0xFF, 0x00]
        func hex(_ b: [UInt8]) -> String { b.map { String(format: "%02X", $0) }.joined() }
        let ecu = UInt8(a, radix: 16)!
        let frames = [hex([ecu, 0x10, 0x0F] + data[0..<5]),
                      hex([ecu, 0x21] + data[5..<11]),
                      hex([ecu, 0x22] + data[11..<15] + [0, 0])]
        if simulate {
            note("PROBĂ CBS \(code), nu s-a trimis nimic:\n\(hex(data))\n" + frames.joined(separator: "\n"))
            return "Probă: comanda e în Jurnal. Nu s-a trimis nimic."
        }
        guard link == .on else { return "Conectează-te mai întâi" }
        await lock()
        let session = await long(a, "1003")
        await mode(bmw: false)
        for c in ["ATSH6F1", "ATCAF0", "ATCRA6" + a] { await send(c) }
        var reply = ""
        if await send(frames[0]).contains("6\(a)F13000") {
            await send(frames[1])
            reply = await send(frames[2], wait: 8)
        }
        for c in ["ATCAF1", "ATAR", "ATSH7DF"] { await send(c) }
        locked = false
        note("reset CBS \(code) la \(a): 1003 ← \(session); \(hex(data)) ← \(reply)")
        return reply.contains("6E1001") ? "Resetare acceptată. Apasă Start ca să verifici."
            : "Resetare neconfirmată. Trimite Jurnalul."
    }

    // date senzor baterie (22 402B): deocamdată doar în Jurnal
    @MainActor func batteryData() async -> String {
        guard link == .on else { return "Conectează-te mai întâi" }
        await lock()
        // doar citire: 402B măsurători IBS, 4022 înlocuiri, 4023 capacitate/sănătate/încărcare, 403B încărcare
        batteryAh = nil; batteryCharge = nil; batteryWear = nil
        for did in ["402B", "4022", "4023", "403B", "404E"] {
            let reply = await long("12", "22" + did)
            guard link == .on else { break }
            // 404E: octeții 35–36 = indexul de uzură, x 100/32768
            if did == "404E", let data = assemble(reply, "12"), data.hasPrefix("62404E"), data.count >= 78,
               let raw = Int(String(Array(data)[74..<78]), radix: 16) {
                batteryWear = Double(raw) * 100 / 32768
            }
            // 4023: primul octet = capacitate (Ah), al treilea = încărcare (%)
            if did == "4023", let data = assemble(reply, "12"), data.hasPrefix("624023"), data.count >= 12 {
                let hex = Array(data)
                let ah = Int(String(hex[6..<8]), radix: 16) ?? 255
                let soc = Int(String(hex[10..<12]), radix: 16) ?? 255
                batteryAh = ah < 255 ? ah : nil
                batteryCharge = soc <= 100 ? soc : nil
            }
        }
        locked = false
        return batteryCharge == nil ? "Nu am primit procentul. Trimite Jurnalul." : ""
    }

    // test fără pornire: doar Oprește, apoi o citire. Fără cereri 7DF (DDE pare să ignore apoi cererile BMW).
    // pornire (2E 5FFF 07 1388), oprită de aplicație după durata cerută. Fără cereri 7DF.
    @MainActor func pumpStart(seconds: Int) async {
        guard link == .on, !pumpBusy, pumpLeft == 0 else { return }
        guard !injectorsRunning, progress == nil else { pumpMessage = "Oprește întâi testul sau scanarea."; return }
        guard let fuel = values.fuel, fuel >= 15 else {
            pumpMessage = "Pornire blocată: sunt necesari cel puțin 15 L în rezervor."
            return
        }
        pumpBusy = true; stopRequested = false
        await lock()
        let reply = await long("12", "2E5FFF071388")
        locked = false
        if !reply.contains("6E5FFF") { note("pompă pornire ← \(reply)") }
        let started = reply.contains("6E5FFF")
        if started {
            pumpMessage = "Pompa merge."
            pumpLeft = seconds
            UIApplication.shared.isIdleTimerDisabled = true   // ecranul rămâne aprins
            while pumpLeft > 0 && !stopRequested {
                try? await Task.sleep(for: .seconds(1))
                if pumpLeft > 0 { pumpLeft -= 1 }
            }
        }
        await stopPump()
        pumpBusy = false
        pumpMessage = (started ? "" : "Pornire neconfirmată. ") + pumpMessage
    }

    @MainActor func stopPump() async {
        stopRequested = true; injectorsStop = true; stopScan = true
        await lock()
        var reply = ""
        for _ in 0..<3 where !reply.contains("6E5FFF") {
            reply = await long("12", "2E5FFF000000")
            if !reply.contains("6E5FFF") { note("pompă oprire ← \(reply)") }
        }
        locked = false
        pumpLeft = 0
        UIApplication.shared.isIdleTimerDisabled = false
        pumpMessage = reply.contains("6E5FFF") ? "Pompa oprită." : "Oprire neconfirmată. IA CONTACTUL!"
    }

    // lanț distribuție (d70bx7a0, STATUS_WINKELVERSATZDIAGNOSE 31 03 F0FD): doar citire.
    // Răspuns 7103F0FD + punct zero (2 octeți) + decalaj arbore cu came (2 octeți), x 0,02197 °; poziții neconfirmate.
    @MainActor func chainOffset() async -> (value: Double?, message: String) {
        guard link == .on else { return (nil, "Conectează-te mai întâi") }
        await lock()
        let reply = await long("12", "3103F0FD")
        locked = false
        guard let data = assemble(reply, "12"), data.hasPrefix("7103F0FD"), data.count >= 16,
              let zero = UInt16(data.dropFirst(8).prefix(4), radix: 16),
              let cam = UInt16(data.dropFirst(12).prefix(4), radix: 16)
        else { return (nil, "Motorul nu a dat valoarea. Trimite Jurnalul.") }
        let k = 0.02197265625
        let zeroDeg = Double(Int16(bitPattern: zero)) * k
        let camDeg = Double(Int16(bitPattern: cam)) * k
        // cu motorul oprit, valoarea arborelui cu came vine 0 și rezultatul iese greșit (2,29 în loc de 2,0)
        guard cam != 0 else { return (nil, "Pornește motorul și citește din nou.") }
        // ca în ISTA: punct zero − came (2,29 − 0,26 = 2,03; ISTA arată 2,0)
        let value = zeroDeg - camDeg
        return (value, "")
    }

    // istoric service în unitatea media (63): 3101A081 + intrare. simulate = doar scrie în Jurnal.
    @MainActor func writeHistory(_ entry: [UInt8], simulate: Bool) async -> (ok: Bool, message: String) {
        let data: [UInt8] = [0x31, 0x01, 0xA0, 0x81] + entry
        func hex(_ b: [UInt8]) -> String { b.map { String(format: "%02X", $0) }.joined() }
        var frames = [hex([0x63, 0x10, UInt8(data.count)] + data.prefix(5))]
        var i = 5, n = 1
        while i < data.count {
            var f: [UInt8] = [0x63, UInt8(0x20 + n % 16)] + data[i..<min(i + 6, data.count)]
            while f.count < 8 { f.append(0) }
            frames.append(hex(f)); i += 6; n += 1
        }
        if simulate {
            note("PROBĂ, nu s-a trimis nimic:\n\(hex(data))\n" + frames.joined(separator: "\n"))
            return (false, "Probă: comanda e în Jurnal. Nu s-a trimis nimic.")
        }
        guard link == .on else { return (false, "Conectează-te mai întâi") }
        await lock()
        await mode(bmw: false)
        for c in ["ATSH6F1", "ATCAF0", "ATCRA663"] { await send(c) }
        var reply = ""
        // continuăm doar dacă unitatea cere toate cadrele, fără pauze de grup
        let ready = await send(frames[0]).contains("663F13000")
        if ready {
            for f in frames[1..<(frames.count - 1)] { await send(f) }
            await send("ATSTFF")
            reply = await send(frames[frames.count - 1], wait: 8)
            await send("ATST64")
        }
        for c in ["ATCAF1", "ATAR", "ATSH7DF"] { await send(c) }
        locked = false
        if !reply.contains("7101A08100") { note("istoric service ← \(reply)") }
        if !ready { return (false, "Unitatea nu a acceptat începutul comenzii. Trimite Jurnalul.") }
        if reply.contains("7101A08100") { return (true, "Intrarea a fost acceptată.") }
        return (false, "Fără confirmare. Verifică în iDrive și trimite Jurnalul înainte să reîncerci.")
    }

    // restart unitate media (ECUReset 11 01), doar la cererea utilizatorului
    @MainActor func restartHU() async -> String {
        guard link == .on else { return "Conectează-te mai întâi" }
        await lock()
        let reply = await long("63", "1101")
        locked = false
        return reply.contains("5101") ? "Unitatea media repornește" : "Restart neconfirmat:\n\(reply)"
    }

    // MARK: module și erori (doar citire)
    func cancelScan() { stopScan = true }

    @MainActor func scan() async {
        guard link == .on, progress == nil, !pumpBusy else { return }
        progress = 0; stopScan = false; canClear = false
        await lock()
        let session = device
        var alive: Bool { !stopScan && device != nil && device === session }
        found = []; faulty = []; counts = [:]; moduleCodes = [:]; vin = ""; scanned = 0
        await readVIN()
        await mode(bmw: true)
        await send("ATST20")
        for n in 1...0xEF {
            if !alive { break }
            let a = String(format: "%02X", n)
            await send("ATCEA\(a)")
            await send("ATCRA6\(a)")
            // 86 este bordul (același număr de serie ca 60), nu se mai afișează
            if await send("3E00").contains("6\(a)F1") && a != "86" {
                await send("ATCEA")
                await send("ATST64")
                let c = codes(await readFaults(a), a)
                if device == nil || device !== session { break }
                if let c {
                    counts[a] = c.count; moduleCodes[a] = c
                    if !c.isEmpty { faulty.append(a) }
                }
                found.append(a)
                await mode(bmw: true)
                await send("ATST20")
            }
            if device == nil || device !== session { break }
            scanned = n
            progress = Double(n) / Double(0xEF)
        }
        await send("ATCEA")
        await send("ATST64")
        canClear = alive && !faulty.isEmpty
        progress = nil
        locked = false
    }

    // citire codare (22 3000...3FFF + F101) și backup; nu scrie nimic în mașină
    // "original" nu se mai suprascrie, "ultimul" se suprascrie la fiecare citire completă
    @MainActor func backupCoding(_ a: String, name: String, full: Bool = false) async {
        guard backupProgress == nil else { return }
        backupModule = a; codingBlocks[a] = nil
        guard link == .on else { backupMessage = "Conectează-te mai întâi"; return }
        backupProgress = 0; backupMessage = ""; backupCancel = false
        await lock()
        UIApplication.shared.isIdleTimerDisabled = true   // ecranul rămâne aprins
        defer {
            locked = false; backupProgress = nil
            UIApplication.shared.isIdleTimerDisabled = false
        }
        if vin.count != 17 { await readVIN() }
        guard vin.count == 17 else { backupMessage = "VIN necitit, backup anulat"; return }
        let volts = Double((await send("ATRV")).filter { "0123456789.".contains($0) }) ?? 0
        guard volts >= 12.0 else { backupMessage = "Tensiune \(volts) V: pune redresorul. Minim 12.0 V."; return }

        // FA (împachetat, brut) din gateway; lipsa lui nu oprește backup-ul codării
        let fa = assemble(await long("10", "223F06"), "10").flatMap { $0.hasPrefix("623F06") ? $0 : nil }

        await mode(bmw: false)
        for c in ["ATSH6F1", "ATCEA\(a)", "ATCRA6\(a)", "ATFCSH6F1", "ATFCSD\(a)300000", "ATFCSM1"] { await send(c) }
        var failed = ""
        var lines: [String] = []

        // nil = fără răspuns valid; "" = blocul nu există
        var timeout = ""
        func read(_ id: String) async -> String? {
            for attempt in 0..<3 {
                // așteptare scurtă; la reîncercare, cea normală
                let st = attempt == 0 ? "ATST20" : "ATST64"
                if st != timeout { await send(st); timeout = st }
                let data = assemble(await send("22" + id, wait: 8), a)
                if let data, data.hasPrefix("62" + id) { return String(data.dropFirst(6)) }
                if data == "7F2231" { return "" }
            }
            return nil
        }

        note("===== CODARE \(name) (\(a)) - START =====")
        let identity = await read("F101") ?? ""
        if !identity.isEmpty { note("\(name) (\(a)) F101=\(identity)") }
        if identity.isEmpty { failed = "F101 necitit" }
        // recitire rapidă: doar blocurile din ultima salvare, dacă modulul e același (F101)
        let saved = (try? String(contentsOf: backupFile(a, "ultimul"), encoding: .utf8))?
            .split(separator: "\n").map(String.init) ?? []
        let known = !full && saved.contains("F101=" + identity)
            ? saved.compactMap { Int($0.prefix { $0 != "=" }, radix: 16) }.filter { (0x3000...0x3FFF).contains($0) } : []
        let dids = known.isEmpty ? Array(0x3000...0x3FFF) : known
        for (index, did) in dids.enumerated() where failed.isEmpty {
            if backupCancel || link != .on { failed = "oprit"; break }
            let id = String(format: "%04X", did)
            guard let first = await read(id) else { failed = "\(id) fără răspuns"; break }
            if first.isEmpty && !known.isEmpty { failed = "\(id) lipsește, fă scanarea completă"; break }
            if !first.isEmpty {
                // fiecare bloc se citește de două ori
                guard await read(id) == first else { failed = "\(id) diferă la recitire"; break }
                lines.append(id + "=" + first)
                note("\(name) (\(a)) \(id)=\(first)")
            }
            backupProgress = Double(index) / Double(dids.count)
        }
        if failed.isEmpty, await read("F101") != identity { failed = "F101 s-a schimbat" }
        for c in ["ATST64", "ATFCSM0", "ATCEA", "ATAR", "ATSH7DF"] { await send(c) }

        if failed.isEmpty && lines.isEmpty { failed = "niciun bloc de codare găsit" }
        codingBlocks[a] = lines
        note("===== CODARE \(name) (\(a)) - SFÂRȘIT: \(lines.count) blocuri\(failed.isEmpty ? "" : ", incomplet: " + failed) =====")
        if !failed.isEmpty {
            backupMessage = "Backup incomplet, nu s-a salvat nimic (\(failed))"
            return
        }
        do {
            try FileManager.default.createDirectory(at: backupFolder(), withIntermediateDirectories: true)
            try save((["VIN=" + vin, "ECU=" + a, "F101=" + identity] + lines).joined(separator: "\n"), a)
            if let fa { try save("VIN=\(vin)\n\(fa)", "FA") }
            backupMessage = "Salvat și verificat: \(lines.count) blocuri" + (fa == nil ? ". FA necitit!" : ", plus FA")
        } catch { backupMessage = "Eroare la salvare: \(error.localizedDescription)" }
    }

    private func save(_ text: String, _ name: String) throws {
        let data = Data(text.utf8)
        let hash = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        var files = [backupFile(name, "ultimul")]
        let first = backupFile(name, "original")
        if !FileManager.default.fileExists(atPath: first.path) { files.append(first) }
        for file in files {
            try data.write(to: file, options: .atomic)
            try Data(hash.utf8).write(to: file.appendingPathExtension("sha256"), options: .atomic)
            // recitim de pe disc ca să fim siguri că s-a salvat întreg
            guard try Data(contentsOf: file) == data else { throw CocoaError(.fileWriteUnknown) }
        }
    }

    private func backupFolder() -> URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("Backup/" + vin)
    }

    func backupFile(_ a: String, _ kind: String) -> URL { backupFolder().appendingPathComponent("\(a)-\(kind).txt") }

    // cerere cu răspuns lung (mai multe cadre)
    @MainActor private func long(_ a: String, _ payload: String) async -> String {
        await mode(bmw: false)
        for c in ["ATSH6F1", "ATCEA\(a)", "ATCRA6\(a)", "ATFCSH6F1", "ATFCSD\(a)300000", "ATFCSM1"] { await send(c) }
        let reply = await send(payload, wait: 8)
        // în Jurnal intră doar ce nu răspunde sau e refuzat (temperaturile au mesaj separat)
        if payload != "22F303" && (reply.isEmpty || reply.contains("NO DATA") || reply.contains("F1037F")) {
            note("eroare \(a) → \(payload) ← \(reply)")
        }
        for c in ["ATFCSM0", "ATCEA", "ATAR", "ATSH7DF"] { await send(c) }
        return reply
    }

    @MainActor private func readFaults(_ a: String) async -> String { await long(a, "19020C") }

    @MainActor private func readVIN() async {
        for a in ["10", "40"] {
            guard let data = assemble(await long(a, "22F190"), a), data.hasPrefix("62F190") else { continue }
            let hex = Array(data.dropFirst(6))
            let chars = stride(from: 0, to: hex.count - 1, by: 2).compactMap {
                UInt8(String(hex[$0...($0 + 1)]), radix: 16).map { Character(UnicodeScalar($0)) }
            }
            if chars.count == 17 && link == .on {
                vin = String(chars)
                return
            }
        }
        note("VIN: necitit (10 și 40)")
    }

    @MainActor func faults(_ a: String) async -> String {
        guard link == .on else { return "Conectează-te mai întâi" }
        await lock()
        let reply = await readFaults(a)
        locked = false
        guard let c = codes(reply, a) else { return "Răspuns neclar:\n" + (reply.isEmpty ? "(nimic)" : reply) }
        counts[a] = c.count; moduleCodes[a] = c
        faulty.removeAll { $0 == a && c.isEmpty }
        if !c.isEmpty && !faulty.contains(a) { faulty.append(a) }
        return c.isEmpty ? "Nicio eroare memorată" : c.joined(separator: "\n")
    }

    // șterge erorile unui singur modul (UDS 14 FFFFFF), doar la cererea utilizatorului
    @MainActor func clearFaults(_ a: String) async -> String {
        guard link == .on else { return "Conectează-te mai întâi" }
        await lock()
        let reply = await long(a, "14FFFFFF")
        locked = false
        if assemble(reply, a) != "54" { note("ștergere erori \(a) ← \(reply)") }
        guard assemble(reply, a) == "54" else { return "Ștergere neconfirmată:\n" + (reply.isEmpty ? "(nimic)" : reply) }
        try? await Task.sleep(for: .seconds(2))
        let result = await faults(a)
        if result == "Nicio eroare memorată" {
            faulty.removeAll { $0 == a }
        }
        return result
    }

    // șterge erorile din toate modulele cu erori, pe rând, apoi le recitește
    @MainActor func clearAll() async {
        guard link == .on, progress == nil, !faulty.isEmpty, !pumpBusy else { return }
        canClear = false
        progress = 0; stopScan = false; clearResult = ""
        await lock()
        let list = faulty
        for (i, a) in list.enumerated() {
            if stopScan || device == nil { break }
            let reply = await long(a, "14FFFFFF")
            if assemble(reply, a) != "54" { note("ștergere erori \(a) ← \(reply)") }
            if assemble(reply, a) == "54" {
                try? await Task.sleep(for: .seconds(2))
                if let c = codes(await readFaults(a), a) {
                    counts[a] = c.count; moduleCodes[a] = c
                    if c.isEmpty { faulty.removeAll { $0 == a } }
                }
            }
            progress = Double(i + 1) / Double(list.count)
        }
        clearResult = faulty.isEmpty ? "Toate erorile au fost șterse"
            : "Au rămas erori sau ștergeri neconfirmate: " + faulty.map { names[$0] ?? $0 }.joined(separator: ", ")
        progress = nil
        locked = false
    }

    // doar citire: nume sistem, index SGBD, furnizor
    @MainActor func identify(_ a: String) async -> String {
        guard link == .on else { return "Conectează-te mai întâi" }
        await lock()
        var out: [String] = []
        for did in ["F197", "F150", "F18A", "F18C"] {
            let reply = await long(a, "22" + did)
            if let data = assemble(reply, a), data.hasPrefix("62" + did) {
                let hex = Array(data.dropFirst(6))
                let text = String(stride(from: 0, to: hex.count - 1, by: 2).compactMap {
                    UInt8(String(hex[$0...($0 + 1)]), radix: 16)
                }.filter { $0 >= 32 && $0 < 127 }.map { Character(UnicodeScalar($0)) })
                out.append("\(did): \(String(hex))  \(text)")
            } else {
                out.append("\(did): \(reply.isEmpty ? "fără răspuns" : reply)")
            }
        }
        locked = false
        let result = out.joined(separator: "\n")
        return result
    }

    private func assemble(_ reply: String, _ a: String) -> String? {
        var data = "", length = 0
        for line in reply.split(separator: "\n") where line.hasPrefix("6\(a)F1") {
            let f = String(line.dropFirst(5))
            if f.hasPrefix("0") { length = Int(f.prefix(2), radix: 16) ?? 0; data = String(f.dropFirst(2)) }
            else if f.hasPrefix("1") { length = Int(f.dropFirst().prefix(3), radix: 16) ?? 0; data = String(f.dropFirst(4)) }
            else if f.hasPrefix("2") { data += f.dropFirst(2) }
        }
        return length > 0 && data.count >= length * 2 ? String(data.prefix(length * 2)) : nil
    }

    private func codes(_ reply: String, _ a: String) -> [String]? {
        guard let data = assemble(reply, a), data.hasPrefix("5902"), data.count >= 6 else { return nil }
        let body = Array(data.dropFirst(6))
        return stride(from: 0, to: body.count - 7, by: 8).map { String(body[$0..<$0 + 8]) }
    }
}
