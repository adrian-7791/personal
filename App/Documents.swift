import SwiftUI
import UserNotifications

// datele stau doar pe telefon (UserDefaults); 0 = necompletat
private let documents = [("rca", "Asigurare RCA"), ("itp", "ITP"), ("rovinieta", "Rovinietă"), ("permis", "Permis de conducere")]

private func savedDate(_ key: String) -> Date? {
    let t = UserDefaults.standard.double(forKey: "doc-" + key)
    return t == 0 ? nil : Date(timeIntervalSince1970: t)
}

private func daysLeft(_ date: Date) -> Int {
    let c = Calendar.current
    return c.dateComponents([.day], from: c.startOfDay(for: Date()), to: c.startOfDay(for: date)).day ?? 0
}

private func color(_ days: Int) -> Color { days < 7 ? .red : days < 30 ? .orange : .green }

private func status(_ days: Int) -> String {
    days < 0 ? "Expirat" : days == 0 ? "Expiră azi" : days == 1 ? "1 zi rămasă" : "\(days) zile rămase"
}

// ca notificarea să apară și când aplicația este deschisă
private final class Banner: NSObject, UNUserNotificationCenterDelegate {
    static let shared = Banner()
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}

func setupNotifications() { UNUserNotificationCenter.current().delegate = Banner.shared }

// cu 30, 7 și 1 zi înainte și în ziua expirării, la 09:00
private func schedule(_ key: String, _ name: String) {
    let center = UNUserNotificationCenter.current()
    let offsets = [30, 7, 1, 0]
    center.removePendingNotificationRequests(withIdentifiers: offsets.map { "doc-\(key)-\($0)" })
    guard let expiry = savedDate(key) else { return }
    for before in offsets {
        guard let day = Calendar.current.date(byAdding: .day, value: -before, to: expiry),
              let moment = Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: day),
              moment > Date() else { continue }
        let content = UNMutableNotificationContent()
        content.title = name
        let when = before == 0 ? "azi" : before == 1 ? "mâine" : "în \(before) zile"
        content.body = "Expiră \(when) (\(expiry.formatted(date: .numeric, time: .omitted)))."
        content.sound = .default
        let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: moment)
        center.add(UNNotificationRequest(identifier: "doc-\(key)-\(before)", content: content,
                                         trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)))
    }
}

struct DocumentsRow: View {
    @State private var open = false
    @State private var nearest: Int?

    private func refresh() { nearest = documents.compactMap { savedDate($0.0).map(daysLeft) }.min() }

    var body: some View {
        Button { open = true } label: {
            Tile(name: "Documentele mele", icon: "tile_documente",
                 note: nearest.map { status($0) }, noteColor: nearest.map { color($0) } ?? .secondary)
        }
        .buttonStyle(.plain)
        .onAppear { refresh() }
        .sheet(isPresented: $open, onDismiss: refresh) { DocumentsScreen() }
    }
}

private struct DocumentsScreen: View {
    @Environment(\.dismiss) private var dismiss
    @State private var denied = false

    var body: some View {
        NavigationStack {
            Form {
                if denied {
                    Text("Notificările sunt oprite. Pornește-le din Setările iPhone-ului, la această aplicație.")
                        .foregroundStyle(.red)
                }
                ForEach(documents, id: \.0) { DocumentSection(key: $0.0, name: $0.1) }
            }
            .navigationTitle("Documentele mele")
            .toolbar { Button("Gata") { dismiss() } }
            .task {
                let allowed = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
                denied = !allowed
                if allowed { for d in documents { schedule(d.0, d.1) } }
            }
        }
    }
}

private struct DocumentSection: View {
    let key: String
    let name: String
    @State private var date: Date?

    private func save(_ new: Date?) {
        date = new
        UserDefaults.standard.set(new?.timeIntervalSince1970 ?? 0, forKey: "doc-" + key)
        schedule(key, name)
    }

    var body: some View {
        Section(name) {
            if let d = date {
                DatePicker("Expiră la", selection: Binding(get: { d }, set: { save($0) }), displayedComponents: .date)
                Text(status(daysLeft(d))).bold().foregroundStyle(color(daysLeft(d)))
                Button("Șterge data", role: .destructive) { save(nil) }
            } else {
                Button("Adaugă data expirării") { save(Date()) }
            }
        }
        .onAppear { date = savedDate(key) }
    }
}
