import SwiftUI

struct StatView: View {
    let number: Int
    let title: String
    let accentGreen: Color

    var body: some View {
        VStack(spacing: 6) {
            Text("\(number)").font(.system(size: 34, weight: .bold)).foregroundColor(accentGreen)
            Text(title).font(.subheadline).foregroundColor(.gray)
        }
        .padding(.vertical, 6)
    }
}
