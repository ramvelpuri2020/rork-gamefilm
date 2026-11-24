import Charts
import SwiftUI

struct ProgressTabView: View {
    @Environment(PlayStore.self) private var store
    @Environment(AuthManager.self) private var auth
    @Environment(CloudSync.self) private var sync
    @State private var purchases = PurchaseManager.shared
    @State private var range: ProgressRange = .week
    @State private var showSignOutConfirm = false
    @State private var showPaywall = false

    enum ProgressRange: String, CaseIterable, Identifiable {
        case week = "7 days"
        case month = "30 days"
        case all = "All time"
        var id: String { rawValue }

        var days: Int? {
            switch self {
            case .week: 7
            case .month: 30
            case .all: nil
            }
        }
    }

    private var plays: [Play] {
        guard let days = range.days else { return store.sortedPlays }
        let cutoff = Calendar.current.date(byAdding: .day, value: -days, to: .now) ?? .now
        return store.sortedPlays.filter { $0.date >= cutoff }
    }

    private var throwsInRange: [ThrowRecord] {
        guard let days = range.days else { return store.throwRecords }
        let cutoff = Calendar.current.date(byAdding: .day, value: -days, to: .now) ?? .now
        return store.throwRecords.filter { $0.date >= cutoff }
    }

    private static let dayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .iso8601)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .current
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    private var activeDays: Set<Date> {
        let cal = Calendar.current
        var days = Set(store.plays.map { cal.startOfDay(for: $0.date) })
        days.formUnion(store.throwRecords.map { cal.startOfDay(for: $0.date) })
        for (key, reps) in store.cloudDailyReps where reps > 0 {
            if let day = Self.dayFormatter.date(from: key) { days.insert(cal.startOfDay(for: day)) }
        }
        return days
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    accountRow
                    proRow
                    PillSegmented(options: ProgressRange.allCases, selection: $range, title: { $0.rawValue })
                    dailyGoal
                    consistency
                    scoreHistory
                    skillShape
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)
            .background(Theme.canvas)
            .navigationTitle("Progress")
            .confirmationDialog("Sign out of GameFilm?", isPresented: $showSignOutConfirm, titleVisibility: .visible) {
                Button("Sign out", role: .destructive) {
                    Task { await sync.signOut() }
                }
            } message: {
                Text("Your plays stay safe in the cloud. Local copies are removed from this phone.")
            }
            .sheet(isPresented: $showPaywall) {
                PaywallView { showPaywall = false }
            }
        }
    }

    // MARK: Pro

    private var proRow: some View {
        Button {
            Haptics.light()
            showPaywall = true
        } label: {
            HStack(spacing: 12) {
                Image(systemName: purchases.isPro ? "crown.fill" : "crown")
                    .font(.headline)
                    .foregroundStyle(purchases.isPro ? Theme.success : Theme.accent)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Game Film Pro")
                        .font(.headline)
                        .foregroundStyle(Theme.ink)
                    Text(purchases.isPro ? "Active — thanks for supporting the film room" : "Unlimited breakdowns and detailed fixes")
                        .font(.caption)
                        .foregroundStyle(Theme.secondary)
                }
                Spacer(minLength: 0)
                if !purchases.isPro {
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Theme.secondary)
                }
            }
            .card(padding: 14)
        }
        .buttonStyle(.plain)
        .disabled(purchases.isPro)
    }

    // MARK: Account

    private var accountRow: some View {
        HStack(spacing: 14) {
            avatar
            VStack(alignment: .leading, spacing: 3) {
                Text(auth.user?.displayName ?? "Player")
                    .font(.headline)
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                HStack(spacing: 6) {
                    SyncStatusPill()
                    if let at = sync.lastSyncedAt {
                        Text(at.formatted(.relative(presentation: .named)))
                            .font(.caption2)
                            .foregroundStyle(Theme.secondary)
                    }
                }
            }
            Spacer(minLength: 0)
            Menu {
                Button("Sync now", systemImage: "arrow.triangle.2.circlepath") { sync.scheduleSync() }
                Button("Sign out", systemImage: "rectangle.portrait.and.arrow.right", role: .destructive) {
                    showSignOutConfirm = true
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.body.weight(.bold))
                    .foregroundStyle(Theme.ink)
                    .frame(width: 40, height: 40)
                    .background(Theme.chip, in: .circle)
            }
        }
        .card(padding: 14)
    }

    private var avatar: some View {
        ZStack {
            Circle().fill(Theme.accentSoft)
            if let picture = auth.user?.picture, let url = URL(string: picture) {
                AsyncImage(url: url) { image in
                    image.resizable().aspectRatio(contentMode: .fill)
                } placeholder: {
                    initials
                }
                .clipShape(.circle)
            } else {
                initials
            }
        }
        .frame(width: 50, height: 50)
    }

    private var initials: some View {
        Text(auth.user?.initials ?? "P")
            .font(.system(.headline, design: .rounded).weight(.bold))
            .foregroundStyle(Theme.accent)
    }

    // MARK: Daily goal

    private var dailyGoal: some View {
        let goal = 5
        let localToday = store.plays.filter { Calendar.current.isDateInToday($0.date) }.count
            + store.throwRecords.filter { Calendar.current.isDateInToday($0.date) && $0.number > 0 }.count
        let cloudToday = store.cloudDailyReps[Self.dayFormatter.string(from: .now)] ?? 0
        let today = max(localToday, cloudToday)
        let fraction = min(Double(today) / Double(goal), 1)
        return HStack(spacing: 18) {
            ZStack {
                Circle().stroke(Theme.chip, lineWidth: 8)
                Circle()
                    .trim(from: 0, to: fraction)
                    .stroke(Theme.accent, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.spring(response: 0.8), value: fraction)
                Text("\(min(today, goal))/\(goal)")
                    .font(.system(.subheadline, design: .rounded).weight(.bold))
                    .monospacedDigit()
            }
            .frame(width: 64, height: 64)
            VStack(alignment: .leading, spacing: 4) {
                Text("Daily goal").font(.subheadline).foregroundStyle(Theme.secondary)
                Text(today >= goal ? "Goal crushed today" : "\(goal - today) reps to go")
                    .font(.title3.weight(.bold))
                    .foregroundStyle(Theme.ink)
                Text("Record or upload reps, or track throws")
                    .font(.caption)
                    .foregroundStyle(Theme.secondary)
            }
            Spacer(minLength: 0)
        }
        .card()
    }

    // MARK: Consistency

    private var consistency: some View {
        let streaks = computeStreaks()
        let cal = Calendar.current
        let week = currentWeekDays()
        return VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Consistency").font(.headline).foregroundStyle(Theme.ink)
                Text("\(streaks.current)-day streak · best \(streaks.best)")
                    .font(.caption)
                    .foregroundStyle(Theme.secondary)
            }
            HStack(spacing: 32) {
                streakStat(value: streaks.current, label: "Current streak")
                streakStat(value: streaks.best, label: "Best streak")
            }
            HStack(spacing: 6) {
                ForEach(week, id: \.self) { day in
                    let active = activeDays.contains(cal.startOfDay(for: day))
                    let isToday = cal.isDateInToday(day)
                    VStack(spacing: 6) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 12)
                                .fill(active ? Theme.accent : Theme.chip)
                            if active {
                                Image(systemName: "flame.fill").font(.subheadline).foregroundStyle(.white)
                            } else {
                                Circle().stroke(Theme.secondary.opacity(0.5), lineWidth: 1.5).frame(width: 14, height: 14)
                            }
                        }
                        .frame(height: 42)
                        .overlay {
                            if isToday && !active {
                                RoundedRectangle(cornerRadius: 12).stroke(Theme.ink, lineWidth: 1.5)
                            }
                        }
                        Text(day.formatted(.dateTime.weekday(.narrow)))
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(Theme.secondary)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .card()
    }

    private func streakStat(value: Int, label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Text("\(value)")
                    .font(.system(size: 34, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Theme.ink)
                Image(systemName: "flame.fill").foregroundStyle(Theme.accent)
            }
            Text(label).font(.caption).foregroundStyle(Theme.secondary)
        }
    }

    private func currentWeekDays() -> [Date] {
        let cal = Calendar.current
        let today = cal.startOfDay(for: .now)
        let weekday = cal.component(.weekday, from: today)
        let mondayOffset = (weekday + 5) % 7
        let monday = cal.date(byAdding: .day, value: -mondayOffset, to: today) ?? today
        return (0..<7).compactMap { cal.date(byAdding: .day, value: $0, to: monday) }
    }

    private func computeStreaks() -> (current: Int, best: Int) {
        let cal = Calendar.current
        let days = activeDays.sorted()
        guard !days.isEmpty else { return (0, 0) }
        var best = 1
        var run = 1
        for i in 1..<days.count {
            let gap = cal.dateComponents([.day], from: days[i - 1], to: days[i]).day ?? 0
            run = gap == 1 ? run + 1 : 1
            best = max(best, run)
        }
        var current = 0
        var cursor = cal.startOfDay(for: .now)
        if !activeDays.contains(cursor) {
            cursor = cal.date(byAdding: .day, value: -1, to: cursor) ?? cursor
        }
        while activeDays.contains(cursor) {
            current += 1
            cursor = cal.date(byAdding: .day, value: -1, to: cursor) ?? cursor
        }
        return (current, best)
    }

    // MARK: Score history

    private var scoreHistory: some View {
        let points = plays.sorted { $0.date < $1.date }
        let avg = points.isEmpty ? 0 : points.map(\.metrics.score).reduce(0, +) / points.count
        let delta: Int = {
            guard points.count >= 2, let first = points.first, let last = points.last else { return 0 }
            return last.metrics.score - first.metrics.score
        }()
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Film score").font(.headline).foregroundStyle(Theme.ink)
                    Text("\(points.count) plays").font(.caption).foregroundStyle(Theme.secondary)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 0) {
                    Text("\(avg)")
                        .font(.system(size: 34, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(Theme.ink)
                        .contentTransition(.numericText())
                    if delta != 0 {
                        Text("\(delta > 0 ? "+" : "")\(delta) this period")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(delta > 0 ? Theme.success : Theme.miss)
                    }
                }
            }
            if points.count < 2 {
                Text("Log at least two plays to see your trend.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.secondary)
                    .frame(maxWidth: .infinity, minHeight: 120)
            } else {
                Chart(points) { play in
                    AreaMark(x: .value("Date", play.date), y: .value("Score", play.metrics.score))
                        .foregroundStyle(LinearGradient(colors: [Theme.accent.opacity(0.25), Theme.accent.opacity(0)], startPoint: .top, endPoint: .bottom))
                        .interpolationMethod(.catmullRom)
                    LineMark(x: .value("Date", play.date), y: .value("Score", play.metrics.score))
                        .foregroundStyle(Theme.accent)
                        .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round))
                        .interpolationMethod(.catmullRom)
                    PointMark(x: .value("Date", play.date), y: .value("Score", play.metrics.score))
                        .foregroundStyle(Theme.accent)
                        .symbolSize(40)
                }
                .chartYScale(domain: 30...100)
                .chartXAxis {
                    AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                        AxisValueLabel(format: .dateTime.month(.abbreviated).day())
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .leading, values: [40, 60, 80, 100]) { _ in
                        AxisGridLine().foregroundStyle(Theme.hairline)
                        AxisValueLabel()
                    }
                }
                .frame(height: 160)
            }
        }
        .card()
    }

    // MARK: Skill shape

    private var skillShape: some View {
        let values = skillValues()
        return VStack(alignment: .leading, spacing: 8) {
            Text("Skill shape").font(.headline).foregroundStyle(Theme.ink)
            Text("Built from your tracked telemetry").font(.caption).foregroundStyle(Theme.secondary)
            RadarChart(values: values.map(\.1), labels: values.map(\.0))
                .frame(height: 260)
                .padding(.top, 4)
            HStack {
                ForEach(values.prefix(3), id: \.0) { item in
                    VStack(spacing: 2) {
                        Text("\(Int(item.1 * 100))").font(.headline.weight(.bold)).monospacedDigit()
                        Text(item.0).font(.caption2).foregroundStyle(Theme.secondary)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .card()
    }

    private func skillValues() -> [(String, Double)] {
        let p = plays
        guard !p.isEmpty || !throwsInRange.isEmpty else {
            return [("Speed", 0.1), ("Burst", 0.1), ("Break", 0.1), ("Precision", 0.1), ("Arm", 0.1), ("Volume", 0.1)]
        }
        func avg(_ xs: [Double]) -> Double { xs.isEmpty ? 0 : xs.reduce(0, +) / Double(xs.count) }
        let speed = avg(p.map { min($0.metrics.topSpeedMph / $0.position.eliteSpeed, 1) })
        let burst = avg(p.map { max(0, min(1, 1 - ($0.metrics.topSpeedTime - 1.2) / 4)) })
        let breaks = p.compactMap(\.metrics.breakDuration)
        let breakScore = breaks.isEmpty ? 0.3 : avg(breaks.map { max(0, min(1, (0.75 - $0) / 0.55)) })
        let precision = avg(p.map { max(0, 1 - $0.metrics.drift / 2) })
        let arm = throwsInRange.isEmpty ? 0.15 : min(avg(throwsInRange.map(\.velocityMph)) / 60, 1)
        let volume = min(Double(p.count + throwsInRange.count) / 25, 1)
        return [
            ("Speed", max(speed, 0.08)), ("Burst", max(burst, 0.08)), ("Break", max(breakScore, 0.08)),
            ("Precision", max(precision, 0.08)), ("Arm", max(arm, 0.08)), ("Volume", max(volume, 0.08)),
        ]
    }
}

struct RadarChart: View {
    let values: [Double]
    let labels: [String]
    @State private var progress: Double = 0

    var body: some View {
        Canvas { context, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let radius = min(size.width, size.height) / 2 - 30
            let n = values.count
            guard n > 2 else { return }
            func point(_ i: Int, _ r: CGFloat) -> CGPoint {
                let angle = -CGFloat.pi / 2 + CGFloat(i) * 2 * .pi / CGFloat(n)
                return CGPoint(x: center.x + cos(angle) * r, y: center.y + sin(angle) * r)
            }
            for ring in 1...4 {
                var path = Path()
                let r = radius * CGFloat(ring) / 4
                for i in 0..<n {
                    i == 0 ? path.move(to: point(i, r)) : path.addLine(to: point(i, r))
                }
                path.closeSubpath()
                context.stroke(path, with: .color(Theme.hairline), lineWidth: 1)
            }
            for i in 0..<n {
                var spoke = Path()
                spoke.move(to: center)
                spoke.addLine(to: point(i, radius))
                context.stroke(spoke, with: .color(Theme.hairline), lineWidth: 1)
            }
            var shape = Path()
            for i in 0..<n {
                let p = point(i, radius * CGFloat(values[i] * progress))
                i == 0 ? shape.move(to: p) : shape.addLine(to: p)
            }
            shape.closeSubpath()
            context.fill(shape, with: .color(Theme.accent.opacity(0.22)))
            context.stroke(shape, with: .color(Theme.accent), style: StrokeStyle(lineWidth: 2.5, lineJoin: .round))
            for i in 0..<n {
                let p = point(i, radius * CGFloat(values[i] * progress))
                context.fill(Path(ellipseIn: CGRect(x: p.x - 4, y: p.y - 4, width: 8, height: 8)), with: .color(Theme.accent))
                let lp = point(i, radius + 18)
                context.draw(Text(labels[i]).font(.caption.weight(.medium)).foregroundStyle(Theme.ink), at: lp)
            }
        }
        .onAppear {
            withAnimation(.spring(response: 1.1, dampingFraction: 0.8)) { progress = 1 }
        }
        .accessibilityElement()
        .accessibilityLabel(zip(labels, values).map { "\($0) \(Int($1 * 100))" }.joined(separator: ", "))
    }
}
