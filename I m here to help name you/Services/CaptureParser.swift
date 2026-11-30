import Foundation

struct TaskDraft: Sendable {
    var title: String
    var duration: Int
    var dueAt: Date?
    var unresolvedFields: [String]
}

struct CaptureParser {
    static func capture(_ text: String, defaultDuration: Int, now: Date = Date(),
                        time: DayTime = DayTime()) -> TaskDraft {
        var title = text.trimmingCharacters(in: .whitespacesAndNewlines)
        var duration = defaultDuration
        var dueAt: Date?
        var warnings: [String] = []
        let datePatterns = [("(?i)\\b(?:due\\s+)?tomorrow\\b", 1),
                            ("(?i)\\b(?:due\\s+)?today\\b", 0)]
        let recognizedDates = datePatterns.filter { title.range(of: $0.0, options: .regularExpression) != nil }
        if recognizedDates.count == 1, let match = recognizedDates.first {
            let date = time.calendar.date(byAdding: .day, value: match.1, to: now) ?? now
            dueAt = time.endOfDay(date)
            title = title.replacingOccurrences(of: match.0, with: "", options: .regularExpression)
        } else if recognizedDates.count > 1 {
            warnings.append("More than one date found. Keep the text and choose a due date below.")
        }
        let pattern = "(?i)\\b(\\d{1,3})\\s*(minutes?|mins?|hours?|hrs?)\\b"
        if let regex = try? NSRegularExpression(pattern: pattern) {
            let matches = regex.matches(in: title, range: NSRange(title.startIndex..., in: title))
            if matches.count == 1, let match = matches.first,
               let numberRange = Range(match.range(at: 1), in: title),
               let unitRange = Range(match.range(at: 2), in: title),
               let number = Int(title[numberRange]) {
                let minutes = number * (title[unitRange].lowercased().hasPrefix("h") ? 60 : 1)
                if (5...480).contains(minutes), let range = Range(match.range, in: title) {
                    duration = minutes; title.removeSubrange(range)
                } else { warnings.append("Choose a duration between 5 minutes and 8 hours.") }
            } else if matches.count > 1 {
                warnings.append("More than one duration found. Choose one below.")
            }
        }
        let uncertain = "(?i)\\b(monday|tuesday|wednesday|thursday|friday|saturday|sunday|next|tonight|am|pm)\\b|\\d{1,2}[/:-]\\d{1,2}|(?i)\\bat\\s+\\d{1,2}"
        if title.range(of: uncertain, options: .regularExpression) != nil {
            warnings.append("That date or time needs your review. Nothing is scheduled automatically.")
        }
        title = title.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        // A sentence consisting only of a recognized date is still a saveable thought.
        if title.isEmpty { title = text.trimmingCharacters(in: .whitespacesAndNewlines) }
        return TaskDraft(title: title, duration: duration, dueAt: dueAt, unresolvedFields: warnings)
    }
}
