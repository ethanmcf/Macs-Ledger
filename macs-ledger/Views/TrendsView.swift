import SwiftUI

/// Trends, in two groups. This year: net income (tap through to manage income) and the average month by category
/// against your all-time usual. History: every past month (tap one for its breakdown), then a card per earlier year.
struct TrendsView: View {
    @Environment(LedgerStore.self) private var store

    @State private var showsAllPreviousMonths = false

    private let accent = Color.appAccent
    private let currencyCode = "CAD"
    private let month = Month.current
    /// Previous months shown before the list is expanded.
    private let previousMonthsLimit = 12

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 32) {
                group(String(month.year)) {
                    incomeVsSpending
                    averageMonth
                }
                group("History") {
                    previousMonths
                    previousYears
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 96)
        }
        .background(Color(UIColor.systemGroupedBackground))
    }

    // MARK: - Derived data

    /// Spending per month, newest first, for months that have spending.
    private var monthTotals: [(month: Month, amount: Decimal)] {
        Dictionary(grouping: store.expenses, by: \.monthKey)
            .filter { $0.key > 0 }
            .map { (Month(key: $0.key), $0.value.reduce(0) { $0 + $1.amount }) }
            .sorted { $0.month > $1.month }
    }

    private var previousMonthTotals: [(month: Month, amount: Decimal)] {
        monthTotals.filter { $0.month < month }
    }

    /// Earlier years with spending or income, newest first. The monthly average counts only months that have
    /// spending. `earned` is nil for years with no income recorded.
    private var previousYearTotals: [YearTotal] {
        let spendingByYear = Dictionary(grouping: monthTotals.filter { $0.month.year < month.year }, by: \.month.year)
        let incomeByYear = Dictionary(grouping: store.incomes.filter { $0.year < month.year }, by: \.year)
        return Set(spendingByYear.keys).union(incomeByYear.keys)
            .map { year in
                let months = spendingByYear[year] ?? []
                let spent = months.reduce(Decimal(0)) { $0 + $1.amount }
                let earned = incomeByYear[year].map { $0.reduce(Decimal(0)) { $0 + $1.amount } }
                return YearTotal(year: year, total: spent,
                                 monthlyAverage: months.isEmpty ? 0 : spent / Decimal(months.count),
                                 earned: earned)
            }
            .sorted { $0.year > $1.year }
    }

    private func share(_ amount: Decimal, of whole: Decimal) -> Double {
        guard whole > 0 else { return 0 }
        return (amount / whole).doubleValue
    }

    // MARK: - Sections

    /// A titled group of cards.
    private func group(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title)
                .font(.title3.weight(.bold))
                .padding(.leading, 4)
            content()
        }
    }

    /// Net income: this year's income against spending, with the net. Tapping opens the Income page.
    private var incomeVsSpending: some View {
        let earned = store.totalIncome(inYear: month.year)
        let spent = store.totalSpent(inYear: month.year)
        let net = earned - spent
        let largest = max(earned, spent)

        return NavigationLink {
            IncomeView()
        } label: {
            Card(title: "Net income") {
                VStack(spacing: 12) {
                    comparisonBar("Earned", earned, of: largest, color: .green)
                    comparisonBar("Spent", spent, of: largest, color: accent)
                    Divider()
                    HStack {
                        Text("Net")
                            .font(.subheadline.weight(.semibold))
                        Spacer()
                        Text(net, format: .currency(code: currencyCode).precision(.fractionLength(0)))
                            .font(.title3.weight(.bold))
                            .monospacedDigit()
                            .foregroundStyle(net >= 0 ? Color.green : Color.orange)
                    }
                    HStack(spacing: 4) {
                        Text(earned == 0 ? "Add income" : "View income")
                        Image(systemName: "chevron.right")
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.blue)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// Label, amount, and a bar scaled against the larger of income and spending.
    private func comparisonBar(_ label: String, _ amount: Decimal, of largest: Decimal, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(label)
                    .font(.subheadline)
                Spacer()
                Text(amount, format: .currency(code: currencyCode).precision(.fractionLength(0)))
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.secondary.opacity(0.12))
                    Capsule()
                        .fill(color.opacity(0.7))
                        .frame(width: amount > 0 ? max(6, geo.size.width * share(amount, of: largest)) : 0)
                }
            }
            .frame(height: 8)
        }
    }

    /// This year's average month, overall and per category, each with a badge comparing it to the all-time
    /// average ("usual"). Complete months only. Until this year has a complete month (January), it shows the
    /// all-time averages without badges.
    private var averageMonth: some View {
        let yearMonths = store.completeMonths(from: Month(year: month.year, month: 1))
        let allMonths = store.completeMonths()
        let yearAverage = store.monthlyAverage(over: yearMonths)
        let yearByCategory = Dictionary(store.categoryAverages(over: yearMonths).map { ($0.id, $0.amount) },
                                        uniquingKeysWith: { first, _ in first })

        return Card(title: "Average month") {
            if let allAverage = store.monthlyAverage(over: allMonths) {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(yearAverage ?? allAverage, format: .currency(code: currencyCode).precision(.fractionLength(0)))
                            .font(.title2.weight(.bold))
                            .monospacedDigit()
                        Spacer()
                        if let yearAverage {
                            changeBadge(yearAverage, comparedWith: allAverage, suffix: " vs usual")
                        }
                    }
                    Divider()
                    // Every category with spending in a complete month, by all-time average.
                    ForEach(store.categoryAverages(over: allMonths)) { category in
                        HStack(spacing: 12) {
                            Label(category.name, systemImage: category.icon)
                                .font(.subheadline)
                                .labelStyle(CategoryLabelStyle(accent: accent))
                                .lineLimit(1)
                            Spacer()
                            let amount = yearAverage == nil ? category.amount : yearByCategory[category.id] ?? 0
                            Text(amount, format: .currency(code: currencyCode).precision(.fractionLength(0)))
                                .font(.subheadline.weight(.semibold))
                                .monospacedDigit()
                                .lineLimit(1)
                            if yearAverage != nil {
                                changeBadge(amount, comparedWith: category.amount)
                                    .frame(minWidth: 58, alignment: .trailing)
                            }
                        }
                    }
                    Text(yearAverage == nil
                         ? "All-time averages. This year's appear once January is over."
                         : "Usual is your all-time monthly average.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } else {
                EmptyCardMessage("Averages appear once your first month is over")
            }
        }
    }

    /// How an amount differs from usual: "▲ 12%" orange (spending more), "▼ 5%" green (less), "—" when about the same.
    private func changeBadge(_ amount: Decimal, comparedWith usual: Decimal, suffix: String = "") -> some View {
        let change = usual > 0 ? ((amount - usual) / usual).doubleValue : 0
        let color: Color = abs(change) < 0.005 ? .secondary : change > 0 ? .orange : .green
        let text = abs(change) < 0.005
            ? "—"
            : "\(change > 0 ? "▲" : "▼") \(abs(change).formatted(.percent.precision(.fractionLength(0))))\(suffix)"
        return Text(text)
            .font(.caption.weight(.semibold))
            .monospacedDigit()
            .foregroundStyle(color)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(color.opacity(0.12)))
    }

    private var previousMonths: some View {
        Card(title: "Previous months") {
            let allRows = previousMonthTotals
            if allRows.isEmpty {
                EmptyCardMessage("Past months will appear here")
            } else {
                // Scale bars against every month so they don't jump when expanding.
                let largest = allRows.map(\.amount).max() ?? 0
                let hiddenCount = allRows.count - previousMonthsLimit
                let rows = showsAllPreviousMonths ? allRows : Array(allRows.prefix(previousMonthsLimit))
                VStack(spacing: 0) {
                    ForEach(Array(rows.enumerated()), id: \.element.month) { index, row in
                        if index > 0 { Divider() }
                        NavigationLink {
                            MonthDetailView(month: row.month)
                        } label: {
                            HStack(spacing: 12) {
                                Text(row.month.title)
                                    .font(.subheadline)
                                    .frame(width: 130, alignment: .leading)
                                GeometryReader { geo in
                                    Capsule()
                                        .fill(accent.opacity(0.25))
                                        .frame(width: max(4, geo.size.width * share(row.amount, of: largest)))
                                        .frame(maxHeight: .infinity)
                                }
                                .frame(height: 6)
                                Text(row.amount, format: .currency(code: currencyCode).precision(.fractionLength(0)))
                                    .font(.subheadline.weight(.semibold))
                                    .monospacedDigit()
                                    .lineLimit(1)
                                    .fixedSize()
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.tertiary)
                            }
                            .padding(.vertical, 12)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                    if hiddenCount > 0 {
                        Divider()
                        ExpandButton(isExpanded: $showsAllPreviousMonths, hiddenCount: hiddenCount)
                            .padding(.top, 12)
                    }
                }
            }
        }
    }

    /// One card listing each earlier year. Each row: the year and its monthly average on the left, total spent
    /// and (for years with income recorded) a net income badge on the right.
    private var previousYears: some View {
        Card(title: "Previous years") {
            let rows = previousYearTotals
            if rows.isEmpty {
                EmptyCardMessage("Past years will appear here")
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(rows.enumerated()), id: \.element.year) { index, row in
                        if index > 0 { Divider() }
                        yearRow(row)
                            .padding(.vertical, 12)
                    }
                }
            }
        }
    }

    private func yearRow(_ row: YearTotal) -> some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(String(row.year))
                    .font(.headline)
                if row.monthlyAverage > 0 {
                    Text("\(row.monthlyAverage.formatted(.currency(code: currencyCode).precision(.fractionLength(0)))) / month")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(row.total, format: .currency(code: currencyCode).precision(.fractionLength(0)))
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                    Text("spent")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if let earned = row.earned {
                    let net = earned - row.total
                    let color: Color = net >= 0 ? .green : .orange
                    Text("\(net.formatted(.currency(code: currencyCode).precision(.fractionLength(0)).sign(strategy: .always()))) net")
                        .font(.caption.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(color)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(color.opacity(0.12)))
                }
            }
        }
        .lineLimit(1)
    }
}

// MARK: - Supporting types

/// Category icon in a small tinted circle, then the name.
private struct CategoryLabelStyle: LabelStyle {
    let accent: Color

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 8) {
            configuration.icon
                .font(.caption2)
                .foregroundStyle(accent)
                .frame(width: 24, height: 24)
                .background(Circle().fill(accent.opacity(0.12)))
            configuration.title
        }
    }
}

private struct YearTotal {
    let year: Int
    let total: Decimal
    let monthlyAverage: Decimal
    let earned: Decimal?
}
