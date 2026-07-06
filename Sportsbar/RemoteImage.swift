import SwiftUI

/// Lightweight cached async image for team/driver/fighter logos.
/// Falls back to a placeholder symbol on failure.
struct RemoteImage: View {
    let urlString: String?
    var size: CGFloat = 20
    var fallbackSymbol: String = "sportscourt"

    var body: some View {
        Group {
            if let urlString, let url = URL(string: urlString) {
                AsyncImage(url: url) { phase in
                    switch phase {
                    case .success(let image):
                        image.resizable().scaledToFit()
                    case .failure:
                        placeholder
                    case .empty:
                        ProgressView().controlSize(.mini)
                    @unknown default:
                        placeholder
                    }
                }
            } else {
                placeholder
            }
        }
        .frame(width: size, height: size)
    }

    private var placeholder: some View {
        Image(systemName: fallbackSymbol)
            .font(.system(size: size * 0.7))
            .foregroundStyle(.secondary)
    }
}
