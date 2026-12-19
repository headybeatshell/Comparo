import SwiftUI

/// Cream square with two overlapping black rings (Ghost: two sounds on top of each other).
struct GhostLogo: View {
    var body: some View {
        ZStack {
            Rectangle().fill(Color.acInk)
            ZStack {
                Circle().strokeBorder(Color.acBackground, lineWidth: 2).frame(width: 13, height: 13).offset(x: -4)
                Circle().strokeBorder(Color.acBackground, lineWidth: 2).frame(width: 13, height: 13).offset(x: 4)
            }
        }
        .frame(width: 30, height: 30)
        .accessibilityHidden(true)
    }
}
