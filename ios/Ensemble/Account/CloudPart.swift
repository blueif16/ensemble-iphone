import SwiftUI

/// What our cloud has of the person's, and what leaves when, which opens the days
struct CloudPart: View {
    let has: Has
    @State private var opens = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PartHead(A.inCloud)
            VStack(alignment: .leading, spacing: 6) {
                Text(A.cloudHas(has)).type(.body).foregroundStyle(.ink)
                Text(A.onlyYours).type(.small).foregroundStyle(.ink2)
            }
            .padding(.horizontal, Space.edge)
            if has.sum.any {
                Button { opens = true } label: { ItemRow(A.whatLeaves, about: A.whatLeavesBody(Days(has))) }.buttonStyle(RowButton()).padding(.top, 12)
                    .sheet(isPresented: $opens) { CloudSheet(has: has) }
            }
        }
    }
}

/// When it goes, how much it is together, and from which computer
private struct CloudSheet: View {
    let has: Has

    var body: some View {
        let days = Days(has)
        SheetPage(A.whatLeaves, fits: true) {
            Text(A.whatLeavesBody(days)).type(.body).foregroundStyle(.ink2).padding(.horizontal, Space.edge).padding(.bottom, 12)
            ForEach(days.all.filter { !$0.isEmpty }) { ItemRow($0.name, about: A.both($0.n, $0.files.count)) }
            ItemRow(A.inCloud, value: A.much(has))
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
