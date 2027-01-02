import SwiftUI

private let files: [String: [String]] = [
    "01": ["ACSM_911_all", "ACSM_912_all", "ACSM_913_all"], "0D": ["HKFM_all"], "12": ["DME_all"], "18": ["EGS_all"],
    "1C": ["ICM_all"], "29": ["DSC_all"], "30": ["EPS_all"], "35": ["TBX_all"], "40": ["FEM_BODY_all"], "43": ["FLE_all"],
    "44": ["FLE_all"], "60": ["KOMBI_all"], "61": ["ATM_all"], "63": ["HU_all"], "67": ["ZBE_all"], "72": ["REM_all"], "78": ["IHKA_all"]
]

private let popular: [String: [String]] = [
    "40": ["TCM_MSA_MEMORY", "TCM_MSA_DEFAULT_OFF", "TCM_LOGIC_R_OFF_DOOR", "KOMFORT_SCHLIESSEN", "ASP_BEIKLAPPEN_BEI_KOMFORTSCHLIESSEN", "FH_TUERAUF_STOP_MAUT", "CLM_UNLOCK_AT_KL15_OFF", "BLINKZYKLEN_ANZAHL_TIPP", "NSW_AUS_BEI_FL", "WW_ENDPOSITION_KL15_AUS"],
    "60": ["BC_DIGITAL_V", "BC_V_KORREKTUR", "BMW_LOGO", "GPS_UHR", "SPA_SPORT_ENABLE", "CC_TEMPERATURWARNUNG"],
    "63": ["SPEEDLOCK_X_KMH_MAX", "SPEEDLOCK_X_KMH_MIN", "LEGAL_DISCLAIMER_TIME", "EFF_DYN_SPORT_CID", "RDC_SAFETY", "STARTUP_EMBLEM", "VOLUME_POPUP_DISPLAY", "INBAND_RINGING"],
    "72": ["ESS_AKTIVIERBARER_AUSGANG", "ESS_AKTIVIERUNG_GESCHW", "V_SCHWELLE_1", "MAPPING_TAGFAHRL_H_L_OUTPUT"],
    "0D": ["SCH_FBD", "SCH_TOEHKI", "TASTER_FBD"],
    "78": ["MEMORY_UMLUFT", "OFF_MEMORY", "AC_ON_WITH_AUTO"]
]

private let esysBlue = Color(red: 0.10, green: 0.23, blue: 0.42)

private extension View {
    func esys(_ title: String) -> some View {
        navigationTitle(title).navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(esysBlue, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .listStyle(.insetGrouped)
    }
}

private func bare(_ name: String) -> String { name.replacingOccurrences(of: " (?)", with: "") }

private struct ParamRow: View {
    let item: CodingItem
    var new: String? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(bare(item.name) + (item.name.hasSuffix("(?)") ? " *" : "")).font(.caption.monospaced())
            Text("Werte: " + item.value).font(.caption2.monospaced()).foregroundStyle(.blue)
            if let new { Text("Propus: " + new + " (nescris)").font(.caption2.monospaced().bold()).foregroundStyle(.orange) }
        }
    }
}

struct Coding: View {
    @ObservedObject var obd: OBD

    var body: some View {
        NavigationStack {
            List {
                Section("Identificare") {
                    if let p = obd.progress {
                        ProgressView(value: p).tint(esysBlue)
                        Text("\(Int(p * 100))% · găsite: \(obd.found.count)").font(.body.monospacedDigit())
                        Button("Oprește", role: .destructive) { obd.cancelScan() }
                    } else {
                        Button("Identifică modulele") { Task { await obd.scan() } }
                            .disabled(obd.backupProgress != nil)
                    }
                    if obd.link != .on { Text("Conectează-te mai întâi.").font(.footnote) }
                }
                if obd.progress == nil && !obd.found.isEmpty {
                    Section("Module") {
                        ForEach(obd.found.filter { files[$0] != nil }, id: \.self) { a in
                            NavigationLink { CodingModule(obd: obd, address: a) } label: {
                                Label("\(ecu(a).title) [\(a)]", systemImage: ecu(a).icon)
                            }
                        }
                    }
                }
            }
            .esys("E-Sys Mobile")
        }
    }
}

private struct CodingModule: View {
    @ObservedObject var obd: OBD
    let address: String
    @State private var items: [CodingItem] = []
    @State private var showRestore = false
    @State private var changes: [Int: String] = [:]

