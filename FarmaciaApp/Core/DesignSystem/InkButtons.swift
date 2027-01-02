import SwiftUI

// Blue means selected (design system). What you tap to act is ink.

extension View {
    /// A filled ink button; the label turns with the ink in dark mode.
    func inkProminent() -> some View {
        buttonStyle(.borderedProminent)
            .tint(Color.ds.ink)
            .foregroundStyle(Color.ds.paper)
    }
}

/// The boards' "+" at the top of a screen: a filled ink circle.
struct ToolbarAddButton: View {
    let title: String
    let action: () -> Void

    init(_ title: String, action: @escaping () -> Void) {
        self.title = title
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: "plus")
                .labelStyle(.iconOnly)
                .foregroundStyle(Color.ds.paper)
        }
        .buttonStyle(.borderedProminent)
        .buttonBorderShape(.circle)
        .tint(Color.ds.ink)
    }
}

/// A text link, "Ver todos ›".
struct InkLinkLabel: View {
    let text: String

    var body: some View {
        HStack(spacing: DS.Space.s2) {
            Text(text)
            Image(systemName: "chevron.right")
                .imageScale(.small)
                .foregroundStyle(Color.ds.muted)
                .accessibilityHidden(true)
        }
        .fontWeight(.semibold)
        .foregroundStyle(Color.ds.ink)
        .frame(minHeight: DS.minTapSize)
        .contentShape(.rect)
    }
}

/// The full-width pill at the bottom of a screen: `ink` for the main action, outlined for the other one.
struct CapsuleLabel: View {
    let title: String
    let isPrimary: Bool

    init(_ title: String, isPrimary: Bool = true) {
        self.title = title
        self.isPrimary = isPrimary
    }

    var body: some View {
        Text(title)
            .font(.subheadline.weight(.semibold))
            .multilineTextAlignment(.center)
            .foregroundStyle(isPrimary ? Color.ds.card : Color.ds.ink)
            .padding(.horizontal, DS.Space.s5)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(isPrimary ? Color.ds.ink : Color.ds.card, in: .capsule)
            .overlay { if !isPrimary { Capsule().strokeBorder(Color.ds.line) } }
            .contentShape(.capsule)
    }
}
