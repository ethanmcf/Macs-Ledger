import SwiftUI

/// Trends: this year against all time (average month, per category, and totals), every past month (tap one for its
/// breakdown), then a card per earlier year.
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
            VStack(alignment: .leading, spacing: 28) {
                yearVsAllTime
                previousMonths
                previousYears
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

    /// Earlier years with spending, newest first. The monthly average counts only months that have spending.
    private var previousYearTotals: [YearTotal] {
        Dictionary(grouping: monthTotals.filter { $0.month.year < month.year }, by: \.month.year)
            .map { year, months in
                let spent = months.reduce(Decimal(0)) { $0 + $1.amount }
                return YearTotal(year: year, total: spent, monthlyAverage: spent / Decimal(months.count))
            }
            .sorted { $0.year > $1.year }
    }

    private func share(_ amount: Decimal, of whole: Decimal) -> Double {
        guard whole > 0 else { return 0 }
        return (amount / whole).doubleValue
    }

    // MARK: - Sections

    /// Side by side: this year's average month (overall and per category) against all time, then totals.
    /// Averages use complete months only; totals include this month so far.
    private var yearVsAllTime: some View {
        let yearMonths = store.completeMonths(from: Month(year: month.year, month: 1))
        let allMonths = store.completeMonths()
        let yearAverage = store.monthlyAverage(over: yearMonths)
        let yearByCategory = Dictionary(store.categoryAverages(over: yearMonths).map { ($0.id, $0.amount) },
                                        uniquingKeysWith: { first, _ in first })
        let yearSpent = store.expenses
            .filter { $0.monthKey / 100 == month.year && $0.monthKey <= month.key }
            .reduce(Decimal(0)) { $0 + $1.amount }
        let allSpent = store.expenses.reduce(Decimal(0)) { $0 + $1.amount }

        return Card(title: "This year vs all time") {
            if let allAverage = store.monthlyAverage(over: allMonths) {
                Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 12) {
                        GridRow {
                            Color.clear.gridCellUnsizedAxes([.horizontal, .vertical])
                            columnHeader("This year")
                            columnHeader("All time")
                        }
                        GridRow {
                            Text("Average month")
                                .font(.subheadline.weight(.semibold))
                            yearCell(yearAverage, comparedWith: allAverage, bold: true)
                            amountCell(allAverage, bold: true)
                        }
                        Divider().gridCellUnsizedAxes(.horizontal)
                        // Every category with spending in a complete month, by all-time average.
                        ForEach(store.categoryAverages(over: allMonths)) { category in
                            GridRow {
                                Label(category.name, systemImage: category.icon)
                                    .font(.subheadline)
                                    .labelStyle(CategoryLabelStyle(accent: accent))
                                    .lineLimit(1)
                                yearCell(yearAverage == nil ? nil : yearByCategory[category.id] ?? 0,
                                         comparedWith: category.amount)
                                amountCell(category.amount)
                            }
                        }
                        Divider().gridCellUnsizedAxes(.horizontal)
                        GridRow {
                            Text("Spent")
                                .font(.subheadline.weight(.semibold))
                            amountCell(yearSpent, bold: true)
                            amountCell(allSpent, bold: true)
                        }
                }
            } else {
                EmptyCardMessage("Comparisons appear once your first month is over")
            }
        }
    }

    private func columnHeader(_ title: String) -> some View {
        Text(title)
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
            .gridColumnAlignment(.trailing)
    }

    private func amountCell(_ amount: Decimal?, bold: Bool = false) -> some View {
        Group {
            if let amount {
                Text(amount, format: .currency(code: currencyCode).precision(.fractionLength(0)))
            } else {
                Text("—").foregroundStyle(.secondary)
            }
        }
        .font(.subheadline.weight(bold ? .semibold : .regular))
        .monospacedDigit()
        .lineLimit(1)
    }

    /// This year's amount, with how it differs from all time underneath ("▲ 12%" orange, "▼ 5%" green).
    private func yearCell(_ amount: Decimal?, comparedWith allTime: Decimal, bold: Bool = false) -> some View {
        VStack(alignment: .trailing, spacing: 1) {
            amountCell(amount, bold: bold)
            if let amount, allTime > 0 {
                let change = ((amount - allTime) / allTime).doubleValue
                if abs(change) >= 0.005 {
                    Text("\(change > 0 ? "▲" : "▼") \(abs(change).formatted(.percent.precision(.fractionLength(0))))")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(change > 0 ? Color.orange : Color.green)
                }
            }
        }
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

    /// One card per earlier year, or a placeholder card when there are none.
    @ViewBuilder
    private var previousYears: some View {
        let rows = previousYearTotals
        if rows.isEmpty {
            Card(title: "Previous years") {
                EmptyCardMessage("Past years will appear here")
            }
        } else {
            VStack(alignment: .leading, spacing: 12) {
                Text("Previous years")
                    .font(.headline)
                    .padding(.leading, 4)
                ForEach(rows, id: \.year) { row in
                    Card(title: String(row.year)) {
                        HStack(spacing: 16) {
                            yearSummaryStat("Total spent", row.total)
                            Divider()
                            yearSummaryStat("Monthly average", row.monthlyAverage)
                        }
                        .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }

    /// Labeled value used in the year cards.
    private func yearSummaryStat(_ label: String, _ value: Decimal) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            Text(value, format: .currency(code: currencyCode))
                .font(.title3.weight(.bold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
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
}
