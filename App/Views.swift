import SwiftUI
import UniformTypeIdentifiers

@main
struct MonitorApp: App {
    @StateObject private var obd = OBD()
    init() { setupNotifications() }
    var body: some Scene {
        WindowGroup {
            Tabs(obd: obd)
            .preferredColorScheme(.light)
        }
    }
}

struct Tabs: View {
    @ObservedObject var obd: OBD
    @State private var page = 0

    var body: some View {
        TabView(selection: $page) {
            Home(obd: obd).tabItem { Image(uiImage: carIcon).accessibilityLabel("Mașina") }.tag(0)
            Modules(obd: obd).tabItem { Image(systemName: "cpu").accessibilityLabel("ECU") }.tag(1)
            Service(obd: obd).tabItem { Image(systemName: "wrench.and.screwdriver").accessibilityLabel("Service") }.tag(2)
            Coding(obd: obd).tabItem { Image(systemName: "slider.horizontal.3").accessibilityLabel("Codări") }.tag(3)
            LogView(obd: obd).tabItem { Image(systemName: "doc.text").accessibilityLabel("Jurnal") }.tag(4)
        }

    }
}

// cheat sheet FDL (doar consultare, valori neverificate pe mașină)
private let codings: [(module: String, title: String, steps: String)] = [
    ("FEM_BODY (Front Electronic Module)", "Memorare ultima stare Start-Stop (reține dacă l-ai oprit)", "3023 TcMaster → TCM_MSA_MEMORY → aktiv (Werte=01)"),
    ("FEM_BODY (Front Electronic Module)", "Dezactivare Start-Stop din fabrică (mereu OFF la pornirea motorului)", "3023 TcMaster → TCM_MSA_DEFAULT_OFF → aktiv (Werte=01)"),
    ("FEM_BODY (Front Electronic Module)", "Pornire motor fără a apăsa pedala de frână/ambreiaj (apăsare scurtă Start)", "3020 TcMaster → TCM_STARTLOCK_BRAKE → nicht_aktiv\n3020 TcMaster → TCM_STARTLOCK_CLUTCH → nicht_aktiv\n3020 TcMaster → TCM_STARTLOCK_DRIVINGREADINESS → nicht_aktiv"),
    ("FEM_BODY (Front Electronic Module)", "Oprire radio/navigație și accesorii imediat la deschiderea ușii șoferului (după oprirea motorului)", "3020 TcMaster → TCM_LOGIC_R_OFF_DOOR → aktiv"),
    ("FEM_BODY (Front Electronic Module)", "Pliere oglinzi la încuiere din telecomandă și Comfort Access", "3053 PwMaster → KOMFORTSCHLIESSUNG_FB → aktiv\n3053 PwMaster → KOMFORTSCHLIESSUNG_PA → aktiv (pentru mânere Comfort Access)\n3110 PfExternalMirrorMaster → ASP_BEIKLAPPEN_BEI_KOMFORTSCHLIESSEN → aktiv\n3110 PfExternalMirrorMaster → ASP_AUSKLAPPEN_NACH_KOMFORTSCHLIESSEN → aktiv"),
    ("FEM_BODY (Front Electronic Module)", "Eliminare întârziere (delay) la plierea oglinzilor din telecomandă", "3053 PwMaster → KOMFORT_SCHLIESSEN → Werte=00 (implicit 0F = 1.5 sec; 00 = instant; 05 = 0.5 sec)"),
    ("FEM_BODY (Front Electronic Module)", "Depliere oglinzi la o viteză maximă mai mare / pliere în mers", "3110 PfExternalMirrorMaster → ASP_MAX_GESCHWINDIGKEIT_BEIKLAPPEN → Werte=FF (255 km/h)\n3110 PfExternalMirrorMaster → ASP_GESCHWINDIGKEIT_AUTO_AUSKLAPPEN → Werte=FF"),
    ("FEM_BODY (Front Electronic Module)", "Înclinare oglindă pasager la marșarier (unghi personalizat)", "3110 PfExternalMirrorMaster → ASP_BORDSTEINAUTOMATIK_DELTA → Werte=3B (implicit 55 sau 4B; o valoare mai mică coboară mai puțin oglinda)"),
    ("FEM_BODY (Front Electronic Module)", "Geamurile continuă să se ridice automat chiar dacă deschizi ușa", "3050 PwMaster → FH_TUERAUF_STOP_MAUT → nicht_aktiv"),
    ("FEM_BODY (Front Electronic Module)", "Deblocare automată uși la oprirea motorului", "3040 ClMaster → CLM_UNLOCK_AT_KL15_OFF → aktiv"),
    ("FEM_BODY (Front Electronic Module)", "Dezactivare claxon la încuierea mașinii cu motorul pornit", "3040 ClMaster → CLM_HORN_AT_SECURE → nicht_aktiv"),
    ("FEM_BODY (Front Electronic Module)", "Deschidere portbagaj din telecomandă doar după ce mașina este descuiată (previne deschiderea accidentală în buzunar)", "3040 ClMaster → CLM_TIME_PIA_LOCK_AT_TIMEOUT → Werte=00\n3030 FhMaster → RC_TIME_DELAY_BOOTLID → Werte=0A (crește timpul de apăsare la 1 sec)"),
    ("FEM_BODY (Front Electronic Module)", "Cornering Lights (aprindere proiector ceață la viraj sau semnalizare)", "3062 LceLampMapping1 → MAPPING_ABBIEGEL_L_OUTPUT → nsw_l\n3062 LceLampMapping1 → MAPPING_ABBIEGEL_R_OUTPUT → nsw_r\n3073 LaMaster1 → C_CLC_ENA → F030enable\n3066 LceTmsCoding1 → KL_ENABLE_LI → KL_Ein\n3066 LceTmsCoding1 → KL_ENABLE_RE → KL_Ein"),
    ("FEM_BODY (Front Electronic Module)", "Proiectoare ceață rămân aprinse simultan cu faza lungă (High Beam)", "3060 LceMaster → NSW_AUS_BEI_FL → nicht_aktiv"),
    ("FEM_BODY (Front Electronic Module)", "Proiectoare ceață funcționale și pe poziții (fără fază scurtă)", "3060 LceMaster → NSW_EIN_AUF_LDS_STL → aktiv"),
    ("FEM_BODY (Front Electronic Module)", "Aprindere LED-uri mânere exterioare uși la mersul cu spatele (marșarier)", "3070 LceConfiguration → OVT_BEI_RUECKFAHRLICHT → aktiv"),
    ("FEM_BODY (Front Electronic Module)", "Welcome Lights — aprindere proiectoare ceață la descuiere", "3062 LceLampMapping1 → MAPPING_NEBELSCHW_L_PART_OF_WL → Soft_On (sau Hard_On)\n3062 LceLampMapping1 → MAPPING_NEBELSCHW_R_PART_OF_WL → Soft_On"),
    ("FEM_BODY (Front Electronic Module)", "Intensitate Angel Eyes (DRL) 100% când faza scurtă este aprinsă (Xenon / LED)", "3062 LceLampMapping1 → MAPPING_STANDL_V_L_PWM_LEVEL_1 → Werte=64 (100% în hex; implicit 08 sau 32)\n3062 LceLampMapping1 → MAPPING_STANDL_V_R_PWM_LEVEL_1 → Werte=64"),
    ("FEM_BODY (Front Electronic Module)", "Număr de clipiri la semnalizarea scurtă (One-Touch Turn Signal)", "3060 LceMaster → BLINKZYKLEN_ANZAHL_TIPP → Werte=04 (valoarea în hex + 1: 02 = 3 clipiri, 03 = 4 clipiri, 04 = 5 clipiri)"),
    ("FEM_BODY (Front Electronic Module)", "Decuplare intensitate lumină ambientală de rotița de luminozitate a bordului", "3070 LceConfiguration → CS_AMB_BRIGHTNESS → nicht_aktiv"),
    ("FEM_BODY (Front Electronic Module)", "Dezactivare spălătoare faruri", "3080 WipeWashMaster → WW_SCHEINWERFERREINIGUNG → nicht_aktiv"),
    ("FEM_BODY (Front Electronic Module)", "Ștergătoarele își termină cursa completă chiar dacă oprești motorul", "3080 WipeWashMaster → WW_ENDPOSITION_KL15_AUS → aktiv"),
    ("FEM_BODY (Front Electronic Module)", "Eliminare eroare bec ars (Warm/Cold Monitoring) la trecerea pe LED (ex. semnalizări, marșarier, proiectoare)", "3061 LceLampMapping2 → FRA_V_L_KALTUEBERWACHUNG → nicht_aktiv (și WARMUEBERWACHUNG → nicht_aktiv, IS_LED → aktiv)\n3061 LceLampMapping2 → FRA_V_R_KALTUEBERWACHUNG → nicht_aktiv (și WARMUEBERWACHUNG → nicht_aktiv, IS_LED → aktiv)\n3061 LceLampMapping2 → NSW_L_KALTUEBERWACHUNG → nicht_aktiv (și WARMUEBERWACHUNG → nicht_aktiv, IS_LED → aktiv)\n3061 LceLampMapping2 → NSW_R_KALTUEBERWACHUNG → nicht_aktiv (și WARMUEBERWACHUNG → nicht_aktiv, IS_LED → aktiv)"),
    ("FEM_BODY (Front Electronic Module)", "Pornire automată High Beam Assistant (HBA) la pornirea mașinii (fără să apeși butonul de pe manetă)", "3073 LaMaster1 → C_HBA_ENA → F030enable\n3073 LaMaster1 → C_HBA_DIM_ENA → F030enable"),
    ("FEM_BODY (Front Electronic Module)", "Anti-Dazzle / Glare-Free High Beam (decupare con de lumină — necesită faruri Adaptive Xenon/LED + cameră KAFAS + eliminare `5AP` din VO)", "3073 LaMaster1 → C_HBA_GFHB_ENA → F030enable\n3073 LaMaster1 → C_HBA_GFHBA_ENA_V_HI → Werte=3C (activare de la 60 km/h; implicit 46 = 70 km/h)\n3073 LaMaster1 → C_HBA_GFHBA_ENA_V_HYST → Werte=0A (dezactivare cu 10 km/h sub prag)"),
    ("REM (Rear Electronic Module)", "DRL pe stopurile spate (stopurile stau aprinse ziua odată cu Angel Eyes)", "3062 LceLampMapping1 → MAPPING_TAGFAHRL_H_L_OUTPUT → sl_l\n3062 LceLampMapping1 → MAPPING_TAGFAHRL_H_R_OUTPUT → sl_r\n3062 LceLampMapping1 → MAPPING_TAGFAHRL_H2_L_OUTPUT → sl_2_l\n3062 LceLampMapping1 → MAPPING_TAGFAHRL_H2_R_OUTPUT → sl_2_r"),
    ("REM (Rear Electronic Module)", "Brake Force Display (clipire rapidă a stopurilor la frânare de urgență)", "3060 LceMaster → ESS_AKTIVIERBARER_AUSGANG → bremslicht_blinkend\n3060 LceMaster → ESS_AKTIVIERUNG_GESCHW → Werte=05 (prag minim 5 km/h)\n3060 LceMaster → ESS_AKTIVIERUNG_REDUZIERUNG → Werte=03 (sensibilitate decelerație)"),
    ("REM (Rear Electronic Module)", "Cameră marșarier și senzori PDC activi la orice viteză (nu se opresc la 15 km/h)", "3203 PdcParkMasterVar → V_SCHWELLE_1 → Werte=FF\n3203 PdcParkMasterVar → V_SCHWELLE_2 → Werte=FF\n3203 PdcParkMasterVar → D_SCHWELLE_1 → Werte=FF\n3203 PdcParkMasterVar → D_SCHWELLE_2 → Werte=FF"),
    ("REM (Rear Electronic Module)", "Eliminare eroare bec ars LED pe spate (marșarier / semnalizare / frână)", "3061 LceLampMapping2 → RFS_L_KALTUEBERWACHUNG → nicht_aktiv (și WARMUEBERWACHUNG → nicht_aktiv, IS_LED → aktiv)\n3061 LceLampMapping2 → RFS_R_KALTUEBERWACHUNG → nicht_aktiv (și WARMUEBERWACHUNG → nicht_aktiv, IS_LED → aktiv)\n3061 LceLampMapping2 → FRA_H_L_KALTUEBERWACHUNG → nicht_aktiv (și WARMUEBERWACHUNG → nicht_aktiv, IS_LED → aktiv)\n3061 LceLampMapping2 → FRA_H_R_KALTUEBERWACHUNG → nicht_aktiv (și WARMUEBERWACHUNG → nicht_aktiv, IS_LED → aktiv)"),
    ("HKFM (Modul Portbagaj Electric — F31 Touring / F34 GT / F36 Gran Coupe)", "Închidere portbagaj din butonul interior (de la picioare șofer) și din telecomandă (apăsare scurtă, fără a ține apăsat continuu)", "3010 HKL_BEDIENUNG → SCH_FBD → aktiv\n3010 HKL_BEDIENUNG → SCH_TOEHKI → aktiv\n3010 HKL_BEDIENUNG → TASTER_FBD → aktiv"),
    ("KOMBI (Instrument Cluster — Ceasuri de Bord)", "Viteză digitală în meniul BC (Computer de Bord)", "3000 Anzeige_Konfiguration → BC_DIGITAL_V → aktiv"),
    ("KOMBI (Instrument Cluster — Ceasuri de Bord)", "Afișare viteză reală (eliminare corecție/eroare +4-5 km/h din fabrică)", "3000 Anzeige_Konfiguration → BC_V_KORREKTUR → nicht_aktiv"),
    ("KOMBI (Instrument Cluster — Ceasuri de Bord)", "Afișare logo M Performance la pornire (necesită bord extins `6WA`)", "3000 Anzeige_Konfiguration → BMW_LOGO → mpm (opțiuni: ag = BMW standard, mpm = M Performance, m_performance)"),
    ("KOMBI (Instrument Cluster — Ceasuri de Bord)", "Schimbare culoare cifre bord pe timp de noapte din portocaliu în alb (bord `6WA`)", "3007 KI_Dimmung → DIM_NACHT_EIN → Werte=FF"),
    ("KOMBI (Instrument Cluster — Ceasuri de Bord)", "Afișare treaptă de viteză curentă în modul Sport (S1, S2... S8 în loc de doar S)", "3000 Anzeige_Konfiguration → SPA_SPORT_ENABLE → aktiv"),
    ("KOMBI (Instrument Cluster — Ceasuri de Bord)", "Afișare semnalizări, listă telefon și posturi radio în Head-Up Display (HUD)", "3000 Anzeige_Konfiguration → HUD_TURNSIGNAL → aktiv\n3008 PIA_Einheiten → HUD_PIA_BLINKER → aktiv\n3000 Anzeige_Konfiguration → HUD_ENTERTAINMENT_ENABLE → aktiv\n3000 Anzeige_Konfiguration → HUD_TELEFONBUCH_ENABLE → aktiv"),
    ("KOMBI (Instrument Cluster — Ceasuri de Bord)", "Afișare logo M Performance în Head-Up Display (HUD)", "3000 Anzeige_Konfiguration → HUD_STARTUP_LOGO → mpm"),
    ("KOMBI (Instrument Cluster — Ceasuri de Bord)", "Sincronizare ceas auto automată prin GPS", "3000 Anzeige_Konfiguration → GPS_UHR → aktiv"),
    ("KOMBI (Instrument Cluster — Ceasuri de Bord)", "Dezactivare avertizare sonoră temperatură scăzută (< 3°C) sau avertizare rezervă combustibil", "3000 Anzeige_Konfiguration → CC_TEMPERATURWARNUNG → nicht_aktiv"),
    ("HU_NBT / HU_NBT2 (EVO) / HU_ENTRYNAV (Navigație & Multimedia)", "Video in Motion (redare video în mers de pe USB/DVD)", "3000 HMI → SPEEDLOCK_X_KMH_MAX → Werte=FF\n3000 HMI → SPEEDLOCK_X_KMH_MIN → Werte=FF\n3000 HMI → VIDEO_HANDBRAKE → nicht_aktiv\n3000 HMI → VIDEO_FRONT_LOCKED → nicht_aktiv\n3000 HMI → VIDEO_SPEEDLOCK_CONDITION → none"),
    ("HU_NBT / HU_NBT2 (EVO) / HU_ENTRYNAV (Navigație & Multimedia)", "Activare codecuri video suplimentare pe USB (MKV, AVI, MP4, XVID, OGG)", "3000 HMI → ENT_CODEC_XVID → aktiv\n3000 HMI → ENT_CODEC_XVCD → aktiv\n3000 HMI → ENT_CODEC_OGG → aktiv\n3003 TELEFON_TELEMATIK_ONLINE → ENT_MC_VIDEO_SUPPORT → aktiv"),
    ("HU_NBT / HU_NBT2 (EVO) / HU_ENTRYNAV (Navigație & Multimedia)", "Dezactivare mesaj avertizare legală la pornirea iDrive", "3001 EXBOX → LEGAL_DISCLAIMER_TIME → kein_ld"),
    ("HU_NBT / HU_NBT2 (EVO) / HU_ENTRYNAV (Navigație & Multimedia)", "Dezactivare avertizare pe camera de marșarier", "3001 EXBOX → MACRO_CAM_LEGALDISCLAIMER → ld_mit_timeout"),
    ("HU_NBT / HU_NBT2 (EVO) / HU_ENTRYNAV (Navigație & Multimedia)", "Afișare Sport Displays (Putere CP și Cuplu Nm în timp real)", "3000 HMI → EFF_DYN_SPORT_CID → aktiv\n3000 HMI → EFF_DYN_SPORT_UNIT → aktiv"),
    ("HU_NBT / HU_NBT2 (EVO) / HU_ENTRYNAV (Navigație & Multimedia)", "Afișare temperatură și presiune în anvelope (TPMS — necesită senzori RDC în roți)", "3001 EXBOX → RDC_SAFETY → aktiv"),
    ("HU_NBT / HU_NBT2 (EVO) / HU_ENTRYNAV (Navigație & Multimedia)", "Schimbare temă audio (Gong-uri și avertizări sonore)", "3002 AUDIO_TUNER_TRAFFIC → SOUND_SIGNAL_SET → bmw_i (opțiuni: bmw, bmw_i, mini, rolls_royce)"),
    ("HU_NBT / HU_NBT2 (EVO) / HU_ENTRYNAV (Navigație & Multimedia)", "Animație de pornire (Boot Logo) în navigație", "3001 EXBOX → STARTUP_EMBLEM → variant_01 (variant_00 = BMW, variant_01 = M Performance, variant_02 = BMW i, variant_06 = Alpina)"),
    ("HU_NBT / HU_NBT2 (EVO) / HU_ENTRYNAV (Navigație & Multimedia)", "Bifă în meniul iDrive pentru activare/dezactivare lumini de zi (DRL)", "3000 HMI → DAYDRIVING_LIGHT → standard"),
    ("HU_NBT / HU_NBT2 (EVO) / HU_ENTRYNAV (Navigație & Multimedia)", "Afișare bara de volum audio pe ecran la reglare (Volume Popup)", "3002 AUDIO_TUNER_TRAFFIC → VOLUME_POPUP_DISPLAY → aktiv"),
    ("HU_NBT / HU_NBT2 (EVO) / HU_ENTRYNAV (Navigație & Multimedia)", "Activare Zoom la cârligul de remorcare pe camera de marșarier", "3001 EXBOX → MACRO_TRAILER_COUPLING → aktiv"),
    ("HU_NBT / HU_NBT2 (EVO) / HU_ENTRYNAV (Navigație & Multimedia)", "Activare bussolă / xDrive Status (înclinare & altitudine) în iDrive", "3000 HMI → COMPASS → aktiv\n3000 HMI → X_VIEW → aktiv"),
    ("HU_NBT / HU_NBT2 (EVO) / HU_ENTRYNAV (Navigație & Multimedia)", "Activare Bluetooth Audio Streaming & Office (dacă mașina are doar `6NH` Basic Bluetooth)", "3003 TELEFON_TELEMATIK_ONLINE → ENT_BTAS_METADATA → aktiv\n3003 TELEFON_TELEMATIK_ONLINE → ENT_BTAS_IAP_COVERART → aktiv\n3003 TELEFON_TELEMATIK_ONLINE → PIM_DRIVING_TEXT_LENGTH → whole_text\n3003 TELEFON_TELEMATIK_ONLINE → EMAIL_EIN_AUS → aktiv\n3003 TELEFON_TELEMATIK_ONLINE → SMS_EIN_AUS → aktiv\n3003 TELEFON_TELEMATIK_ONLINE → CONTACT_BOOK_PICTURES → aktiv"),
    ("HU_NBT / HU_NBT2 (EVO) / HU_ENTRYNAV (Navigație & Multimedia)", "Schimbare ton de apel telefon (folosește soneria telefonului în loc de gong-ul BMW)", "3003 TELEFON_TELEMATIK_ONLINE → INBAND_RINGING → aktiv"),
    ("IHKA / IHKA3 (Modul Climatizare)", "Clima nu pornește automat compresorul A/C când apeși butonul AUTO", "3002 → AC_ON_WITH_AUTO → nicht_aktiv"),
    ("IHKA / IHKA3 (Modul Climatizare)", "Memorare stare recirculare aer la oprirea motorului", "3000 → MEMORY_UMLUFT → aktiv"),
    ("IHKA / IHKA3 (Modul Climatizare)", "Memorare stare OFF a climei (dacă ai oprit clima, rămâne oprită la următoarea pornire)", "3000 → OFF_MEMORY → aktiv"),
    ("ACSM (Modul Airbag & Centuri)", "Dezactivare gong centură siguranță (șofer și pasager)", "3000 Ausstattungsflags → SBR_FA_GWF_SBR_FA → nicht_aktiv\n3000 Ausstattungsflags → SBR_BF_GWF_SBR_BF → nicht_aktiv"),
    ("ACSM (Modul Airbag & Centuri)", "Dezactivare avertizare sonoră inițială la punerea contactului fără centură", "3000 Ausstattungsflags → Initialwarnung_GWF_IW → nicht_aktiv"),
    ("ACSM (Modul Airbag & Centuri)", "Dezactivare martor luminos centură în bord (șofer și pasager)", "3000 Ausstattungsflags → Gurtzustandsanzeige_Beifahrer_GWF_GZA_BF → nicht_aktiv\n3000 Ausstattungsflags → Gurtzustandsanzeige_Fahrer_GWF_GZA_FA → nicht_aktiv"),
    ("FZD (Roof Function Center — Trapă & Alarmă OEM)", "Schimbare sunet sirenă alarmă OEM (ex. sunet tip SUA / piuit ascuțit)", "3002 DWA → BUZZER_HIGH_LEVEL → Werte=0A\n3002 DWA → ALARM_TYPE → usa (opțiuni: ece, usa, uk)"),
    ("FZD (Roof Function Center — Trapă & Alarmă OEM)", "Activare confirmare acustică (beep) la încuiere/descuiere din telecomandă (necesită alarmă OEM `302`)", "3002 DWA → ACOUSTICAL_LOCK_CONFIRM → aktiv"),
    ("FZD (Roof Function Center — Trapă & Alarmă OEM)", "Închidere automată trapă când începe să plouă (senzor ploaie activ)", "3009 SHD → REGENSCHLIESSEN → aktiv\n3009 SHD → REGENSCHLIESSENTILT → aktiv")
]