    var body: some View {
        let blocks = obd.codingBlocks[address] ?? []
        let common = (popular[address] ?? []).flatMap { n in items.filter { bare($0.name) == n } }
        List {
            Section("Read Coding Data") {
                if let p = obd.backupProgress {
                    ProgressView(value: p)
                    if obd.backupModule == address {
                        Button("Oprește", role: .destructive) { obd.backupCancel = true }
                    } else {
                        Text("Se citește alt modul.").font(.footnote)
                    }
                } else {
                    Button("Citește codarea") { Task { await obd.backupCoding(address, name: ecu(address).title) } }
                        .disabled(obd.progress != nil)
                    Button("Scanare completă (lentă)") { Task { await obd.backupCoding(address, name: ecu(address).title, full: true) } }
                        .disabled(obd.progress != nil)
                }
                if obd.backupModule == address && !obd.backupMessage.isEmpty { Text(obd.backupMessage).font(.footnote) }
            }
            Section("Codări populare") {
                if items.isEmpty { Text("Citește întâi codarea.").font(.footnote) }
                else if common.isEmpty { Text("Nicio codare populară găsită. Folosește Expert.").font(.footnote) }
                ForEach(common) { ParamRow(item: $0) }
            }
            Section {
                NavigationLink("Meniu Expert") { ExpertView(items: items, changes: $changes) }.disabled(items.isEmpty)
            }
            Section("Backup") {
                ForEach(["original", "ultimul"], id: \.self) { kind in
                    let file = obd.backupFile(address, kind)
                    if obd.vin.count == 17, FileManager.default.fileExists(atPath: file.path) {
                        ShareLink("Trimite backup \(kind)", item: file)
                    }
                }
                Button("Restore backup") { showRestore = true }
            }
        }
        .esys("\(ecu(address).title) [\(address)]")
        .alert("Restore indisponibil", isPresented: $showRestore) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Aplicația încă nu scrie în mașină. Nu s-a modificat nimic.")
        }
        .task(id: blocks) {
            let new = load(blocks)
            if new.map(\.value) != items.map(\.value) { changes = [:] }
            items = new
        }
    }

    private func load(_ blocks: [String]) -> [CodingItem] {
        var out: [CodingItem] = []
        for file in files[address] ?? [] {
            for i in codingItems(blocks, file) where !i.name.contains("UNBELEGT") {
                out.append(CodingItem(id: out.count, block: i.block, name: i.name, value: i.value, options: i.options))
            }
        }
        return out
    }
}

private struct ExpertView: View {
    let items: [CodingItem]
    @Binding var changes: [Int: String]
    @State private var query = ""

    var body: some View {
        let found = query.isEmpty ? items : items.filter { $0.name.localizedStandardContains(query) }
        let blocks = Set(found.map(\.block)).sorted()
        List {
            ForEach(blocks, id: \.self) { b in
                let rows = found.filter { $0.block == b }
                DisclosureGroup {
                    ForEach(rows) { item in
                        if item.options.isEmpty {
                            ParamRow(item: item)
                        } else {
                            NavigationLink { ValueView(item: item, changes: $changes) } label: {
                                ParamRow(item: item, new: changes[item.id])
                            }
                        }
                    }
                } label: {
                    Label("\(b)  (\(rows.count))", systemImage: "folder.fill").font(.body.monospaced())
                }
            }
            Text("* nume neverificat. Modificările NU se scriu în mașină.").font(.footnote).foregroundStyle(.secondary)
        }
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Caută codare E-Sys")
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
        .esys("Expert")
    }
}

private struct ValueView: View {
    let item: CodingItem
    @Binding var changes: [Int: String]

    var body: some View {
        List {
            Section(bare(item.name)) {
                ForEach(item.options, id: \.self) { option in
                    Button {
                        changes[item.id] = option == item.value ? nil : option
                    } label: {
                        HStack {
                            Text(option).font(.body.monospaced()).foregroundStyle(.primary)
                            Spacer()
                            if option == item.value { Text("în mașină").font(.caption2).foregroundStyle(.secondary) }
                            if option == changes[item.id] ?? item.value { Image(systemName: "checkmark") }
                        }
                    }
                }
            }
            Text("Doar probă: nu se scrie nimic în mașină.").font(.footnote).foregroundStyle(.secondary)
        }
        .esys("Werte")
    }
}

// temperatura afișată sus în paginile de service, cu loc liber dedesubt
struct VoltBadge: View {
    @ObservedObject var obd: OBD

    var body: some View {
        if obd.link == .on, let v = obd.values.battery {
            Label(String(format: "%.1f V", v), systemImage: "minus.plus.batteryblock.fill")
                .font(.caption2.bold()).padding(.horizontal, 8).padding(.vertical, 4)
                .background(v >= 12 ? Color.green : Color.red, in: Capsule())
                .foregroundStyle(.white).padding(.trailing, 8).allowsHitTesting(false)
        }
    }
}
