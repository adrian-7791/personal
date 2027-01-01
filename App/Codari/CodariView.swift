import SwiftUI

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
                        VStack(spacing: 10) {
                            Image(systemName: "cpu").font(.largeTitle)
                            Text("Identific modulele…").font(.headline)
                            ProgressView(value: p)
                            Text("\(Int(p * 100))%").font(.title.bold().monospacedDigit())
                            Text("Găsite: \(obd.found.count)").font(.footnote)
                        }.frame(maxWidth: .infinity)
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
            if let file = ["60": "KOMBI", "63": "HU"][address], let blocks = obd.codingBlocks[address], !blocks.isEmpty {
                Section("Funcții uzuale") {
                    ForEach(codingItems(blocks, file)) { LabeledContent($0.name, value: $0.value) }
                    Text("Nume neconfirmate. Doar citire.").font(.footnote).foregroundStyle(.secondary)
                }
            }
            if let blocks = obd.codingBlocks[address], !blocks.isEmpty {
                NavigationLink("Expert (toți parametrii)") { ExpertView(address: address, blocks: blocks) }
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

private let expertFiles = ["60": "KOMBI_all", "63": "HU_all"]

private let expertTitles: [String: [String: String]] = [
    "60": ["3000": "Afișaj", "3001": "Mesaje Check Control", "3003": "Dotările mașinii", "3004": "Monitorizare erori",
           "3005": "Rezervor", "3006": "Temperatură exterioară", "3007": "Iluminare bord", "3008": "Unități și limbă",
           "3009": "Service (CBS)", "300A": "Serie șasiu", "300B": "Parametri bord", "300C": "ECO și moduri de condus",
           "3110": "Head-Up Display"],
    "63": ["3000": "Interfață iDrive", "3001": "Camere și periferice", "3002": "Audio, radio, trafic",
           "3003": "Telefon și online", "3004": "Setări sistem", "3005": "Ecran", "3006": "Navigație", "3007": "Limbă",
           "3008": "FES", "3009": "Efficient Dynamics", "300A": "Comenzi vocale", "300B": "Comenzi tactile",
           "300C": "Head-Up Display", "300D": "Bord", "300E": "TL ID", "300F": "CAF ID", "3010": "Semnătură"]
]

private struct ExpertView: View {
    let address: String
    let blocks: [String]
    @State private var query = ""
    @State private var items: [CodingItem] = []

    var body: some View {
        List {
            if query.isEmpty {
                ForEach(blocks, id: \.self) { line in
                    let block = String(line.prefix(4))
                    DisclosureGroup(title(block)) {
                        let found = items.filter { $0.block == block }
                        if found.isEmpty {
                            Text(line).font(.caption2.monospaced()).textSelection(.enabled)
                        } else {
                            ForEach(found) { row($0) }
                        }
                    }
                }
            } else {
                let found = items.filter { $0.name.localizedStandardContains(query) }
                Section("Rezultate: \(found.count)") {
                    ForEach(found) { row($0) }
                }
            }
            Text("Nume neconfirmate. Doar citire.").font(.footnote).foregroundStyle(.secondary)
        }
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Caută codare")
        .autocorrectionDisabled()
        .navigationTitle("Expert")
        .onAppear {
            if let file = expertFiles[address] { items = codingItems(blocks, file) }
        }
    }

    private func title(_ block: String) -> String {
        (expertTitles[address]?[block] ?? "Bloc") + " · " + block
    }

    private func row(_ item: CodingItem) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(item.name).font(.caption)
            Text("\(item.value)  ·  \(item.block)").font(.caption2).foregroundStyle(.secondary)
        }
    }
}