struct Coding: View {
    @ObservedObject var obd: OBD

    var body: some View {
        NavigationStack {
            List {
                Section {
                    if let p = obd.progress {
                        ProgressView(value: p)
                        Text("Identific modulele: \(Int(p * 100))%").font(.footnote)
                        Button("Oprește", role: .destructive) { obd.cancelScan() }
                    } else {
                        Button("Identifică modulele") { Task { await obd.scan() } }
                            .disabled(obd.backupProgress != nil)
                    }
                    if obd.link != .on { Text("Conectează-te mai întâi.").font(.footnote).foregroundStyle(.secondary) }
                }
                if !obd.found.isEmpty {
                    Section("Module identificate: \(obd.found.count)") {
                        ForEach(obd.found, id: \.self) { a in
                            NavigationLink {
                                CodingModule(obd: obd, address: a)
                            } label: {
                                Label("\(ecu(a).title) (\(a))", systemImage: ecu(a).icon)
                            }
                        }
                    }
                }
                Section {
                    NavigationLink("Ghid codări (orientativ)") { CodingGuide() }
                    Text("Doar citire. Nu se scrie nimic în mașină.").font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Codări")
        }
    }
}

private struct CodingModule: View {
    @ObservedObject var obd: OBD
    let address: String

    var body: some View {
        List {
            Section("Citire codare") {
                if let p = obd.backupProgress {
                    ProgressView(value: p)
                    if obd.backupModule == address {
                        Text("\(Int(p * 100))% · ține aplicația deschisă").font(.footnote)
                        Button("Oprește", role: .destructive) { obd.backupCancel = true }
                    } else {
                        Text("Se citește alt modul. Așteaptă să termine.").font(.footnote)
                    }
                } else {
                    Button("Citește codarea") { Task { await obd.backupCoding(address, name: ecu(address).title) } }
                        .disabled(obd.progress != nil)
                    Button("Scanare completă (lentă)") { Task { await obd.backupCoding(address, name: ecu(address).title, full: true) } }
                        .disabled(obd.progress != nil)
                }
                if obd.backupModule == address && !obd.backupMessage.isEmpty { Text(obd.backupMessage).font(.footnote) }
                ForEach([address + " original", address + " ultimul", "FA original", "FA ultimul"], id: \.self) { kind in
                    let parts = kind.split(separator: " ").map(String.init)
                    let file = obd.backupFile(parts[0], parts[1])
                    if obd.vin.count == 17, FileManager.default.fileExists(atPath: file.path) {
                        ShareLink("Trimite \(kind)", item: file)
                    }
                }
                Text("Doar citire, nu se scrie nimic în mașină. Fă backup înainte de orice codare.").font(.footnote).foregroundStyle(.secondary)
            }
            if let blocks = obd.codingBlocks[address], !blocks.isEmpty {
                Section("Blocuri citite: \(blocks.count)") {
                    ForEach(blocks, id: \.self) { Text($0).font(.caption2.monospaced()).textSelection(.enabled) }
                }
            }
        }
        .navigationTitle(ecu(address).title)
    }
}

private struct CodingGuide: View {
    @State private var query = ""

    var body: some View {
        let modules = codings.map(\.module).reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
        let found = codings.filter { ($0.module + $0.title + $0.steps).localizedStandardContains(query) }
        List {
            if query.isEmpty {
                ForEach(modules, id: \.self) { module in
                    NavigationLink {
                        List { CodingRows(items: codings.filter { $0.module == module }) }
                            .navigationTitle(module.components(separatedBy: " (")[0])
                    } label: {
                        LabeledContent(module, value: "\(codings.filter { $0.module == module }.count)")
                    }
                }
            } else {
                ForEach(modules, id: \.self) { module in
                    let items = found.filter { $0.module == module }
                    if !items.isEmpty { Section(module) { CodingRows(items: items) } }
                }
            }
            Text("Listă orientativă, neverificată. Fă backup înainte de orice codare.").font(.footnote).foregroundStyle(.secondary)
        }
        .searchable(text: $query)
        .navigationTitle("Ghid codări")
    }
}

private struct CodingRows: View {
    let items: [(module: String, title: String, steps: String)]

    var body: some View {
        ForEach(items, id: \.title) { item in
            DisclosureGroup(item.title) {
                Text(item.steps).font(.caption.monospaced()).textSelection(.enabled)
            }
        }
    }
}

// temperatura afișată sus în paginile de service, cu loc liber dedesubt
private func temperatureCard(_ name: String, _ value: Int?) -> some View {
    HStack {
        Label(name, systemImage: "thermometer.medium").bold()
        Spacer()
        Text(value.map { "\($0)°" } ?? "--").font(.title2.bold())
    }
    .padding().background(softFill, in: .rect(cornerRadius: 16))
    .padding(.bottom, 56)
}

// imaginea cardului, inclusă direct în cod (nu trebuie adăugată în Assets)
private let cardImage: UIImage = Data(base64Encoded: cardBase64).flatMap { UIImage(data: $0) } ?? UIImage()
private let cardBase64: String = "/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDAAMCAgMCAgMDAwMEAwMEBQgFBQQEBQoHBwYIDAoMDAsKCwsNDhIQDQ4RDgsLEBYQERMUFRUVDA8XGBYUGBIUFRT/2wBDAQMEBAUEBQkFBQkUDQsNFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBT/wAARCAJxBLADASIAAhEBAxEB/8QAHwAAAQUBAQEBAQEAAAAAAAAAAAECAwQFBgcICQoL/8QAtRAAAgEDAwIEAwUFBAQAAAF9AQIDAAQRBRIhMUEGE1FhByJxFDKBkaEII0KxwRVS0fAkM2JyggkKFhcYGRolJicoKSo0NTY3ODk6Q0RFRkdISUpTVFVWV1hZWmNkZWZnaGlqc3R1dnd4eXqDhIWGh4iJipKTlJWWl5iZmqKjpKWmp6ipqrKztLW2t7i5usLDxMXGx8jJytLT1NXW19jZ2uHi4+Tl5ufo6erx8vP09fb3+Pn6/8QAHwEAAwEBAQEBAQEBAQAAAAAAAAECAwQFBgcICQoL/8QAtREAAgECBAQDBAcFBAQAAQJ3AAECAxEEBSExBhJBUQdhcRMiMoEIFEKRobHBCSMzUvAVYnLRChYkNOEl8RcYGRomJygpKjU2Nzg5OkNERUZHSElKU1RVVldYWVpjZGVmZ2hpanN0dXZ3eHl6goOEhYaHiImKkpOUlZaXmJmaoqOkpaanqKmqsrO0tba3uLm6wsPExcbHyMnK0tPU1dbX2Nna4uPk5ebn6Onq8vP09fb3+Pn6/9oADAMBAAIRAxEAPwDraKfijFADKKfijFADKKfijFADKKfijFADKKfijFADKKfijFADKKfijFADKKfijFADKKfijFADKKfijFADKKfijFADKKfijFADKKfijFADKKfijFADKKfijFADKKfijFADKKfijFADKKfijFADKKfijFADKKfijFADKKfijFADKKfijFADKKfijFADKKfijFADKKfijFADKKfijFADKKfijFADKKfijFADKKfijFADKKfijFADKKfijFADKKfijFADKKfijFADKKfijFADKKfijFADKKfijFADKKfijFADKKfijFADKKfijFADKKfijFADKKfijFADKKfijFADKKfijFADKKfijFADKKfijFADKKfijFADKKfijFADKKfijFADKKfijFADKKfijFADKKfijFADKKfijFADKKfijFADKKfijFADKKfijFADKKfijFADKKfijFADKKfijFADKKfijFADKKfijFADKKfijFADKKfijFADKKfijFADKKfijFADKKfijFADKKfijFADKKfijFADKKfijFADKKfijFADKKfijFADKKfijFADKKfijFADKKfijFADKKfijFADKKfijFADsUYp+KMUAMxRin4oxQAzFGKfijFADMUYp+KMUAMxRin4oxQAzFGKfijFADMUYp+KMUAMxRin4oxQAzFGKfijFADMUYp+KMUAMxRin4oxQAzFGKfijFADMUYp+KMUAMxRin4oxQAzFGKfijFADMUYp+KMUAMxRin4oxQAzFGKfijFADMUYp+KMUAMxRin4oxQAzFGKfijFADMUYp+KMUAMxRin4oxQAzFGKfijFADMUYp+KMUAMxRin4oxQAzFGKfijFADMUYp+KMUAMxRin4oxQAzFGKfijFADMUYp+KMUAMxRin4oxQAzFGKfijFADMUYp+KMUAMxRin4oxQAzFGKfijFADMUYp+KMUAMxRin4oxQAzFGKfijFADMUYp+KMUAMxRin4oxQAzFGKfijFADMUYp+KMUAMxRin4oxQAzFGKfijFADMUYp+KMUAMxRin4oxQAzFGKfijFADMUYp+KMUAMxRin4oxQAzFGKfijFADMUYp+KMUAMxRin4oxQAzFGKfijFADMUYp+KMUAMxRin4oxQAzFGKfijFADMUYp+KMUAMxRin4oxQAzFGKfijFADMUYp+KMUAMxRin4oxQAzFGKfijFADMUYp+KMUAMxRin4oxQAzFGKfijFADMUYp+KMUAMxRin4oxQAzFGKfijFADMUYp+KMUAMxRin4oxQAzFGKfijFADMUYp+KMUAMxRin4oxQAzFGKfijFADsCjAp+BRgUAMwKMCn4FGBQAzAowKfgUYFADMCjAp+BRgUAMwKMCn4FGBQAzAowKfgUYFADMCjAp+BRgUAMwKMCn4FGBQAzAowKfgUYFADMCjAp+BRgUAMwKMCn4FGBQAzAowKfgUYFADMCjAp+BRgUAMwKMCn4FGBQAzAowKfgUYFADMCjAp+BRgUAMwKMCn4FGBQAzAowKfgUYFADMCjAp+BRgUAMwKMCn4FGBQAzAowKfgUYFADMCjAp+BRgUAMwKMCn4FGBQAzAowKfgUYFADMCjAp+BRgUAMwKMCn4FGBQAzAowKfgUYFADMCjAp+BRgUAMwKMCn4FGBQAzAowKfgUYFADMCjAp+BRgUAMwKMCn4FGBQAzAowKfgUYFADMCjAp+BRgUAMwKMCn4FGBQAzAowKfgUYFADMCjAp+BRgUAMwKMCn4FGBQAzAowKfgUYFADMCjAp+BRgUAMwKMCn4FGBQAzAowKfgUYFADMCjAp+BRgUAMwKMCn4FGBQAzAowKfgUYFADMCjAp+BRgUAMwKMCn4FGBQAzAowKfgUYFADMCjAp+BRgUAMwKMCn4FGBQAzAowKfgUYFADMCjAp+BRgUAMwKMCn4FGBQAzAowKfgUYFADMCjAp+BRgUAMwKMCn4FGBQAzAowKfgUYFADMCjAp+BRgUAMwKMCn4FGBQAzAowKfgUYFADMCjAp+BRgUAMwKMCn4FGBQAzAowKfgUYFADMCjAp+BRgUAMwKMCn4FGBQAzAowKfgUYFADMCjAp+BRgUAMwKMCn4FGBQAzAowKfgUYFADMCjAp+BRgUAMwKMCn4FGBQAzAowKfgUYFADMCjAp+BRgUAMwKMCn4FGBQAzAowKfgUYFAD8CjAp22jbQA3AowKdto20ANwKMCnbaNtADcCjAp22jbQA3AowKdto20ANwKMCnbaNtADcCjAp22jbQA3AowKdto20ANwKMCnbaNtADcCjAp22jbQA3AowKdto20ANwKMCnbaNtADcCjAp22jbQA3AowKdto20ANwKMCnbaNtADcCjAp22jbQA3AowKdto20ANwKMCnbaNtADcCjAp22jbQA3AowKdto20ANwKMCnbaNtADcCjAp22jbQA3AowKdto20ANwKMCnbaNtADcCjAp22jbQA3AowKdto20ANwKMCnbaNtADcCjAp22jbQA3AowKdto20ANwKMCnbaNtADcCjAp22jbQA3AowKdto20ANwKMCnbaNtADcCjAp22jbQA3AowKdto20ANwKMCnbaNtADcCjAp22jbQA3AowKdto20ANwKMCnbaNtADcCjAp22jbQA3AowKdto20ANwKMCnbaNtADcCjAp22jbQA3AowKdto20ANwKMCnbaNtADcCjAp22jbQA3AowKdto20ANwKMCnbaNtADcCjAp22jbQA3AowKdto20ANwKMCnbaNtADcCjAp22jbQA3AowKdto20ANwKMCnbaNtADcCjAp22jbQA3AowKdto20ANwKMCnbaNtADcCjAp22jbQA3AowKdto20ANwKMCnbaNtADcCjAp22jbQA3AowKdto20ANwKMCnbaNtADcCjAp22jbQA3AowKdto20ANwKMCnbaNtADcCjAp22jbQA3AowKdto20ANwKMCnbaNtADcCjAp22jbQA3AowKdto20ANwKMCnbaNtADcCjAp22jbQA3AowKdto20ANwKMCnbaNtAD9tG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtAD9tG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtAD9tG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtADdtG2nbaNtAD9tG2n7aNtADNtG2n7aNtADNtG2n7aNtADNtG2n7aNtADNtG2n7aNtADNtG2n7aNtADNtG2n7aNtADNtG2n7aNtADNtG2n7aNtADNtG2n7aNtADNtG2n7aNtADNtG2n7aNtADNtG2n7aNtADNtG2n7aNtADNtG2n7aNtADNtG2n7aNtADNtG2n7aNtADNtG2n7aNtADNtG2n7aNtADNtG2n7aNtADNtG2n7aNtADNtG2n7aNtADNtG2n7aNtADNtG2n7aNtADNtG2n7aNtADNtG2n7aNtADNtG2n7aNtADNtG2n7aNtADNtG2n7aNtADNtG2n7aNtADNtG2n7aNtADNtG2n7aNtADNtG2n7aNtADNtG2n7aNtADNtG2n7aNtADNtG2n7aNtADNtG2n7aNtADNtG2n7aNtADNtG2n7aNtADNtG2n7aNtADNtG2n7aNtADNtG2n7aNtADNtG2n7aNtADNtG2n7aNtADNtG2n7aNtADNtG2n7aNtADNtG2n7aNtADNtG2n7aNtADNtG2n7aNtADNtG2n7aNtADNtG2n7aNtADNtG2n7aNtADNtG2n7aNtADNtG2n7aNtADNtG2n7aNtADNtG2n7aNtADNtG2n7aNtADNtG2n7aNtADNtG2n7aNtADNtG2n7aNtADNtG2n7aNtADNtG2n7aNtADNtG2n7aNtADNtG2n7aNtADNtG2n7aNtADNtG2n7aNtADNtG2n7aNtADNtG2n7aNtADNtG2n7aNtADNtG2n7aNtADNtG2n7aNtADNtG2n7aNtADNtG2n7aNtADNtG2n7aNtADNtG2n7aNtADsGjBp+DRg0AMwaMGn4NGDQAzBowafg0YNADMGjBp+DRg0AMwaMGn4NGDQAzBowafg0YNADMGjBp+DRg0AMwaMGn4NGDQAzBowafg0YNADMGjBp+DRg0AMwaMGn4NGDQAzBowafg0YNADMGjBp+DRg0AMwaMGn4NGDQAzBowafg0YNADMGjBp+DRg0AMwaMGn4NGDQAzBowafg0YNADMGjBp+DRg0AMwaMGn4NGDQAzBowafg0YNADMGjBp+DRg0AMwaMGn4NGDQAzBowafg0YNADMGjBp+DRg0AMwaMGn4NGDQAzBowafg0YNADMGjBp+DRg0AMwaMGn4NGDQAzBowafg0YNADMGjBp+DRg0AMwaMGn4NGDQAzBowafg0YNADMGjBp+DRg0AMwaMGn4NGDQAzBowafg0YNADMGjBp+DRg0AMwaMGn4NGDQAzBowafg0YNADMGjBp+DRg0AMwaMGn4NGDQAzBowafg0YNADMGjBp+DRg0AMwaMGn4NGDQAzBowafg0YNADMGjBp+DRg0AMwaMGn4NGDQAzBowafg0YNADMGjBp+DRg0AMwaMGn4NGDQAzBowafg0YNADMGjBp+DRg0AMwaMGn4NGDQAzBowafg0YNADMGjBp+DRg0AMwaMGn4NGDQAzBowafg0YNADMGjBp+DRg0AMwaMGn4NGDQAzBowafg0YNADMGjBp+DRg0AMwaMGn4NGDQAzBowafg0YNADMGjBp+DRg0AMwaMGn4NGDQAzBowafg0YNADMGjBp+DRg0AMwaMGn4NGDQAzBowafg0YNADMGjBp+DRg0AMwaMGn4NGDQAzBowafg0YNADMGjBp+DRg0AMwaMGn4NGDQAzBowafg0YNADsGjBp+KMUAMwaMGn4oxQAzBowafijFADMGjBp+KMUAMwaMGn4oxQAzBowafijFADMGjBp+KMUAMwaMGn4oxQAzBowafijFADMGjBp+KMUAMwaMGn4oxQAzBowafijFADMGjBp+KMUAMwaMGn4oxQAzBowafijFADMGjBp+KMUAMwaMGn4oxQAzBowafijFADMGjBp+KMUAMwaMGn4oxQAzBowafijFADMGjBp+KMUAMwaMGn4oxQAzBowafijFADMGjBp+KMUAMwaMGn4oxQAzBowafijFADMGjBp+KMUAMwaMGn4oxQAzBowafijFADMGjBp+KMUAMwaMGn4oxQAzBowafijFADMGjBp+KMUAMwaMGn4oxQAzBowafijFADMGjBp+KMUAMwaMGn4oxQAzBowafijFADMGjBp+KMUAMwaMGn4oxQAzBowafijFADMGjBp+KMUAMwaMGn4oxQAzBowafijFADMGjBp+KMUAMwaMGn4oxQAzBowafijFADMGjBp+KMUAMwaMGn4oxQAzBowafijFADMGjBp+KMUAMwaMGn4oxQAzBowafijFADMGjBp+KMUAMwaMGn4oxQAzBowafijFADMGjBp+KMUAMwaMGn4oxQAzBowafijFADMGjBp+KMUAMwaMGn4oxQAzBowafijFADMGjBp+KMUAMwaMGn4oxQAzBowafijFADMGjBp+KMUAMwaMGn4oxQAzBowafijFADMGjBp+KMUAMwaMGn4oxQAzBowafijFADMGjBp+KMUAMwaMGn4oxQAzBowafijFADsUYp+KMUAMxRin4oxQAzFGKfijFADMUYp+KMUAMxRin4oxQAzFGKfijFADMUYp+KMUAMxRin4oxQAzFGKfijFADMUYp+KMUAMxRin4oxQAzFGKfijFADMUYp+KMUAMxRin4oxQAzFGKfijFADMUYp+KMUAMxRin4oxQAzFGKfijFADMUYp+KMUAMxRin4oxQAzFGKfijFADMUYp+KMUAMxRin4oxQAzFGKfijFADMUYp+KMUAMxRin4oxQAzFGKfijFADMUYp+KMUAMxRin4oxQAzFGKfijFADMUYp+KMUAMxRin4oxQAzFGKfijFADMUYp+KMUAMxRin4oxQAzFGKfijFADMUYp+KMUAMxRin4oxQAzFGKfijFADMUYp+KMUAMxRin4oxQAzFGKfijFADMUYp+KMUAMxRin4oxQAzFGKfijFADMUYp+KMUAMxRin4oxQAzFGKfijFADMUYp+KMUAMxRin4oxQAzFGKfijFADMUYp+KMUAMxRin4oxQAzFGKfijFADMUYp+KMUAMxRin4oxQAzFGKfijFADMUYp+KMUAMxRin4oxQAzFGKfijFADMUYp+KMUAMxRin4oxQAzFGKfijFADMUYp+KMUAMxRin4oxQAzFGKfijFADMUYp+KMUAMxRin4oxQAzFGKfijFADMUYp+KMUAMxRin4oxQAzFGKfijFADMUYp+KMUAMxRin4oxQAzFGKfijFADqKfRQAyin0UAMop9FADKKfRQAyin0UAMop9FADKKfRQAyin0UAMop9FADKKfRQAyin0UAMop9FADKKfRQAyin0UAMop9FADKKfRQAyin0UAMop9FADKKfRQAyin0UAMop9FADKKfRQAyin0UAMop9FADKKfRQAyin0UAMop9FADKKfRQAyin0UAMop9FADKKfRQAyin0UAMop9FADKKfRQAyin0UAMop9FADKKfRQAyin0UAMop9FADKKfRQAyin0UAMop9FADKKfRQAyin0UAMop9FADKKfRQAyin0UAMop9FADKKfRQAyin0UAMop9FADKKfRQAyin0UAMop9FADKKfRQAyin0UAMop9FADKKfRQAyin0UAMop9FADKKfRQAyin0UAMop9FADKKfRQAyin0UAMop9FADKKfRQAyin0UAMop9FADKKfRQAyin0UAMop9FADKKfRQAyin0UAMop9FAD6KdRQA2inUUANop1FADaKdRQA2inUUANop1FADaKdRQA2inUUANop1FADaKdRQA2inUUANop1FADaKdRQA2inUUANop1FADaKdRQA2inUUANop1FADaKdRQA2inUUANop1FADaKdRQA2inUUANop1FADaKdRQA2inUUANop1FADaKdRQA2inUUANop1FADaKdRQA2inUUANop1FADaKdRQA2inUUANop1FADaKdRQA2inUUANop1FADaKdRQA2inUUANop1FADaKdRQA2inUUANop1FADaKdRQA2inUUANop1FADaKdRQA2inUUANop1FADaKdRQA2inUUANop1FADaKdRQA2inUUANop1FADaKdRQA2inUUANop1FADaKdRQA2inUUANop1FADaKdRQA2inUUANop1FADaKdRQA2inUUANop1FADaKdRQA2inUUANop1FADaKdRQA2inUUANop1FAD6KdijFADaKdijFADaKdijFADaKdijFADaKdijFADaKdijFADaKdijFADaKdijFADaKdijFADaKdijFADaKdijFADaKdijFADaKdijFADaKdijFADaKdijFADaKdijFADaKdijFADaKdijFADaKdijFADaKdijFADaKdijFADaKdijFADaKdijFADaKdijFADaKdijFADaKdijFADaKdijFADaKdijFADaKdijFADaKdijFADaKdijFADaKdijFADaKdijFADaKdijFADaKdijFADaKdijFADaKdijFADaKdijFADaKdijFADaKdijFADaKdijFADaKdijFADaKdijFADaKdijFADaKdijFADaKdijFADaKdijFADaKdijFADaKdijFADaKdijFADaKdijFADaKdijFADaKdijFADaKdijFADaKdijFADaKdijFADaKdijFADaKdijFADaKdijFADaKdijFADaKdijFADaKdijFADaKdijFADaKdijFADaKdijFADaKdijFADaKdijFADaKdijFADaKdijFADaKdijFADaKdijFADaKdijFADaKdijFADaKdijFADaKdijFAD8UYp+KMUAMxRin4oxQAzFGKfijFADMUYp+KMUAMxRin4oxQAzFGKfijFADMUYp+KMUAMxRin4oxQAzFGKfijFADMUYp+KMUAMxRin4oxQAzFGKfijFADMUYp+KMUAMxRin4oxQAzFGKfijFADMUYp+KMUAMxRin4oxQAzFGKfijFADMUYp+KMUAMxRin4oxQAzFGKfijFADMUYp+KMUAMxRin4oxQAzFGKfijFADMUYp+KMUAMxRin4oxQAzFGKfijFADMUYp+KMUAMxRin4oxQAzFGKfijFADMUYp+KMUAMxRin4oxQAzFGKfijFADMUYp+KMUAMxRin4oxQAzFGKfijFADMUYp+KMUAMxRin4oxQAzFGKfijFADMUYp+KMUAMxRin4oxQAzFGKfijFADMUYp+KMUAMxRin4oxQAzFGKfijFADMUYp+KMUAMxRin4oxQAzFGKfijFADMUYp+KMUAMxRin4oxQAzFGKfijFADMUYp+KMUAMxRin4oxQAzFGKfijFADMUYp+KMUAMxRin4oxQAzFGKfijFADMUYp+KMUAMxRin4oxQAzFGKfijFADMUYp+KMUAMxRin4oxQAzFGKfijFADMUYp+KMUAMxRin4oxQAzFGKfijFADMUYp+KMUAMxRin4oxQAzFGKfijFADMUYp+KMUAMxRin4oxQAzFGKfijFADMUYp+KMUAMxRin4oxQAzFGKfijFADsCjAp+BRgUAMwKMCn4FGBQAzAowKfgUYFADMCjAp+BRgUAMwKMCn4FGBQAzAowKfgUYFADMCjAp+BRgUAMwKMCn4FGBQAzAowKfgUYFADMCjAp+BRgUAMwKMCn4FGBQAzAowKfgUYFADMCjAp+BRgUAMwKMCn4FGBQAzAowKfgUYFADMCjAp+BRgUAMwKMCn4FGBQAzAowKfgUYFADMCjAp+BRgUAMwKMCn4FGBQAzAowKfgUYFADMCjAp+BRgUAMwKMCn4FGBQAzAowKfgUYFADMCjAp+BRgUAMwKMCn4FGBQAzAowKfgUYFADMCjAp+BRgUAMwKMCn4FGBQAzAowKfgUYFADMCjAp+BRgUAMwKMCn4FGBQAzAowKfgUYFADMCjAp+BRgUAMwKMCn4FGBQAzAowKfgUYFADMCjAp+BRgUAMwKMCn4FGBQAzAowKfgUYFADMCjAp+BRgUAMwKMCn4FGBQAzAowKfgUYFADMCjAp+BRgUAMwKMCn4FGBQAzAowKfgUYFADMCjAp+BRgUAMwKMCn4FGBQAzAowKfgUYFADMCjAp+BRgUAMwKMCn4FGBQAzAowKfgUYFADMCjAp+BRgUAMwKMCn4FGBQAzAowKfgUYFADMCjAp+BRgUAMwKMCn4FGBQAzAowKfgUYFADMCjAp+BRgUAMwKMCn4FGBQAzAowKfgUYFADMCjAp+BRgUAMwKMCn4FGBQAzAowKfgUYFADMCjAp+BRgUAMwKMCn4FGBQAzAowKfgUYFADMCjAp+BRgUAMwKMCn4FGBQAzAowKfgUYFADMCjAp+BRgUAMwKMCn4FGBQAzAowKfgUYFADMCjAp+BRgUAMwKMCn4FGBQAzAowKfgUYFADsCjAp+2jbQAzAowKfto20AMwKMCn7aNtADMCjAp+2jbQAzAowKfto20AMwKMCn7aNtADMCjAp+2jbQAzAowKfto20AMwKMCn7aNtADMCjAp+2jbQAzAowKfto20AMwKMCn7aNtADMCjAp+2jbQAzAowKfto20AMwKMCn7aNtADMCjAp+2jbQAzAowKfto20AMwKMCn7aNtADMCjAp+2jbQAzAowKfto20AMwKMCn7aNtADMCjAp+2jbQAzAowKfto20AMwKMCn7aNtADMCjAp+2jbQAzAowKfto20AMwKMCn7aNtADMCjAp+2jbQAzAowKfto20AMwKMCn7aNtADMCjAp+2jbQAzAowKfto20AMwKMCn7aNtADMCjAp+2jbQAzAowKfto20AMwKMCn7aNtADMCjAp+2jbQAzAowKfto20AMwKMCn7aNooAZgUYFP2ijAoAZgUYFPwKMCgBmBRgU/bRigBmBRgU/bRgUAMwKMCn7aTbQA3AowKftowKAGYFGBT8CjAoAZgUYFP20baAGYFGBTttG2gBuBRgU/bSbaAG4FGBT8CjAoAZgUYFPwKMCgBmBRgU/bRtoAZgUYFO20u2gBmBRgU/bRtFADMCjAp+BRtoAZgUYFPwKNtADMCjAp+BRgUAMwKMCn7aMCgBmBRgU/bRtoAZgUYFP20YFADMCjAp+BRgUAMwKMCn7aMCgBmBRgU/AowKAGYFGBT9tGKAGYFGBTttLigBmBRgU/AowKAGYFGBT8UYoAZgUYFO20baAG4FGBTttLtoAZgUYFP20m2gBuBRgU/bRgUAMwKMCn7aNtADMCjAp22jbQA3AowKdto20ANwKMCn4oxQA7bRtp+2jbQAzbRtp+2jbQAzbRtp+2jbQAzbRtp+2jbQAzbRtp+2jbQAzbRtp+2jbQAzbRtp+2jbQAzbRtp+2jbQAzbRtp+2jbQAzbRtp+2jbQAzbRtp+2jbQAzbRtp+2jbQAzbRtp+2jbQAzbRtp+2jbQAzbRtp+2jbQAzbRtp+2jbQAzbRtp+2jbQAzbRtp+2jbQAzbRtp+2jbQAzbRtp+2jbQAzbRtp+2jbQAzbRtp+2jbQAzbRtp+2jbQAzbRtp+2jbQAzbRtp+2jbQAzbRtp+2jbQAzbRtp+2jbQAzbRtp+2jbQAzbRtp+2jbQAzbRtp+2jbQAzbRtp+2jbQAzbRtp+2jbQAzbRtp+2jbQAzbRtp+2jbQAzbRtp+2jbQAzbRtp+2jbQAzbRtp+2jbQAzbS7RTttG2gBm2jbT9tG2gBm2jbT9tGKAGYFH4U7HtRigBvB9qOBT8DHNG0fWgBnB9qMCnbfalwKAGbaNtOx7UY9qAG4x2zRinYFGPyoAbto20/H40YFADMY96MZp2Pwox+VADcY96MZp+KTHtQA3bRtp2PWjFADcYoxn2p2PajHtQA3bRtp2Pwox+NADcYoxn2p2PajHtQA3bRtp2PajHtQA32xRjHbNOxS4/GgBmM0badj2ox7UAN20badj2ox7UAN6dqNtOx7UY9qAG9O2aOvbFPwKMCgBm2jGKfijA9aAGYz7Ubadj8aMUANxjtmjFPwPWkIA70ANxj3o209cNnBP5UYHv9aAGYx70bc07jPJ/KjKj+ID6mgBNtG2jcp/5aIf+BAf1p6oG6SJj/eB/rQBHjHvRjNWRZSMfl2H/AIGKeNMmJwDH/wB9igCptpNtaA0a4Yfei/7+CnroU7fxwj6yigDMxij8K0joVwP44Cf+uwqpqcMWjLuvru2tUHVpJhQBBjPbFGAK5y9+J3hGwJV9aSZx1W3iZ/1FZMvxp0AEi3ttSuD6rEFB/OgDudoowK8/PxktnOIdBv5T7uoprfF6XaSnhe+bH/TQf4UAehYoxn2rzsfF+5PXwpfgeocH+lKfjGiH954e1FR3IwaAPQ9tG2vPU+NukjibTtQiPpsB/lU8fxs8NH773kJ77rduKAO720Yz2xXHwfF/wlP01YJ/10jZa0rfx/4cuwPK1i1bPrIB/OgDex7Ubaqwaxp90AYb63kz/dlU/wBatB1YZVlb6MKADHtRjHvTwAff6UmPagBuM0Yz2p2PalwKAHbaNtP20baAGbaNtP20baAGbaNtP20baAGbaNtP20baAGbaNtP20baAGbaNtP20baAGbaNtP20baAGbaNtP20baAGbaNtP20baAGbaNtP20baAGbaNtP20baAGbaNtP20baAGbaNtP20baAGbaNtP20baAGbaNtP20baAGbaNtP20baAGbaNtP20baAGbaNtP20baAGbaNtP20baAGbaNtP20baAGbaNtP20baAGbaNtP20baAGbaNtP20baAGbaNtP20baAGbaNtP20baAGbaNtP20baAGbaNtP20baAGbaNtP20baAGbaNtP20baAGbaNtP20baAGbaNtP20baAGbaNtP20baAGbaNtP20baAGbaNtP20baAGbaNtP20baAGbaNtP20baAGbaNtP20baAGbaUCnbaNtADcUYxTsUmDQA3GaAtOxRigBuPegYHenYoxQA0gGjbjmnY9qACepoAbwaOKcVwfWjHtQA3HvRj3p4QH2pCvPSgBuB60beKeEB9qCmB97PtQAzA9aOB/wDqp2PajHtQA3g0YHrTse1GPagBuBRtp2PajB/CgBu3NG3FOwe3FKEyOTzQAzHvRwKdj2ox7UANwPWjA9adj2ox7UAN20Y96dg/hRj2oAbx0ox707HtRj2oAbx0owPWnY9qMe1ADeOlGPenY9qMe1ADeOlG3NOx7UYPbigBuMd6ODTsDGTnPuKxfG/iuw8BaQL/AFQXPz48m2toS88zdlVR796ANjHTjJPTiua8RfEXw54UyupapDFKBkwxne/5DmvnvxR8RPih8ULj7JpdlD4M0qdykdteXyW9zOPcHLk+yrXUeCv2OtR1iL7V4h8ValFIcbrbQdDnkfB7GacAZ9wDQK6Oh1H9pDR4S32KwuLlR/HNiNfzrmbz9p+TzPLhtLGFz0R5i7fkK9h0f9knwLoKh38BeIfFsvH73XtUjRMjqdnmKAD6ba7fSbA+C4lTQ/hf4b0JlPDLfQqR6f6uIn9aBcyW5856X8UPiF4o2HSPD99dJIcI9tpcpT/vpgBXX6Z4Z+NusjeNJ+xoTybuSCLH4ZJ/SvZZvHPjxlG3TtBtyfvHdcT7fyC5rl9T+JnjyyZ1bVdCi9PL02QkfnLQT7SPcy9N+EHxWuhuvde0qxz2VnlI/AIBXVWPwU8SmFTeeMtsn8SwWCkfgWb+lee6j8ZvHkCtu8U2MJzgGPTYx/6ETWXdfFf4nZIHihXBHBSztF/pmgPaR7ntsPwUUqouvEmrzkddjRxg/kv9av23wd0aEjzJr+5x/wA9rxufyxXzVd/FL4oKT/xVUy5/2bYY/JazJfir8VAOPFlyv/gP/wDE0E+1h3Prdfhb4cVt39nhj/tzyN/NquJ4C0KNQo0m0IH96IE/ma+ND8XPipGDjxZcOfrB/wDE1CPjH8XQcr4lmb6m35/SgPaw7n2zH4R0qE5TTbRD7QL/AIVZXQ7VPu20I+ka18Pn44fGGEj/AIqAkdw0duf6VKn7RHxht+V1OOcj+/ZxMD+QoD2sO59wppqR/dRV+gAp32L2r4Y1L9pr41MifZ7u3tmHLE6MsgP+FVLf9rf40aawN1caJdDuLjSXj/8AQWoK9pF9T7y+xe1VtSlt9Js5Lm6kEUKdWP6Aepr4zsP23fifAYxdeF/DF6p/iilniP65rqPCHx21742ePrHSdY8PfYNI/wCWosbosETHzHPHU8Z6gdKClJPRHZeL/Hvib4gXsujeCNHa7SNtst64AihP+0543D+6Kz9L/ZY1fW5PtfinXvNuH5ZI8ybfp0Fe2Xni7wz8OfDUlxMbbRdEsk68BV9sdST7ZJr5B+Mv7fF/cyy2XhCI6VZsSqXTR+ZczD1Vf4Pago+gLf4B+B/CNsJdVuv3ajJa8uFhj/p/Os+fx/8ABXwkxVL7S5ZF4Igja5/XBFfnnr3j7xN4uu5bvU72Z2c5869maaT8QThfwrnptbiBKS391dHusOQufbFBPMj9Grn9qX4W6XkWtvPJ7w2KoD/30RWbN+2h4FgGIdKv5D6FYk/9mr88ZNTtkUAWLyA955MH+dNbXYLcEra2kRH9591AuePc/QYftveEeg0W7+nmx06L9tbwTMSJtFvV9ceU39RX55t4szGXW1tmUH7yoSK0otUiurGOR7ZEaReir0oBTi9EfoEn7XPwyu8i50q6XP8AftIn/k1WY/2g/gpqIzPZxRluvm6Vn+QNfnlJfWyxti2QsBwW4GfeqTaiOi26DPXZcY/Q0DclHc/RseM/2f8AXyPNfTos/wB62lh/kBS/8If8BNdYeRqWmIW6bb1kI/76NfnGuoyxZKpcqAMjy5s4/WkbWrjAb7RfJ7sgagFKL6n6PP8As1/DHWFzpviOSJjypg1GNwPwqCX9kt4136P4+vYSPuh1DAfiGr85x4tv7Z/3d2QB/E0RTP4itGx+MHiXTG/0XVbmHZziK7kXA/E4oDmR98XPwD+LWjgvpnjCz1ML92ObKk/mMfrWPeWHxy8Mn/SfDVvrKLyTasrZH/ATXyPp37Vnj/T5I/J1/UHUd2kWX9DXaaV+3d44sHHnXwulX/nrCy/qpxQUe1SfHzW9BmMXiDwXfWZXhmVSAPzFammftLeDbxglxNcafJnB+0RHH5ivK7b9vK91mJYdV0+1vE74kVzn/dYVg618Z/A/i1d1zpCWczcE+VtX8xxQB9obaNtO20baAG7aNtO20baAG7aNtO20baAG7aNtO20baAG7aNtO20baAG7aNtO20baAG7aNtO20baAG7aNtO20baAG7aNtO20baAG7aNtO20baAG7aNtO20baAG7aNtO20baAG7aNtO20baAG7aNtO20baAG7aNtO20baAG7aNtO20baAG7aNtO20baAG7aNtO20baAG7aNtO20baAG7aNtO20baAG7aNtO20baAG7aNtO20baAG7aNtO20baAG7aNtO20baAG7aNtO20baAG7aNtO20baAG7aNtO20baAG7aNtO20baAG7aNtO20baAG7aNtO20baAG7aNtO20baAG7aNtO20baAG7aNtO20baAG7aNtO20baAG7aNtO20baAG7aNtO20baAG7aNtO20baAG7aNtO20bTQA3bRtp2KNtADdtG2nYo20AM20u2nYo20AN20m2n7aAtADNvNLtp22jbQAwr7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0NPXX5gP9Ya17b4Wa5dfdspifQIa2LL4D+Jr0jZp9xz/ANMzQByq+Iph/wAtGxViPxPMP+Wh/Ou/s/2WvF96RtsJl+qVuWn7GHjK7Uf6MVz60AfsLto20/bRtoAZto20/bRtoAZto20/bRtoAZto20/bRtoAZto20/bRtoAZto20/bRtoAZto20/bRtoAZto20/bRtoAZto20/bRtoAZto20/bRtoAZto20/bRtoAZto20/bRtoAZto20/bRtoAZto20/bRtoAZto20/bRtoAZto20/bRtoAZto20/bRtoAZto20/bRtoAZto20/bRtoAZto20/bRtoAZto20/bRtoAZto20/bRtoAZto20/bRtoAZto20/bRtoAZto20/bRtoAZto20/bRtoAZto20/bRtoAZto20/bRtoAZto20/bRtoAZto20/bRtoAZto20/bRtoAZto20/bRtoAZto20/bRtoAZto20/bRtoAZto20/bRtoAZto20/bRtoAZto20/bRtoAZto20/bSHigBu2jbS7gKaZVFAC7aNtRPdqo6E1Wl1RYx0oAvYo21g3PilIB0H51hX/wASY7UHgZFAHdleKNuK8d1P42fZgQiDP0rjtX/aJvoA3lBR9RQB9JfjXJfE74WeFvi74an0LxZpdvqlhJyvmcPE3ZkbqpHtXyv4h/aa8RruEFwkY9hXnmuftEeNLvcE1qaEH/nnxQBxfx0/4JmeJfCc9xqHw+v4vE2l8uLC4cR3cY9B2f8AnXx54n8E6/4MvpLTXdHvdKuUOGS6hZP1PBr6u8QfFDxjqe8SeJtTAPZJyv8AKvMvE9leeJP+QnqV7f8AOQLmZnA/OgDwOivTLjwDZL0Q/gaoyeCbVOit+JoA4GprW1lvJliiXc5OOTgfma7F/CNuvRDUTeGok6Jj39KAPb/gN8FPhhZXVtrHxL8W2d0iEONCspMq3tLIP5CvvHSf2wfhb4X0m20zRrmystPtUEcNtbLtRFHQAV+Tp0RUztyPxpp011HDkfnQB+sNx+3P4KQER38R+grHu/28fCyfcvFP0Wvy1awlA4cn8TTDZyg8uQfxoA/TO8/b50UEiOV2+mBXPah+37at/qVc+5fFfnU1tMozvb86YYZsYLN+dAH3pf8A7e902fKgH1MhrmdR/bw1qXPlxxr/AMCzXxc0UwPGRTfKmz/jQB9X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jBp2KMUANwaMGnYoxQA3BowadijFADcGjBp2KMUANwaMGnYoxQA3BowadijFADcGk2+1PxRigBm32o2+1PxRigBm32pNg9KkxRigCPZ7UbB6VJijFAEflj0o8selSYoxQBH5Y9KPKHpUmKMUAReSvpR5K+lS4oxQBF5C+lHkL/dqXFGKAIvIX+7SeQv92psUYoAh8hf7tH2dP7tTYoxQBB9nQ/w0fZk/u1PijFAEH2ZP7tH2aP8AuVPijFAEH2aP+4KPs0f9yp8UYoAg+zJ/do+zRn+AVPijFAEP2dP7go+zp/cFTYoxQBD9nT+6KXyV/uipcUYoAj8sD+EUuwegp+KMUAM2ewo2+1PxRigBuKTb7U/FGKAGbfajb7U/FGKAG4NJt9qfijFADcGjBp2KMUANwaMGnYoxQA3BowadijFADcGk2+1PxRigBuDRg07FGKAG4NGDTsUYoAbg0YNOxRigBu2jbTsUYoAbg0YNOxRigBuDRg07FGKAG4NGDTsUYoAbg0YNOxRigBuDRt9qdijFADcGjBp2KMUAM2+1GKfijFADcGjBp2KMUAPxRinYoxQA3FGKdijFADcUYp2KMUANxRinYoxQA3FGKdijFADcUYp2KMUANxRinYoxQA3FGKdijFADcUYp2KMUANxRinYoxQA3FGKdijFADcUYp2KMUANxRinYoxQA3FGKdijFADcUYp2KMUANxRinYoxQA3FGKdijFADcUYp2KMUANxRinYoxQA3FGKdijFADcUYp2KMUANxRinYoxQA3FGKdijFADcUYp2KMUANxRinYoxQA3FGKdijFADcUYp2KMUANxRinYoxQA3FGKdijFADcUYp2KMUANxRinYoxQA3FGKdijFADcUYp2KMUANxRinYoxQA3FGKdijFADcUYp2KMUANxRinYoxQA3FGKdijFADcUYp2KMUANxRinYoxQA3FGKdijFADcUYp2KMUANxRinYoxQA3FGKdijFADcUYp2KMUANxRinYoxQA3FGKdijFADcUYp2KMUANxRinYoxQA3FGKdijFADcUYp2KMUANxRinYoxQA3FGKdijFADcUYp2KMUANxRinYoxQA3FGKdijFADcUYp2KMUANxRinYoxQA3FGKdijFADcUYp2KMUANxRinYoxQA3FGKdijFADcUYp2KMUANxRinYoxQA3FGKdijFADcUYp2KMUANxRinYoxQA3FGKdijFADcUYp2KMUANxRinYoxQA3FGKdijFADcUYp2KMUANxRinYoxQA3FGKdijFADcUYp2KMUAPop1FADaKdRQA2inUUANop1FADaKdRQA2inUUANop1FADaKdRQA2inUUANop1FADaKdRQA2inUUANop1FADaKdRQA2inUUANop1FADaKdRQA2inUUANop1FADaKdRQA2inUUANop1FADaKdRQA2inUUANop1FADaKdRQA2inUUANop1FADaKdRQA2inUUANop1FADaKdRQA2inUUANop1FADaKdRQA2inUUANop1FADaKdRQA2inUUANop1FADaKdRQA2inUUANop1FADaKdRQA2inUUANop1FADaKdRQA2inUUANop1FADaKdRQA2inUUANop1FADaKdRQA2inUUANop1FADaKdRQA2inUUANop1FADaKdRQA2inUUANop1FADaKdRQA2inUUANop1FADaKdRQA2inUUANop1FADaKdRQA2inUUANop1FADaKdRQA2inUUANop1FADaKdRQA2inUUAPop9FADKKfRQAyin0UAMop9FADKKfRQAyin0UAMop9FADKKfRQAyin0UAMop9FADKKfRQAyin0UAMop9FADKKfRQAyin0UAMop9FADKKfRQAyin0UAMop9FADKKfRQAyin0UAMop9FADKKfRQAyin0UAMop9FADKKfRQAyin0UAMop9FADKKfRQAyin0UAMop9FADKKfRQAyin0UAMop9FADKKfRQAyin0UAMop9FADKKfRQAyin0UAMop9FADKKfRQAyin0UAMop9FADKKfRQAyin0UAMop9FADKKfRQAyin0UAMop9FADKKfRQAyin0UAMop9FADKKfRQAyin0UAMop9FADKKfRQAyin0UAMop9FADKKfRQAyin0UAMop9FADKKfRQAyin0UAMop9FADKKfRQAyin0UAMop9FADKKfRQAyin0UAMop9FADKKfRQAyin0UAMop9FADKKfRQAyin0UAOooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigD//2Q=="


// nume ușor de înțeles și iconiță; ordinea de aici e ordinea de pe ecran
private let ecus: [(address: String, title: String, icon: String)] = [
    ("12", "Motor", "engine.combustion"), ("18", "Transmisie", "gearshift.layout.sixspeed"),
    ("60", "Bord", "gauge.with.needle"), ("29", "Frâne", "exclamationmark.circle"),
    ("01", "Airbag", "figure.seated.seatbelt"), ("30", "Direcție", "steeringwheel"),
    ("63", "Unitate media", "music.note.tv"), ("40", "Caroserie", "car.side"),
    ("78", "Climatizare", "snowflake"), ("43", "Far stânga", "headlight.low.beam"),
    ("44", "Far dreapta", "headlight.low.beam"), ("72", "Spate", "lightbulb"),
    ("61", "Telematică", "antenna.radiowaves.left.and.right"), ("67", "Controler", "dial.medium"),
    ("5E", "Selector", "arrow.up.and.down"), ("1C", "Șasiu", "gyroscope"),
    ("10", "Gateway", "network"), ("35", "Telefon", "phone"), ("0D", "Hayon", "car.rear")
]

private func ecu(_ a: String) -> (title: String, icon: String) {
    ecus.first { $0.address == a }.map { ($0.title, $0.icon) } ?? ("Modul", "cpu")
}

private let softFill = Color(.secondarySystemBackground)
private let cardGray = LinearGradient(colors: [Color(.systemGray2), Color(.systemGray5)], startPoint: .top, endPoint: .bottom)
private let darkRed = Color(red: 0.7, green: 0.15, blue: 0.11)

private func rgb(_ hex: UInt32) -> Color {
    Color(red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
}

// o căsuță din arbore: nume, adresă ("" = necunoscută), colț stânga-sus și lățime
private struct Node: Identifiable {
    let name: String
    let address: String
    let x: CGFloat
    let y: CGFloat
    let w: CGFloat
    var id: String { name }
    init(_ name: String, _ address: String, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat) {
        self.name = name; self.address = address; self.x = x; self.y = y; self.w = w
    }
}

private struct TreeLayout {
    let size: CGSize
    let bar: CGFloat
    let box: CGFloat
    let buses: [(color: UInt32, path: String)]
    let nodes: [Node]
}

private let tallTree = TreeLayout(
    size: CGSize(width: 360, height: 410), bar: 40, box: 24,
    buses: [
        (0x4a6fd0, "M42 40 V80"),
        (0x888888, "M95 40 V194 M95 92 H103 M95 126 H103 M95 160 H103 M95 194 H103 M95 126 H88"),
        (0x888888, "M185 40 V160 M185 92 H193 M185 126 H193 M185 160 H193"),
        (0xd9a63a, "M278 40 V160 H286 M278 92 H286"),
        (0xd9a63a, "M4 40 V262 H90 V390 H98 M90 310 H98 M90 350 H98 M90 328 H80"),
        (0x4a6fd0, "M352 40 V92 H342"),
        (0x4a9a4a, "M294 66 H348 V190 H294 V66"),
        (0x4a9a4a, "M166 310 H170 V390 H166 M166 350 H170"),
        (0xc0455f, "M180 40 V66 H356 V252 H180 V310 H166"),
        (0xc0455f, "M262 252 V390 H270 M254 340 H270")
    ],
    nodes: [
        Node("ZGM", "10", 104, 8, 60), Node("FEM", "40", 196, 8, 60),
        Node("TRSVC", "", 14, 80, 56), Node("FLEL", "43", 34, 114, 54),
        Node("FLER", "44", 103, 80, 58), Node("HKL", "0D", 103, 114, 58),
        Node("REM", "72", 103, 148, 58), Node("TBX", "35", 103, 182, 58),
        Node("IHKA", "78", 193, 80, 58), Node("CON", "67", 193, 114, 58), Node("TCB", "61", 193, 148, 58),
        Node("HU-H", "63", 286, 80, 56), Node("KOMBI", "60", 286, 148, 62),
        Node("ACSM", "01", 22, 316, 58), Node("DDE", "12", 98, 298, 68),
        Node("EGS", "18", 98, 338, 68), Node("GWS", "5E", 98, 378, 68),
        Node("DSC", "29", 196, 328, 58), Node("EPS", "30", 270, 328, 58), Node("ICM", "1C", 270, 378, 58)
    ])

private let wideTree = TreeLayout(
    size: CGSize(width: 440, height: 220), bar: 30, box: 18,
    buses: [
        (0x4a6fd0, "M42 30 V81 H38 M42 81 H46"), (0x4a6fd0, "M208 30 V81 H202"),
        (0x888888, "M88 30 V198 H94 M88 81 H94 M88 120 H94 M88 160 H94"),
        (0x888888, "M134 30 V160 H140 M134 81 H140 M134 105 H140"),
        (0xd9a63a, "M172 30 V120 H178 M172 81 H178"),
        (0xd9a63a, "M298 30 V143 H304 M298 81 H304 M292 105 H298 M298 120 H304"),
        (0x4a9a4a, "M188 62 H228 V140 H188 V62"),
        (0x4a9a4a, "M342 81 H346 V143 H342 M342 120 H346"),
        (0xc0455f, "M352 30 V81 H342"),
        (0xc0455f, "M400 30 V128 H404 M394 105 H406 M394 120 H400")
    ],
    nodes: [
        Node("ZGM", "10", 182, 6, 36), Node("FEM", "40", 226, 6, 36),
        Node("TRSVC", "", 0, 72, 38), Node("FLEL", "43", 46, 72, 38),
        Node("FLER", "44", 94, 72, 36), Node("HKL", "0D", 94, 111, 36),
        Node("REM", "72", 94, 151, 36), Node("TBX", "35", 94, 189, 36),
        Node("IHKA", "78", 140, 72, 36), Node("CON", "67", 140, 96, 36), Node("TCB", "61", 140, 151, 36),
        Node("HU-H", "63", 178, 72, 38), Node("KOMBI", "60", 178, 111, 38),
        Node("ACSM", "01", 254, 96, 38), Node("DDE", "12", 304, 72, 38),
        Node("EGS", "18", 304, 111, 38), Node("GWS", "5E", 304, 134, 38),
        Node("DSC", "29", 358, 96, 36), Node("EPS", "30", 404, 96, 34), Node("ICM", "1C", 404, 119, 34)
    ])

// magistralele: comenzi "Mx y", "Hx", "Vy"
private func busPath(_ text: String, _ sx: CGFloat, _ sy: CGFloat) -> Path {
    var path = Path()
    var point = CGPoint.zero
    var parts = text.split(separator: " ").makeIterator()
    while let part = parts.next() {
        let value = CGFloat(Double(part.dropFirst()) ?? 0)
        if part.hasPrefix("M") {
            point = CGPoint(x: value * sx, y: CGFloat(Double(parts.next() ?? "") ?? 0) * sy)
            path.move(to: point)
        } else {
            if part.hasPrefix("H") { point.x = value * sx } else { point.y = value * sy }
            path.addLine(to: point)
        }
    }
    return path
}

private struct ModuleTree: View {
    @ObservedObject var obd: OBD
    let layout: TreeLayout
    let sx: CGFloat
    let sy: CGFloat

    private func box(_ node: Node, _ fill: Color) -> some View {
        Text(node.name).font(.system(size: 11 * min(sx, sy), weight: .semibold)).foregroundStyle(.white)
            .frame(width: node.w * sx, height: layout.box * sy)
            .background(fill)
    }

    // gri = nescanat, roșu = nu răspunde, galben = cu erori, verde = fără erori
    private func color(_ a: String) -> Color {
        if a.isEmpty { return rgb(0x8a8a8a) }
        // roșu doar după ce adresa a fost verificată și nu a răspuns
        if !obd.found.contains(a) {
            return !obd.found.isEmpty && (Int(a, radix: 16) ?? 0) <= obd.scanned ? rgb(0x9b2c2c) : rgb(0x8a8a8a)
        }
        if obd.faulty.contains(a) { return rgb(0xb7832a) }
        return obd.counts[a] == nil ? rgb(0x8a8a8a) : rgb(0x2e6b1f)
    }

    // modulul apare după ce a fost citit; dacă nu răspunde, după ce scanarea a trecut de adresa lui
    private func visible(_ a: String) -> Bool {
        guard obd.link == .on, !obd.found.isEmpty else { return false }
        if a.isEmpty || obd.found.contains(a) { return true }
        return (Int(a, radix: 16) ?? 0) <= obd.scanned
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            rgb(0x5f8f8c).frame(width: layout.size.width * sx, height: layout.bar * sy)
            // liniile apar odată cu primul modul citit
            if obd.link == .on && !obd.found.isEmpty {
                ForEach(layout.buses.indices, id: \.self) { i in
                    busPath(layout.buses[i].path, sx, sy).stroke(rgb(layout.buses[i].color), lineWidth: 2)
                }
            }
            ForEach(layout.nodes.filter { visible($0.address) }) { node in
                if node.address.isEmpty {
                    // TRSVC: roșu deschis, ca în ISTA
                    box(node, rgb(0xf06a6a)).offset(x: node.x * sx, y: node.y * sy)
                } else {
                    NavigationLink { Faults(obd: obd, address: node.address) } label: {
                        box(node, color(node.address))
                    }
                    .buttonStyle(.plain)
                    .offset(x: node.x * sx, y: node.y * sy)
                }
            }
        }
        .frame(width: layout.size.width * sx, height: layout.size.height * sy, alignment: .topLeading)
    }
}

struct Modules: View {
    @ObservedObject var obd: OBD
    @State private var zoom: CGFloat = 1
    @GestureState private var pinch: CGFloat = 1
    @State private var askClear = false

    // module găsite care nu sunt în arbore
    private var extras: [String] {
        let known = Set(tallTree.nodes.map(\.address))
        return obd.found.filter { !known.contains($0) }.sorted()
    }

    var body: some View {
        NavigationStack {
            GeometryReader { area in tall(area.size) }
            .navigationTitle("Diagnoza")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    // VIN scurt / model / motorizare / motor; locul rămâne rezervat, ca bara să nu se miște
    private var vinLine: some View {
        let show = obd.link == .on && !obd.vin.isEmpty
        return Text(show ? "VIN.\(obd.vin.suffix(7))/F31/320d/B47" : " ")
            .font(.footnote.monospaced().bold()).textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 8)
    }

    private func tall(_ size: CGSize) -> some View {
        let scale: CGFloat = min(size.width, size.height) / tallTree.size.width
        return ScrollView {
            VStack(spacing: 12) {
                vinLine
                ModuleTree(obd: obd, layout: tallTree, sx: scale, sy: scale)
                Spacer(minLength: 0)
                legend(compact: false)
                ForEach(extras, id: \.self) { a in
                    NavigationLink("\(ecu(a).title) \(names[a] ?? a)") { Faults(obd: obd, address: a) }
                }
                Spacer(minLength: 0)
                memoryLink.font(.headline).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal)
                if let p = obd.progress {
                    VStack(spacing: 4) {
                        ProgressView(value: min(p, 1)).tint(.black)
                        Text("\(Int(p * 100))%").font(.headline)
                    }
                    .padding(.horizontal)
                }
                if !obd.clearResult.isEmpty { Text(obd.clearResult).font(.footnote).padding(.horizontal) }
                startButton
            }
            .padding(.vertical)
            .frame(minHeight: size.height)
        }
    }

    // totalul erorilor din modulele scanate; atingerea deschide lista
    private var memoryLink: some View {
        let total: String = obd.counts.isEmpty ? "--" : String(obd.counts.values.reduce(0, +))
        return NavigationLink { FaultList(obd: obd) } label: {
            HStack(spacing: 6) {
                Text("Memorie erori")
                Text(total).bold()
                Image(systemName: "chevron.right").font(.caption)
            }
        }
        .buttonStyle(.plain)
    }

    private func legendItem(_ name: String, _ hex: UInt32) -> some View {
        HStack(spacing: 4) {
            Circle().fill(rgb(hex)).frame(width: 10, height: 10)
            Text(name).lineLimit(1).minimumScaleFactor(0.7)
        }
    }

    @ViewBuilder
    private func legend(compact: Bool) -> some View {
        if compact {
            HStack(spacing: 10) {
                memoryLink
                Spacer()
                legendItem("fără erori", 0x2e6b1f)
                legendItem("cu erori", 0xb7832a)
                legendItem("nu răspunde", 0x9b2c2c)
                legendItem("progr. întreruptă", 0x4a6fd0)
            }
            .font(.caption).padding(.horizontal, 8).padding(.bottom, 4)
        } else {
            VStack(alignment: .leading, spacing: 8) {
                LazyVGrid(columns: [GridItem(.flexible(), alignment: .leading), GridItem(.flexible(), alignment: .leading)],
                          alignment: .leading, spacing: 6) {
                    legendItem("fără erori", 0x2e6b1f)
                    legendItem("cu erori", 0xb7832a)
                    legendItem("nu răspunde", 0x9b2c2c)
                    legendItem("programare întreruptă", 0x4a6fd0)
                }
                .font(.footnote)
            }
            .padding(.horizontal)
        }
    }

    // după o citire cu erori, butonul devine "Șterge erori"
    private var canClear: Bool { obd.progress == nil && obd.canClear && !obd.faulty.isEmpty }

    private func readAll() {
        obd.clearResult = ""
        Task { await obd.scan() }
    }

    private var startButton: some View {
        VStack(spacing: 8) {
            Button {
                if obd.progress != nil { obd.cancelScan() }
                else if canClear { askClear = true }
                else { readAll() }
            } label: {
                Text(obd.progress != nil ? "Oprește" : (canClear ? "Șterge erori" : "Start"))
                    .font(.headline).foregroundStyle(.white)
                    .frame(maxWidth: .infinity).padding(.vertical, 16)
                    .background(canClear ? darkRed : .black, in: .capsule)
            }
            .disabled(obd.link != .on)
            .opacity(obd.link == .on ? 1 : 0.4)
        }
        .padding(.horizontal)
        .confirmationDialog("Ștergi erorile din toate modulele?", isPresented: $askClear, titleVisibility: .visible) {
            Button("Șterge erori", role: .destructive) { Task { await obd.clearAll() } }
            Button("Anulează", role: .cancel) {}
        }
    }
}

// tile gri deschis în degrade, cu simbol ca martorii din bord
struct Tile: View {
    let name: String
    let icon: String
    var note: String? = nil
    var noteColor = Color.secondary

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Image(icon).resizable().scaledToFit().frame(maxWidth: 42, maxHeight: 42)
            Spacer(minLength: 0)
            Text(name).font(.subheadline.bold()).foregroundStyle(.black)
                .lineLimit(2).minimumScaleFactor(0.7).multilineTextAlignment(.leading)
            if let note { Text(note).font(.caption2.bold()).foregroundStyle(noteColor) }
        }
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(LinearGradient(colors: [Color(red: 0.83, green: 0.84, blue: 0.86), .white],
                                   startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: .rect(cornerRadius: 14))
        .shadow(color: .black.opacity(0.18), radius: 3, y: 2)
    }
}

struct Service: View {
    @ObservedObject var obd: OBD

