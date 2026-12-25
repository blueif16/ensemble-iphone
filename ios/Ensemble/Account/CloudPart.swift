import SwiftUI

/// What our cloud has of the person's and why, and how long it stays, which opens the days
struct CloudPart: View {
    let has: Has
    @State private var opens = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PartHead(A.inCloud)
            VStack(alignment: .leading, spacing: 6) {
                Text(A.cloudHas(has)).type(.body).foregroundStyle(.ink)
                Text(A.cloudLead(has)).type(.small).foregroundStyle(.ink2)
            }
            .padding(.horizontal, Space.edge)
            if has.sum.any {
                Button { opens = true } label: { ItemRow(A.howLong, about: A.howLongBody(Days(has))) }.buttonStyle(RowButton()).padding(.top, 12)
                    .sheet(isPresented: $opens) { CloudSheet(has: has) }
            }
        }
    }
}

/// When it goes, how much it is together, and from which computer
private struct CloudSheet: View {
    let has: Has

    var body: some View {
        let sum = has.sum, days = Days(has)
        SheetPage(A.howLong, fits: true) {
            Text(A.howLongBody(days)).type(.body).foregroundStyle(.ink2).padding(.horizontal, Space.edge).padding(.bottom, 12)
            ForEach(days.all.filter { !$0.isEmpty }) { ItemRow($0.name, about: A.both($0.n, $0.files)) }
            ItemRow(A.inCloud, value: "\(A.size(sum.bytes)) \(A.ofLimit(has.limit))")
            fromEach
        }
    }

    // With one computer alone it is said already
    @ViewBuilder private var fromEach: some View {
        let from = has.computers.map { ($0, Has.Sum(has.copies(of: $0.id))) }.filter(\.1.any), gone = Has.Sum(has.copiesOfRemoved)
        if gone.any || (has.computers.count > 1 && !from.isEmpty) {
            PartHead(A.fromEach)
            ForEach(from, id: \.0.id) { ItemRow($0.name, about: A.both($1), value: A.size($1.bytes)) }
            if gone.any { ItemRow(A.cap(A.removed(has)), about: A.both(gone), value: A.size(gone.bytes)) }
        }
    }
}
