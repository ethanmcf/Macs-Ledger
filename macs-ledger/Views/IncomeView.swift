import SwiftUI

/// Income for one year: the year's total, then every entry with its note. Tap to edit, swipe to delete.
/// Opened from the Income vs spending card on Trends.
struct IncomeView: View {
    @Environment(LedgerStore.self) private var store

    @State private var year = Month.current.year
    @State private var editing: Income?
    @State private var addingIncome = false

    private let currencyCode = "CAD"

    /// Years that have income, plus this year, newest first.
    private var years: [Int] {
        Set(store.incomes.map(\.year) + [Month.current.year]).sorted(by: >)
    }

    var body: some View {
        let entries = store.incomes(inYear: year)

        List {
            Section {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Earned in \(String(year))")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Text(store.totalIncome(inYear: year), format: .currency(code: currencyCode))
                            .font(.title.weight(.bold))
                            .monospacedDigit()
                    }
                    Spacer()
                    // Year switcher, only once there's more than one year to pick from.
                    if years.count > 1 {
                        Menu {
                            Picker("Year", selection: $year) {
                                ForEach(years, id: \.self) { Text(String($0)).tag($0) }
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Text(String(year))
                                Image(systemName: "chevron.up.chevron.down")
                                    .font(.caption2.weight(.semibold))
                            }
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(Capsule().fill(Color.appAccent.opacity(0.12)))
                            .foregroundStyle(Color.appAccent)
                        }
                    }
                }
                .padding(.vertical, 4)
            }

            if !entries.isEmpty {
                Section {
                    ForEach(entries) { income in
                        Button { editing = income } label: { IncomeRow(income: income, currencyCode: currencyCode) }
                            .buttonStyle(.plain)
                            .swipeActions {
                                Button("Delete", systemImage: "trash", role: .destructive) {
                                    store.deleteIncome(income)
                                }
                            }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .overlay {
            if entries.isEmpty {
                ContentUnavailableView(
                    "No income in \(String(year))",
                    systemImage: "banknote",
                    description: Text("Tap + to record money coming in.")
                )
                .allowsHitTesting(false) // keep the year switcher above it tappable
            }
        }
        .navigationTitle("Income")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Add Income", systemImage: "plus") { addingIncome = true }
            }
        }
        .sheet(item: $editing) { income in
            EditIncomeView(income: income)
        }
        .sheet(isPresented: $addingIncome) {
            EditIncomeView(income: nil, defaultYear: year)
        }
    }
}

/// One income entry: date and note on the left, amount on the right.
private struct IncomeRow: View {
    let income: Income
    let currencyCode: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(income.date, format: .dateTime.month(.abbreviated).day())
                    .font(.subheadline.weight(.medium))
                if !income.note.isEmpty {
                    Text(income.note)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }
            Spacer()
            Text(income.amount, format: .currency(code: currencyCode))
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(.green)
        }
        .contentShape(Rectangle())
    }
}

/// Sheet for adding income (when `income` is nil) or changing or deleting an entry.
struct EditIncomeView: View {
    @Environment(LedgerStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let income: Income?

    @State private var amount: String
    @State private var date: Date
    @State private var note: String
    @State private var confirmingDelete = false
    @State private var errorMessage: String?
    @FocusState private var amountFocused: Bool

    /// - Parameter defaultYear: For a new entry, the year being viewed. Past years default to Dec 31 so the entry
    ///   lands in that year.
    init(income: Income?, defaultYear: Int = Month.current.year) {
        self.income = income
        _amount = State(initialValue: income?.amount.formatted(.number.precision(.fractionLength(2)).grouping(.never)) ?? "")
        _note = State(initialValue: income?.note ?? "")
        let startDate: Date
        if let income {
            startDate = income.date
        } else if defaultYear == Month.current.year {
            startDate = .now
        } else {
            startDate = Calendar.current.date(from: DateComponents(year: defaultYear, month: 12, day: 31)) ?? .now
        }
        _date = State(initialValue: startDate)
    }

    private var parsedAmount: Decimal? {
        guard let value = Decimal(string: amount, locale: .current), value > 0 else { return nil }
        return value
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 4) {
                        Text("$").foregroundStyle(.secondary)
                        TextField("0.00", text: $amount)
                            .keyboardType(.decimalPad)
                            .monospacedDigit()
                            .focused($amountFocused)
                    }
                    .font(.title2.weight(.semibold))
                }
                Section {
                    DatePicker("Date", selection: $date, displayedComponents: .date)
                }
                Section("Note") {
                    TextField("e.g. Paycheque, tax refund", text: $note, axis: .vertical)
                        .lineLimit(1...5)
                }
                if income != nil {
                    Section {
                        Button("Delete Income", role: .destructive) { confirmingDelete = true }
                            .frame(maxWidth: .infinity)
                    }
                }
            }
            .navigationTitle(income == nil ? "Add Income" : "Edit Income")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                        .disabled(parsedAmount == nil)
                }
            }
            .confirmationDialog("Delete this income?", isPresented: $confirmingDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    if let income { store.deleteIncome(income) }
                    dismiss()
                }
            }
            .alert("Couldn't save", isPresented: .constant(errorMessage != nil)) {
                Button("OK") { errorMessage = nil }
            } message: {
                Text(errorMessage ?? "")
            }
            .onAppear { if income == nil { amountFocused = true } }
        }
        .fontDesign(.rounded)
    }

    private func save() {
        guard let value = parsedAmount else { return }
        do {
            if let income {
                try store.updateIncome(income, amount: value, date: date, note: note)
            } else {
                try store.addIncome(amount: value, date: date, note: note)
            }
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