    private func header(_ t: String) -> some View {
        Text(t).font(.footnote.bold()).foregroundStyle(.secondary)
    }

    private func pair<A: View, B: View>(_ a: A, _ b: B) -> some View {
        HStack(spacing: 8) { a; b }
    }

    private func tile<D: View>(_ name: String, _ icon: String, _ destination: D) -> some View {
        NavigationLink { destination } label: { Tile(name: name, icon: icon) }.buttonStyle(.plain)
    }

    var body: some View {
        NavigationStack {
            // fără ScrollView: cele 10 tile-uri își împart înălțimea ecranului
            VStack(alignment: .leading, spacing: 6) {
                header("Motor")
                pair(tile("Injectoare", "tile_injectoare", Injectors(obd: obd)),
                     tile("Distribuție", "tile_distributie", TimingChain(obd: obd)))
                pair(tile("Test turație cilindri", "tile_turatie", CylinderSpeed(obd: obd)),
                     Tile(name: "Test compresie motor", icon: "tile_compresie", note: "În curând"))
                header("Alimentare și electric")
                pair(tile("Amorsare pompă carburant", "tile_pompa", Priming(obd: obd)),
                     tile("Test baterie IBS", "tile_baterie", Battery(obd: obd)))
                header("Transmisie și întreținere")
                pair(tile("Transmisie", "tile_transmisie", Clutches(obd: obd)),
                     tile("Resetare interval service", "tile_reset", ServiceIntervals(obd: obd)))
                header("Diverse")
                pair(tile("HU Service Manager", "tile_hu", ServiceManager(obd: obd)),
                     DocumentsRow())
            }
            .padding(.horizontal)
            .padding(.bottom, 8)
            .navigationTitle("Service")
        }
    }
}

struct Priming: View {
    @ObservedObject var obd: OBD
    @State private var ask = false
    @State private var seconds = 180

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("În rezervor: \(obd.values.fuel.map { "\($0) L" } ?? "--") (minim 15 L)").font(.headline)
                if obd.pumpLeft > 0 {
                    Text(String(format: "%d:%02d", obd.pumpLeft / 60, obd.pumpLeft % 60))
                        .font(.system(size: 56, weight: .black))
                }
                Button("Start preamorsare 3 minute") { seconds = 180; ask = true }
                    .buttonStyle(.borderedProminent).tint(.black)
                    .disabled(obd.link != .on || obd.pumpBusy)
                Button("Test 5 secunde") { seconds = 5; ask = true }
                    .buttonStyle(.bordered).tint(.black)
                    .disabled(obd.link != .on || obd.pumpBusy)
                Button("Oprește pompa") { Task { await obd.stopPump() } }
                    .buttonStyle(.borderedProminent).tint(darkRed)
                    .disabled(obd.link != .on)
                Text("Contact pus, motor oprit.").font(.footnote)
                if !obd.pumpMessage.isEmpty { Text(obd.pumpMessage).font(.footnote.bold()).foregroundStyle(darkRed) }

