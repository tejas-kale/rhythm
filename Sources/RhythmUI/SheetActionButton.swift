import SwiftUI

struct SheetActionButton: View {
    enum Kind {
        case dismiss
        case confirm
    }

    let title: LocalizedStringKey
    let kind: Kind
    let action: () -> Void

    init(_ title: LocalizedStringKey, _ kind: Kind, action: @escaping () -> Void) {
        self.title = title
        self.kind = kind
        self.action = action
    }

    var body: some View {
        #if os(iOS)
        Button(action: action) {
            Label(title, systemImage: kind == .dismiss ? "xmark" : "checkmark")
                .labelStyle(.iconOnly)
        }
        #else
        Button(title, action: action)
        #endif
    }
}
