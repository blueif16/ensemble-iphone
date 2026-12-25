import SwiftUI

/// One device: since when it is there or away, what our cloud has from it, and what the others can open of it while it is on and while it is off
struct DeviceSheet: View {
    let device: Has.Device
    let has: Has
    @State private var on: Bool

    init(device: Has.Device, has: Has) {
        (self.device, self.has) = (device, has)
        _on = State(initialValue: device.online)
    }

    var body: some View {
        let its = Has.Sum(has.copies(of: device.id)), others = has.devices.count - 1
        SheetPage(device.name) {
            VStack(alignment: .leading, spacing: 12) {
                Text(A.added(device)).type(.body).foregroundStyle(.ink2)
                Text(device.isPhone ? A.phoneKeeps : A.deviceLead(its, others: others)).type(.body).foregroundStyle(.ink)
            }
            .padding(.horizontal, Space.edge)
            if !device.isPhone, others > 0 {
                PartHead(A.opens)
                Picks(all: [true, false], picked: on) { $0 ? A.whileOn : A.whileOff } pick: { on = $0 }
                    .dynamicTypeSize(...DynamicTypeSize.xLarge).padding(.horizontal, Space.edge).padding(.vertical, 8)
                ForEach(A.gets(its, on: on), id: \.what) { ItemRow($0.what, about: $0.how) }
            }
            if !device.isPhone, !its.files.isEmpty {
                PartHead(A.filesHead(its.files))
                Text(A.filesLead(its)).type(.small).foregroundStyle(.ink2).padding(.horizontal, Space.edge).padding(.bottom, 8)
                ForEach(its.files.indices, id: \.self) { ItemRow(A.size(its.files[$0].bytes), about: A.fileGoes(its.files[$0])) }
            }
            if !has.computers.isEmpty { Text(A.where_).type(.small).foregroundStyle(.ink2).padding(.horizontal, Space.edge).padding(.top, 24) }
        }
    }
}