                VStack(alignment: .leading, spacing: 6) {
                    Text("Pașii procedurii").font(.headline)
                    Text("• Montează filtrul și strânge racordurile.")
                    Text("• Asigură mașina, selectorul în P.")
                    Text("• Contact pus, motor oprit.")
                    Text("• Etapa 1 (aplicație): Preamorsare 3 min, umple filtrul.")
                    Text("• Verifică să nu existe scurgeri.")
                    Text("• Etapa 2 (doar din ISTA): motor pornit, circa 1800 rpm, cel puțin 10 minute, aerisește pompa de înaltă presiune.")
                    Text("• Aplicația face doar etapa 1.")
                }
                .padding().frame(maxWidth: .infinity, alignment: .leading)
                .background(cardGray, in: .rect(cornerRadius: 16))

                VStack(alignment: .leading, spacing: 6) {
                    Label("ATENȚIE", systemImage: "exclamationmark.triangle.fill").font(.headline)
                    Text("• Asigură mașina să nu se poată deplasa. Selectorul în P.")
                    Text("• Rezervorul cel puțin un sfert plin, altfel pompa se poate strica.")
                    Text("• Verifică să nu curgă motorină la filtru. Fără flacără sau scântei.")
                    Text("• Dacă pompa nu se oprește, ia contactul.")
                    Text("• După înlocuirea filtrului de carburant, nu insista cu demarorul dacă motorul nu pornește.")
                }
                .foregroundStyle(darkRed).padding().frame(maxWidth: .infinity, alignment: .leading)
                .background(cardGray, in: .rect(cornerRadius: 16))
            }
            .padding()
        }
        .navigationTitle("Amorsare pompă carburant")
        .navigationBarTitleDisplayMode(.inline)
        .alert(seconds == 5 ? "Pornești pompa 5 secunde?" : "Pornești pompa 3 minute?", isPresented: $ask) {
            Button("Da, pornește") { Task { await obd.pumpStart(seconds: seconds) } }
            Button("Renunță", role: .cancel) {}
        } message: { Text("Selectorul în P, filtrul montat și strâns. Contact pus, motor OPRIT.") }

    }
}

