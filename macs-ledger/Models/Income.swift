import Foundation
import FirebaseFirestore

/// Money coming in (a paycheque, a refund, a gift). Stored at `ledgers/{key}/income/{id}`.
struct Income: Identifiable, Hashable {
    let id: String
    var amount: Decimal
    var date: Date
    var note: String

    /// The calendar year the income counts toward.
    var year: Int { Month(containing: date).year }

    init(id: String, amount: Decimal, date: Date = .now, note: String = "") {
        self.id = id
        self.amount = amount
        self.date = date
        self.note = note
    }

    init(document: QueryDocumentSnapshot) {
        let data = document.data()
        self.id = document.documentID
        self.amount = Expense.decimal(fromStored: data["amount"])
        self.date = (data["date"] as? Timestamp)?.dateValue() ?? .distantPast
        self.note = data["note"] as? String ?? ""
    }

    var fields: [String: Any] {
        [
            "amount": NSDecimalNumber(decimal: amount).doubleValue,
            "date": Timestamp(date: date),
            "note": note,
        ]
    }
}
