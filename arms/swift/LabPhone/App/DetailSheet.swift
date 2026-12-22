import SwiftUI

extension View {
    /// SH5: a detail opens as a sheet that rests at half height and drags to full.
    func detailSheet<Item: Identifiable, Detail: View>(
        item: Binding<Item?>, @ViewBuilder detail: @escaping (Item) -> Detail
    ) -> some View {
        sheet(item: item) { item in
            detail(item)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
    }
}