// bara din ISTA: 0–21°, verde până la 7, galben până la 11, roșu peste; gradații la 1,75°
struct ChainGauge: View {
    let value: Double?

    var body: some View {
        HStack(spacing: 10) {
            Canvas { g, size in
                let left = 8.0, width = size.width - 16, top = 16.0, height = 36.0
                func x(_ v: Double) -> Double { left + width * v / 21 }
                func fill(_ from: Double, _ to: Double, _ color: Color) {
                    g.fill(Path(CGRect(x: x(from), y: top, width: x(to) - x(from), height: height)), with: .color(color))
                }
                fill(0, 7, Color(red: 0.13, green: 0.40, blue: 0.05))
                fill(7, 11, Color(red: 0.98, green: 0.93, blue: 0.25))
                fill(11, 21, Color(red: 0.87, green: 0.13, blue: 0.05))
                for i in 1..<12 {
                    let major = i == 4 || i == 8
                    var tick = Path()
                    tick.move(to: CGPoint(x: x(Double(i) * 1.75), y: top + (major ? 0 : height / 2)))
                    tick.addLine(to: CGPoint(x: x(Double(i) * 1.75), y: top + height))
                    g.stroke(tick, with: .color(.black), lineWidth: 1)
                }
                g.stroke(Path(CGRect(x: left, y: top, width: width, height: height)), with: .color(.gray), lineWidth: 2)
                for v in [0.0, 7, 14, 21] {
                    g.draw(Text("\(Int(v))").font(.footnote).foregroundColor(.black), at: CGPoint(x: x(v), y: top + height + 12))
                }
                if let value {
                    let p = x(min(max(abs(value), 0), 21))
                    var arrow = Path()
                    arrow.move(to: CGPoint(x: p - 10, y: top - 12))
                    arrow.addLine(to: CGPoint(x: p + 10, y: top - 12))
                    arrow.addLine(to: CGPoint(x: p + 2.5, y: top + 6))
                    arrow.addLine(to: CGPoint(x: p + 2.5, y: top + height))
                    arrow.addLine(to: CGPoint(x: p - 2.5, y: top + height))
                    arrow.addLine(to: CGPoint(x: p - 2.5, y: top + 6))
                    arrow.closeSubpath()
                    g.fill(arrow, with: .color(.black))
                }
            }
            .frame(height: 78)
            Text(value.map { String(format: "%.1f", $0) } ?? "--")
                .foregroundStyle(Color(red: 0.25, green: 0.3, blue: 0.55))
        }
        .padding(12)
        .background(.white)
        .border(.gray.opacity(0.6))
    }
}

