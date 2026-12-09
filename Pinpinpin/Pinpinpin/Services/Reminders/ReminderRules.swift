import CoreLocation
import Foundation

/// Réglages du rappel « quand on passe à côté d'un pin ». Toutes les valeurs sont ici.
enum ReminderRules {
    /// Distance à laquelle le rappel se déclenche.
    static let radius: CLLocationDistance = 150
    /// Au plus un rappel par pin pendant cette durée.
    static let perPinInterval: TimeInterval = 7 * 24 * 3600
    /// Au plus ce nombre de rappels par jour, tous pins confondus.
    static let dailyLimit = 3
    /// Rien entre ces heures (22 h → 8 h).
    static let quietStartHour = 22
    static let quietEndHour = 8
    /// iOS surveille au plus 20 zones par app : 19 pins + 1 zone autour de l'utilisateur,
    /// dont la sortie relance le calcul des pins les plus proches.
    static let monitoredPins = 19
    /// Rayon de la zone autour de l'utilisateur : en sortir = s'être nettement déplacé.
    static let recalcRadius: CLLocationDistance = 1_000

    static func isQuietTime(_ date: Date = .now, calendar: Calendar = .current) -> Bool {
        let hour = calendar.component(.hour, from: date)
        return hour >= quietStartHour || hour < quietEndHour
    }
}

/// Ce que l'iPhone retient des rappels. Personnel : rien n'est partagé ni envoyé.
@MainActor
enum ReminderStore {
    private static let defaults = UserDefaults.standard
    private static let pinlistsKey = "reminders.pinlists"
    private static let lastNotifiedKey = "reminders.lastNotified"
    private static let snoozedKey = "reminders.snoozedUntil"
    private static let dayKey = "reminders.day"
    private static let dayCountKey = "reminders.dayCount"
    static let askedAlwaysKey = "reminders.askedAlways"

    // Pinlists avec cloche

    static var enabledPinlists: Set<UUID> {
        Set((defaults.stringArray(forKey: pinlistsKey) ?? []).compactMap(UUID.init(uuidString:)))
    }

    static func isEnabled(_ pinlistID: UUID) -> Bool {
        enabledPinlists.contains(pinlistID)
    }

    static func setEnabled(_ enabled: Bool, for pinlistID: UUID) {
        var set = enabledPinlists
        if enabled { set.insert(pinlistID) } else { set.remove(pinlistID) }
        defaults.set(set.map(\.uuidString), forKey: pinlistsKey)
    }

    // Ne pas déranger

    /// Le rappel de ce pin peut-il partir maintenant ? (heures calmes, 7 jours, 3 par jour, « Pas aujourd'hui »)
    static func canNotify(_ pinID: UUID, now: Date = .now) -> Bool {
        if ReminderRules.isQuietTime(now) { return false }
        if let until = date(in: snoozedKey, for: pinID), until > now { return false }
        if let last = date(in: lastNotifiedKey, for: pinID),
           now.timeIntervalSince(last) < ReminderRules.perPinInterval { return false }
        return todayCount(now) < ReminderRules.dailyLimit
    }

    static func recordNotification(_ pinID: UUID, now: Date = .now) {
        setDate(now, in: lastNotifiedKey, for: pinID)
        defaults.set(dayString(now), forKey: dayKey)
        defaults.set(todayCount(now) + 1, forKey: dayCountKey)
    }

    /// « Pas aujourd'hui » : plus de rappel pour ce pin avant demain.
    static func snoozeUntilTomorrow(_ pinID: UUID, now: Date = .now) {
        let calendar = Calendar.current
        let tomorrow = calendar.startOfDay(for: calendar.date(byAdding: .day, value: 1, to: now) ?? now)
        setDate(tomorrow, in: snoozedKey, for: pinID)
    }

    private static func todayCount(_ now: Date) -> Int {
        defaults.string(forKey: dayKey) == dayString(now) ? defaults.integer(forKey: dayCountKey) : 0
    }

    private static func dayString(_ date: Date) -> String {
        let parts = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return "\(parts.year ?? 0)-\(parts.month ?? 0)-\(parts.day ?? 0)"
    }

    private static func date(in key: String, for pinID: UUID) -> Date? {
        guard let time = (defaults.dictionary(forKey: key) as? [String: Double])?[pinID.uuidString] else { return nil }
        return Date(timeIntervalSince1970: time)
    }

    private static func setDate(_ date: Date, in key: String, for pinID: UUID) {
        var dict = defaults.dictionary(forKey: key) as? [String: Double] ?? [:]
        // Ménage : on oublie ce qui date de plus de 30 jours.
        let cutoff = Date.now.addingTimeInterval(-30 * 24 * 3600).timeIntervalSince1970
        dict = dict.filter { $0.value > cutoff }
        dict[pinID.uuidString] = date.timeIntervalSince1970
        defaults.set(dict, forKey: key)
    }
}
