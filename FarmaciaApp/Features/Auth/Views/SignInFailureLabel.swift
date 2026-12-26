import SwiftUI
import FarmaciaKit

struct SignInFailureLabel: View {
    let failure: SignInFailure

    var body: some View {
        VStack(spacing: 2) {
            StatusLabel(failure.title, tone: failure.isConnection ? .caution : .critical,
                        systemImage: failure.isConnection ? "wifi.slash" : nil)
                .font(.footnote.weight(.semibold))
                .frame(maxWidth: .infinity)
            if !failure.text.isEmpty {
                Text(failure.text).font(.footnote).foregroundStyle(Color.ds.ink2).multilineTextAlignment(.center)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