struct TimingChain: View {
    @ObservedObject var obd: OBD
    @State private var value: Double?
    @State private var message = ""
    @State private var busy = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("Indicator de sănătate al lanțului de distribuție:").font(.headline)
                Text("Decalaj unghiular între arborele cu came și arborele cotit [° unghi arbore cotit]")
                ChainGauge(value: value)
                Button {
                    busy = true
                    Task {
                        (value, message) = await obd.chainOffset()
                        busy = false
                    }
                } label: {
                    Text(busy ? "Citesc..." : "Start")
                        .font(.headline).foregroundStyle(.white)
                        .frame(maxWidth: .infinity).padding(.vertical, 16)
                        .background(.black, in: .capsule)
                }
                .disabled(busy || obd.link != .on)
                .opacity(obd.link == .on ? 1 : 0.4)
                if !message.isEmpty { Text(message).font(.footnote).foregroundStyle(darkRed) }
                VStack(alignment: .leading, spacing: 6) {
                    Text("Detalii procedură").font(.headline)
                    Text("• Citește cu motorul PORNIT, la ralanti.")
                }
                .padding().frame(maxWidth: .infinity, alignment: .leading)
                .background(cardGray, in: .rect(cornerRadius: 16))
            }
            .padding()
        }
        .onChange(of: obd.link) { _, l in if l != .on { value = nil; message = "" } }
        .navigationTitle("Distribuție")
    }
}

