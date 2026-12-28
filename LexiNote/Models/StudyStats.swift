import Foundation

/// 從學習紀錄算出連續天數、今日進度等統計
struct StudyStats {
    let logs: [StudyLog]
    private let calendar = Calendar.current

    /// 有學習紀錄的日子（每天 0 點）
    private var studiedDays: Set<Date> {
        Set(logs.map { calendar.startOfDay(for: $0.date) })
    }

    func hasStudied(on date: Date) -> Bool {
        studiedDays.contains(calendar.startOfDay(for: date))
    }

    /// 今天學了幾個不同的單字
    var todayCount: Int {
        let ids = logs
            .filter { calendar.isDateInToday($0.date) }
            .compactMap { $0.word?.id }
        return Set(ids).count
    }

    /// 連續學習天數：今天還沒學的話，從昨天往回算
    var streak: Int {
        var day = calendar.startOfDay(for: Date())
        if !studiedDays.contains(day) {
            guard let yesterday = calendar.date(byAdding: .day, value: -1, to: day) else { return 0 }
            day = yesterday
        }
        var count = 0
        while studiedDays.contains(day) {
            count += 1
            guard let previous = calendar.date(byAdding: .day, value: -1, to: day) else { break }
            day = previous
        }
        return count
    }
}