// graficul din ISTA: scara -10…10 mg, bare verzi de jos, în ordinea de aprindere
private let firingOrder: [Int] = [1, 3, 4, 2]

private func gaugeY(_ v: Double) -> CGFloat {
    let top: CGFloat = 30
    let height: CGFloat = 220
    return top + height * CGFloat((10 - v) / 20)
}

private func gaugeText(_ s: String) -> Text {
    Text(s).font(.footnote).foregroundColor(.black)
}

private func drawInjectors(_ g: inout GraphicsContext, _ size: CGSize, _ values: [Double]) {
    let left: CGFloat = 34
    let step: CGFloat = (size.width - left) / 4
    let top: CGFloat = gaugeY(10)
    let bottom: CGFloat = gaugeY(-10)
    let green = Color(red: 0.13, green: 0.40, blue: 0.05)
    let dash = StrokeStyle(lineWidth: 1, dash: [2, 2])
    let scale: [Int] = [10, 4, -5, -10]
    for v in scale {
        g.draw(gaugeText(String(v)), at: CGPoint(x: 14, y: gaugeY(Double(v))))
    }
    for i in 0..<4 {
        let mid: CGFloat = left + step * (CGFloat(i) + 0.5)
        let x: CGFloat = mid - 14
        let bar = CGRect(x: x, y: top, width: 28, height: bottom - top)
        let index: Int = firingOrder[i] - 1
        var title: String = "--"
        if values.indices.contains(index) {
            let v: Double = values[index]
            let level: CGFloat = gaugeY(min(max(v, -10), 10))
            let fill = CGRect(x: x, y: level, width: 28, height: bottom - level)
            g.fill(Path(fill), with: .color(green))
            title = String(format: "%.1f", v)
        }
        g.draw(gaugeText(title), at: CGPoint(x: mid, y: 14))
        let marks: [Double] = [4, -5]
        for mark in marks {
            var line = Path()
            line.move(to: CGPoint(x: x, y: gaugeY(mark)))
            line.addLine(to: CGPoint(x: x + 28, y: gaugeY(mark)))
            g.stroke(line, with: .color(.gray), style: dash)
        }
        g.stroke(Path(bar), with: .color(.black), lineWidth: 1)
        g.draw(gaugeText(String(i + 1)), at: CGPoint(x: mid, y: bottom + 14))
    }
}

struct InjectorGauge: View {
    let values: [Double]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Canvas { g, size in
                drawInjectors(&g, size, values)
            }
            .frame(height: 275)
            Text("Corecția debitului de injecție [mg/cursă] de la regulatorul de mers lin, în ordinea de aprindere:")
            ForEach(0..<4, id: \.self) { i in Text("• \(i + 1) = cilindrul \(firingOrder[i])") }
        }
        .font(.footnote)
        .padding(12)
        .background(.white)
        .border(.gray.opacity(0.6))
    }
}

struct Injectors: View {
    @ObservedObject var obd: OBD
    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                temperatureCard("Lichid de răcire", obd.values.coolant)
                Text("Indicator pentru corecțiile de debit ale injectoarelor:").font(.headline)
                    .frame(maxWidth: .infinity, alignment: .leading)
                InjectorGauge(values: obd.injValues)
                Button {
                    if obd.injBusy { obd.stopInjectors() } else { obd.startInjectors() }
                } label: {
                    Text(obd.injBusy ? "Oprește (\(obd.testLeft) s)" : "Start")
                        .font(.headline).foregroundStyle(.white)
                        .frame(maxWidth: .infinity).padding(.vertical, 16)
                        .background(.black, in: .capsule)
                }
                .disabled(!obd.injBusy && obd.link != .on)
                .opacity(obd.link == .on ? 1 : 0.4)
                if !obd.injMessage.isEmpty { Text(obd.injMessage).font(.footnote).foregroundStyle(darkRed) }
                VStack(alignment: .leading, spacing: 6) {
                    Text("Detalii procedură").font(.headline)
                    Text("• Motorul cald (peste 80 °C), la ralanti, mașina pe loc.")
                    Text("• Oprește clima și consumatorii mari, apoi apasă Start.")
                    Text("• Testul durează 30 de secunde și se oprește singur.")
                    Text("• Valorile sunt corecția de debit (mg/cursă) făcută de regulatorul de mers lin.")
                    Text("• Plus: se adaugă motorină. Minus: se reduce.")
                    Text("• Indicatoarele sunt în ordinea de aprindere 1-3-4-2.")
                }
                .padding().frame(maxWidth: .infinity, alignment: .leading)
                .background(cardGray, in: .rect(cornerRadius: 16))
            }
            .padding()
        }
        .navigationTitle("Injectoare")
    }
}

// 4 bare, scara 600–1000 rpm, în ordinea de aprindere
struct SpeedGauge: View {
    let values: [Double]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .bottom, spacing: 8) {
                VStack {
                    Text("1000")
                    Spacer()
                    Text("800")
                    Spacer()
                    Text("600")
                }
                .frame(height: 200).padding(.bottom, 24)
                ForEach(0..<4, id: \.self) { i in
                    let value: Double? = values.indices.contains(i) ? values[i] : nil
                    VStack(spacing: 6) {
                        Text(value.map { String(format: "%.0f", $0) } ?? "--")
                        ZStack(alignment: .bottom) {
                            Color.clear
                            Color(red: 0.13, green: 0.40, blue: 0.05)
                                .frame(height: CGFloat(min(max(((value ?? 600) - 600) / 2, 0), 200)))
                        }
                        .frame(width: 32, height: 200)
                        .border(.black)
                        Text("\(i + 1)")
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            Text("Turația [rpm], în ordinea de aprindere:")
            ForEach(0..<4, id: \.self) { i in Text("• \(i + 1) = cilindrul \(firingOrder[i])") }
        }
        .font(.footnote)
        .padding(12)
        .background(.white)
        .border(.gray.opacity(0.6))
    }
}

struct CylinderSpeed: View {
    @ObservedObject var obd: OBD
    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                temperatureCard("Lichid de răcire", obd.values.coolant)
                Text("Turația la ralanti pe fiecare cilindru:").font(.headline)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Label("Testul se face cu motorul PORNIT, la ralanti.", systemImage: "engine.combustion.fill")
                    .font(.subheadline.bold()).foregroundStyle(darkRed)
                    .frame(maxWidth: .infinity, alignment: .leading)
                SpeedGauge(values: obd.speedValues)
                Button {
                    if obd.speedBusy { obd.stopInjectors() } else { obd.startSpeeds() }
                } label: {
                    Text(obd.speedBusy ? "Oprește (\(obd.testLeft) s)" : "Start")
                        .font(.headline).foregroundStyle(.white)
                        .frame(maxWidth: .infinity).padding(.vertical, 16)
                        .background(.black, in: .capsule)
                }
                .disabled(!obd.speedBusy && obd.link != .on)
                .opacity(obd.link == .on ? 1 : 0.4)
                if !obd.speedMessage.isEmpty { Text(obd.speedMessage).font(.footnote).foregroundStyle(darkRed) }
                VStack(alignment: .leading, spacing: 6) {
                    Text("Detalii procedură").font(.headline)
                    Text("• Motorul cald (peste 80 °C), la ralanti, mașina pe loc.")
                    Text("• Oprește clima și consumatorii mari, apoi apasă Start.")
                    Text("• Cât măsoară, regulatorul de ralanti este oprit, iar motorul poate merge mai neregulat.")
                    Text("• Măsurarea se oprește singură după 60 s. Nu închide aplicația în timpul ei.")
                    Text("• Acesta nu este testul de compresie.")
                }
                .padding().frame(maxWidth: .infinity, alignment: .leading)
                .background(cardGray, in: .rect(cornerRadius: 16))
            }
            .padding()
        }
        .navigationTitle("Test turație cilindri")
    }
}

// praguri orientative (nu sunt norme ZF), pe valoarea fără semn
private func grade(_ value: Int, _ yellow: Int, _ red: Int) -> Color {
    abs(value) >= red ? .red : abs(value) >= yellow ? .orange : .green
}

struct Clutches: View {
    @ObservedObject var obd: OBD
    @State private var values: [Int] = []
    @State private var message = ""
    @State private var busy = false
    @State private var bars: [Int] = []
    @State private var ask = false

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                temperatureCard("Ulei transmisie", obd.values.trans)
                Text("Timpi de umplere rapidă").font(.footnote).foregroundStyle(.secondary)
                ForEach(0..<5, id: \.self) { i in
                    HStack {
                        Text("Ambreiaj \(["A", "B", "C", "D", "E"][i])")
                        Spacer()
                        Text(values.indices.contains(i) ? "\(values[i]) ms" : "--").font(.title3.bold())
                            .foregroundStyle(values.indices.contains(i) ? grade(values[i], 40, 80) : .secondary)
                    }
                    .padding().background(softFill, in: .rect(cornerRadius: 16))
                }
                Text("Presiuni de umplere").font(.footnote).foregroundStyle(.secondary)
                ForEach(0..<5, id: \.self) { i in
                    HStack {
                        Text("Ambreiaj \(["A", "B", "C", "D", "E"][i])")
                        Spacer()
                        Text(bars.indices.contains(i) ? "\(bars[i]) mbar" : "--").font(.title3.bold())
                            .foregroundStyle(bars.indices.contains(i) ? grade(bars[i], 201, 301) : .secondary)
                    }
                    .padding().background(softFill, in: .rect(cornerRadius: 16))
                }
                Button {
                    busy = true
                    Task {
                        (values, message) = await obd.clutches()
                        bars = await obd.pressures()
                        busy = false
                    }
                } label: {
                    Text(busy ? "Citesc..." : "Start")
                        .font(.headline).foregroundStyle(.white)
                        .frame(maxWidth: .infinity).padding(.vertical, 16)
                        .background(.black, in: .capsule)
                }
                .disabled(busy || obd.link != .on)
                .opacity(obd.link == .on ? 1 : 0.4)
                VStack(alignment: .leading, spacing: 6) {
                    Text("Detalii procedură").font(.headline)
                    Text("• Ulei transmisie cald (ideal 60–80 °C).")
                    Text("• Motorul pornit, selectorul în P, frâna de parcare trasă.")
                    Text("• Apasă Start și așteaptă valorile.")
                }
                .padding().frame(maxWidth: .infinity, alignment: .leading)
                .background(cardGray, in: .rect(cornerRadius: 16))
                VStack(alignment: .leading, spacing: 6) {
                    Label("ATENȚIE", systemImage: "exclamationmark.triangle.fill").font(.headline)
                    Text("• Înainte de resetare: mașina pe loc, selectorul în P, frâna de parcare trasă.")
                    Text("• Resetarea șterge tot ce a învățat cutia și nu se poate anula.")
                    Text("• După resetare schimbările pot fi bruște până învață din nou.")
                    Text("• Resetarea nu repară un defect mecanic. Notează valorile înainte.")
                }
                .foregroundStyle(darkRed).padding().frame(maxWidth: .infinity, alignment: .leading)
                .background(cardGray, in: .rect(cornerRadius: 16))
                // activ doar după citire, ca valorile vechi să rămână în Jurnal
                Button { ask = true } label: {
                    Text("Resetare adaptări")
                        .font(.headline).foregroundStyle(.white)
                        .frame(maxWidth: .infinity).padding(.vertical, 16)
                        .background(darkRed, in: .capsule)
                }
                .disabled(busy || obd.link != .on || values.isEmpty || bars.isEmpty)
                .opacity(obd.link == .on && !values.isEmpty && !bars.isEmpty ? 1 : 0.4)
                if !message.isEmpty { Text(message).font(.footnote).foregroundStyle(darkRed) }
            }
            .padding()
        }
        .onChange(of: obd.link) { _, l in if l != .on { values = []; bars = []; message = ""; ask = false } }
        .navigationTitle("Transmisie")
        .alert("Ștergi adaptările cutiei?", isPresented: $ask) {
            Button("Da, resetează", role: .destructive) {
                busy = true
                Task {
                    message = await obd.resetAdaptations()
                    values = []; bars = []
                    busy = false
                }
            }
            Button("Renunță", role: .cancel) {}
        } message: { Text("Cutia uită tot ce a învățat și trebuie să învețe din nou. Nu se poate anula.") }
    }
}

struct Battery: View {
    @ObservedObject var obd: OBD
    @State private var message = ""
    @State private var busy = false
    @State private var ask = false
    @State private var type = "AGM 90 Ah"
    private let types = ["AGM 70 Ah", "AGM 80 Ah", "AGM 90 Ah", "AGM 92 Ah", "AGM 105 Ah", "Normală 55 Ah", "Normală 70 Ah", "Normală 80 Ah", "Normală 90 Ah"]

    private func card(_ name: String, _ value: String = "--") -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(name).foregroundStyle(.secondary)
            Text(value).font(.largeTitle.bold())
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding()
        .background(softFill, in: .rect(cornerRadius: 16))
    }

    private func run(_ action: @escaping () async -> String) {
        busy = true
        Task {
            message = await action()
            busy = false
        }
    }

    private func capsule(_ title: String, _ color: Color) -> some View {
        Text(title)
            .font(.headline).foregroundStyle(.white)
            .frame(maxWidth: .infinity).padding(.vertical, 16)
            .background(color, in: .capsule)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                card("Capacitate", obd.batteryAh.map { "\($0) Ah" } ?? "--")
                card("Nivel de încărcare", obd.batteryCharge.map { "\($0) %" } ?? "--")
                card("Uzură baterie", obd.batteryWear.map { String(format: "%.0f %%", $0) } ?? "--")
                card("Voltaj curent", obd.values.battery.map { String(format: "%.1f V", $0) } ?? "--")
                Button { run { await obd.batteryData() } } label: { capsule(busy ? "Lucrez..." : "Start", .black) }
                    .disabled(busy || obd.link != .on)
                    .opacity(obd.link == .on ? 1 : 0.4)
                VStack(alignment: .leading, spacing: 6) {
                    Label("ATENȚIE", systemImage: "exclamationmark.triangle.fill").font(.headline)
                    Text("• Scrierea bateriei noi se face doar dacă bateria a fost înlocuită.")
                    Text("• O nouă scriere nu revitalizează, nu încarcă și nu repară bateria veche.")
                    Text("• Pe o baterie veche, scrierea poate duce la încărcare greșită: mașina o tratează ca pe una nouă.")
                    Text("• Bateria nouă trebuie să fie de același tip și aceeași capacitate.")
                }
                .foregroundStyle(darkRed).padding().frame(maxWidth: .infinity, alignment: .leading)
                .background(cardGray, in: .rect(cornerRadius: 16))
                .padding(.top, 12)
                HStack {
                    Text("Bateria nouă").bold()
                    Spacer()
                    Picker("Bateria nouă", selection: $type) { ForEach(types, id: \.self) { Text($0) } }
                }
                .padding().background(softFill, in: .rect(cornerRadius: 16))
                if type != "AGM 90 Ah" {
                    Text("Alt tip decât cel actual (AGM 90 Ah): necesită codare în ISTA sau E-Sys. Aplicația nu schimbă tipul. Codează întâi, apoi înregistrează.")
                        .font(.footnote.bold()).foregroundStyle(darkRed)
                }
                Button { ask = true } label: { capsule("Înregistrează baterie nouă", darkRed) }
                    .disabled(busy || obd.link != .on)
                    .opacity(obd.link == .on ? 1 : 0.4)
                if !message.isEmpty { Text(message).font(.footnote) }
            }
            .padding()
        }
        .onChange(of: obd.link) { _, l in if l != .on { message = ""; ask = false } }
        .navigationTitle("Test baterie IBS")
        .alert("Ai schimbat bateria?", isPresented: $ask) {
            Button("Da, înregistrează", role: .destructive) { run { await obd.registerBattery() } }
            Button("Renunță", role: .cancel) {}
        } message: { Text("Doar după montarea unei baterii noi, de același tip și capacitate. Nu se poate anula.") }
    }
}

struct LogView: View {
    @ObservedObject var obd: OBD
    var body: some View {
        NavigationStack {
            ScrollView {
                Text(String(obd.log.suffix(30000))).font(.caption2.monospaced())
                    .frame(maxWidth: .infinity, alignment: .leading).padding()
            }
            .navigationTitle("Jurnal")
            .toolbar { ShareLink(item: obd.log) }
        }
    }
}

private let works: [(code: Int, name: String)] = [(1, "Ulei motor"), (4, "Filtru polen"), (5, "Filtru recirculare"), (11, "Filtru aer"), (12, "Filtru combustibil"), (3, "Lichid de frână"), (2, "Frâne față"), (6, "Frâne spate"), (10, "Bujii"), (100, "Verificare vehicul"), (32, "Inspecție tehnică"), (33, "Test emisii"), (20, "Inspecție la livrare"), (21, "Verificare rodaj")]

private func summary(_ e: [UInt8]) -> String {
    let km = e[5...8].reduce(0) { $0 * 256 + Int($1) }
    let names = (0..<Int(e[18])).map { i in works.first { $0.code == Int(e[19 + 8 * i]) }?.name ?? "cod \(e[19 + 8 * i])" }
    return String(format: "%02d.%02d.%d", Int(e[0]), Int(e[1]), Int(e[2]) * 256 + Int(e[3])) + " · \(km) km\n" + names.joined(separator: ", ")
}

// intrările dintr-un fișier .bmwsh sunt lipite una după alta
private func entries(_ d: [UInt8]) -> [[UInt8]] {
    var i = 0, out: [[UInt8]] = []
    while i + 19 <= d.count {
        let end = i + 19 + 8 * Int(d[i + 18])
        if end > d.count { break }
        out.append(Array(d[i..<end])); i = end
    }
    return out
}

struct ServiceManager: View {
    @ObservedObject var obd: OBD
    @AppStorage("history") private var stored = Data()
    @State private var date = Date()
    @State private var km = ""
    @State private var shop = 0
    @State private var shopID = ""
    @State private var status = 1
    @State private var picked: [(code: Int, status: Int)] = []
    @State private var test = true
    @State private var ask = false
    @State private var askRestart = false
    @State private var importing = false
    @State private var busy = false
    @State private var message = ""

    private var entry: [UInt8]? {
        let id = Array(shopID.utf8)
        guard let k = Int(km), k > 0, k < 2_000_000, id.count <= 7, shopID.allSatisfy(\.isASCII), !picked.isEmpty else { return nil }
        let c = Calendar(identifier: .gregorian).dateComponents([.day, .month, .year], from: date)
        let y = c.year!
        var e: [UInt8] = [UInt8(c.day!), UInt8(c.month!), UInt8(y / 256), UInt8(y % 256), 0]
        e += [24, 16, 8, 0].map { UInt8((k >> $0) & 255) }
        e += [UInt8(shop)] + id + [UInt8](repeating: 0, count: 7 - id.count)
        e += [UInt8(status), UInt8(picked.count)]
        for p in picked { e += [UInt8(p.code), UInt8(p.status), 0, 0, 0, 0, 0, 0] }
        return e
    }

    private func toggle(_ code: Int) -> Binding<Bool> {
        Binding(get: { picked.contains { $0.code == code } },
                set: { on in if on { picked.append((code, 1)) } else { picked.removeAll { $0.code == code } } })
    }

    private func state(_ code: Int) -> Binding<Int> {
        Binding(get: { picked.first { $0.code == code }?.status ?? 1 },
                set: { v in if let i = picked.firstIndex(where: { $0.code == code }) { picked[i].status = v } })
    }

    var body: some View {
        Form {
            Section("Intrare nouă") {
                DatePicker("Data", selection: $date, displayedComponents: .date)
                TextField("Kilometri", text: $km).keyboardType(.numberPad)
                Picker("Atelier", selection: $shop) { Text("Independent").tag(0); Text("Dealer BMW").tag(1) }
                TextField("ID atelier (max. 7)", text: $shopID).autocorrectionDisabled()
                Picker("Stare", selection: $status) { Text("La timp").tag(1); Text("Întârziat").tag(2); Text("Incomplet").tag(3) }
            }
            Section("Lucrări") {
                ForEach(works, id: \.code) { w in
                    Toggle(w.name, isOn: toggle(w.code))
                    if picked.contains(where: { $0.code == w.code }) {
                        Picker("Stare lucrare", selection: state(w.code)) {
                            Text("Necunoscut").tag(0); Text("La timp").tag(1); Text("Întârziat").tag(2); Text("Depășit").tag(3)
                        }
                    }
                }
            }
            Section {
                Toggle("Mod de probă", isOn: $test)
                Button(test ? "Probează" : "Scrie în HU") { ask = true }.disabled(entry == nil || busy)
                Button("Restart HU") { askRestart = true }.disabled(busy)
                if !message.isEmpty { Text(message).font(.footnote) }
            }
            Section("Istoric în telefon") {
                Button("Importă .bmwsh") { importing = true }
                ForEach(Array(entries([UInt8](stored)).enumerated()), id: \.offset) { Text(summary($0.element)).font(.footnote) }
            }
        }
        .navigationTitle("HU Service Manager")
        .alert(test ? "Probă (nu se trimite)" : "Scrii în mașină?", isPresented: $ask) {
            Button("Anulează", role: .cancel) {}
            Button(test ? "Probează" : "Scrie") {
                guard let e = entry else { return }
                busy = true
                Task {
                    let r = await obd.writeHistory(e, simulate: test)
                    message = r.message
                    if r.ok && !entries([UInt8](stored)).contains(e) { stored.append(contentsOf: e) }
                    busy = false
                }
            }
        } message: { Text(entry.map(summary) ?? "") }
        .alert("Repornești unitatea media?", isPresented: $askRestart) {
            Button("Anulează", role: .cancel) {}
            Button("Restart", role: .destructive) { Task { message = await obd.restartHU() } }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.data]) { result in
            guard case .success(let url) = result else { return }
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            guard let d = try? Data(contentsOf: url) else { return }
            var all = entries([UInt8](stored))
            for e in entries([UInt8](d)) where !all.contains(e) { all.append(e) }
            stored = Data(all.flatMap { $0 })
        }
    }
}

struct ServiceIntervals: View {
    @ObservedObject var obd: OBD
    @State private var message = ""
    @State private var busy = false
    @State private var selected: CBSItem?

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                Button {
                    busy = true
                    Task {
                        message = await obd.serviceData()
                        busy = false
                    }
                } label: {
                    Text(busy ? "Citesc..." : "Start")
                        .font(.headline).foregroundStyle(.white)
                        .frame(maxWidth: .infinity).padding(.vertical, 16)
                        .background(.black, in: .capsule)
                }
                .disabled(busy || obd.link != .on)
                .opacity(obd.link == .on ? 1 : 0.4)
                if !message.isEmpty { Text(message).font(.footnote) }
                // coduri CBS din komb25: 06, 03, 02, 01, 20, 64
                ForEach([("06", "Plăcuțe spate"), ("03", "Lichid de frână"), ("02", "Plăcuțe față"),
                         ("01", "Ulei motor"), ("20", "Inspecție §"), ("64", "Verificare vehicul")], id: \.0) { item in
                    Button { selected = CBSItem(id: item.0, name: item.1) } label: {
                        HStack {
                            Text(item.1).bold()
                            Spacer()
                            Text(obd.intervals[item.0] ?? "--")
                            Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
                        }
                        .padding().background(softFill, in: .rect(cornerRadius: 16))
                    }
                    .buttonStyle(.plain)
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text("Detalii procedură").font(.headline)
                    Text("• Contact pus. Atinge un element pentru resetare. Comanda de scriere este netestată: încearcă întâi Proba.")
                }
                .padding().frame(maxWidth: .infinity, alignment: .leading)
                .background(cardGray, in: .rect(cornerRadius: 16))
            }
            .padding()
        }
        .onChange(of: obd.link) { _, l in if l != .on { message = ""; selected = nil } }
        .sheet(item: $selected) { ServiceReset(obd: obd, item: $0) }
        .navigationTitle("Resetare interval service")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct CBSItem: Identifiable { let id, name: String }

struct ServiceReset: View {
    @ObservedObject var obd: OBD
    let item: CBSItem
    @State private var date = Calendar.current.date(byAdding: .year, value: 2, to: Date()) ?? Date()
    @State private var ask1 = false
    @State private var ask2 = false
    @State private var message = ""

    var body: some View {
        VStack(spacing: 14) {
            Text(item.name).font(.title2.bold())
            Text("Acum: \(obd.intervals[item.id] ?? "--")").foregroundStyle(.secondary)
            DatePicker("Următoarea resetare", selection: $date, in: Date()..., displayedComponents: .date)
            Button { ask1 = true } label: {
                Text("Resetează")
                    .font(.headline).foregroundStyle(.white)
                    .frame(maxWidth: .infinity).padding(.vertical, 16)
                    .background(darkRed, in: .capsule)
            }
            .disabled(obd.link != .on)
            .opacity(obd.link == .on ? 1 : 0.4)
            Button("Probă (doar Jurnal)") {
                Task { message = await obd.resetService(item.id, date, simulate: true) }
            }
            if !message.isEmpty { Text(message).font(.footnote).foregroundStyle(darkRed) }
        }
        .padding()
        .presentationDetents([.medium])
        .alert("Resetezi \(item.name)?", isPresented: $ask1) {
            Button("Continuă", role: .destructive) {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { ask2 = true }
            }
            Button("Renunță", role: .cancel) {}
        }
        .alert("Ești sigur? Nu se poate anula.", isPresented: $ask2) {
            Button("Da, resetează", role: .destructive) {
                Task { message = await obd.resetService(item.id, date, simulate: false) }
            }
            Button("Renunță", role: .cancel) {}
        }
    }
}

// pictograma paginii Mașina
private let carIcon: UIImage = Data(base64Encoded: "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")
    .flatMap { UIImage(data: $0, scale: 3) }?.withRenderingMode(.alwaysTemplate) ?? UIImage()

// erorile unui singur modul
struct Faults: View {
    @ObservedObject var obd: OBD
    let address: String
    private var codes: [String] { obd.moduleCodes[address] ?? [] }
    // bitul 0 din stare = eroarea este prezentă acum
    private func active(_ c: String) -> Bool { (Int(c.suffix(2), radix: 16) ?? 0) & 1 == 1 }
    @State private var message = ""
    @State private var busy = false
    @State private var ask = false

    private func show(_ result: String) {
        let lines = result.split(separator: "\n")
        let isList = !lines.isEmpty && lines.allSatisfy { $0.count == 8 && Int($0, radix: 16) != nil }
        message = isList ? "" : result
    }

    @ViewBuilder private func list(_ title: String, _ items: [String]) -> some View {
        if !items.isEmpty {
            Section(title) {
                ForEach(items, id: \.self) { item in
                    let code = String(item.prefix(6))
                    if let url = URL(string: "https://www.google.com/search?q=BMW+\(code)") {
                        SwiftUI.Link(destination: url) {
                            HStack {
                                Text(code).foregroundStyle(.primary)
                                Spacer()
                                Image(systemName: "magnifyingglass")
                            }
                        }
                    }
                }
            }
        }
    }

    private func run(_ action: @escaping () async -> Void) {
        busy = true
        Task {
            await action()
            busy = false
        }
    }

    var body: some View {
        List {
            if busy { ProgressView("Citesc erorile...") }
            if !message.isEmpty { Text(message).font(.footnote) }
            list("Erori permanente", codes.filter { active($0) })
            list("Erori temporare", codes.filter { !active($0) })
            if !codes.isEmpty {
                Section { Button("Șterge erori", role: .destructive) { ask = true } }
            }
        }
        .disabled(busy || obd.progress != nil)
        .navigationTitle(names[address] ?? address)
        .task {
            guard obd.progress == nil, !busy else { return }
            busy = true
            show(await obd.faults(address))
            busy = false
        }
        .alert("Ștergi erorile din acest modul?", isPresented: $ask) {
            Button("Șterge", role: .destructive) { run { show(await obd.clearFaults(address)) } }
            Button("Renunță", role: .cancel) {}
        }
    }
}

// modulele cu erori
struct FaultList: View {
    @ObservedObject var obd: OBD
    @State private var ask = false

    var body: some View {
        List {
            if obd.faulty.isEmpty {
                Text(obd.counts.isEmpty ? "Fă întâi o scanare." : "Nicio eroare memorată")
            } else {
                Section {
                    ForEach(obd.faulty, id: \.self) { a in
                        NavigationLink("\(ecu(a).title) \(names[a] ?? a)") { Faults(obd: obd, address: a) }
                    }
                }
                Section {
                    Button("Șterge toate erorile", role: .destructive) { ask = true }
                        .disabled(obd.link != .on || obd.progress != nil)
                }
            }
            if let p = obd.progress { ProgressView(value: min(p, 1)) }
            if !obd.clearResult.isEmpty { Text(obd.clearResult).font(.footnote) }
        }
        .navigationTitle("Memorie erori")
        .alert("Ștergi erorile din toate modulele?", isPresented: $ask) {
            Button("Șterge tot", role: .destructive) { Task { await obd.clearAll() } }
            Button("Renunță", role: .cancel) {}
        }
    }
}
