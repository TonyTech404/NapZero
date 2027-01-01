import SwiftUI

/// Shows docs/PRIVACY.md, so the app and the page on the web can never say different things.
struct PrivacyView: View {
    private static let lines: [String] = {
        guard let file = Bundle.main.url(forResource: "PRIVACY", withExtension: "md"),
            let text = try? String(contentsOf: file, encoding: .utf8)
        else { return [] }
        // The title is already at the top of the screen.
        return text.split(separator: "\n").map(String.init).filter { !$0.hasPrefix("# ") }
    }()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(Self.lines, id: \.self, content: row)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(EdgeInsets(top: 8, leading: 20, bottom: 24, trailing: 20))
        }
        .navigationTitle("Privacy")
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder
    private func row(_ line: String) -> some View {
        if line.hasPrefix("## ") {
            Text(line.dropFirst(3)).font(.title3.bold()).padding(.top, 14).accessibilityAddTraits(.isHeader)
        } else if line.hasPrefix("- ") {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("•").foregroundStyle(Color.accent).accessibilityHidden(true)
                styled(line.dropFirst(2))
            }
        } else {
            styled(line[...])
        }
    }

    private func styled(_ text: Substring) -> Text {
        Text((try? AttributedString(markdown: String(text))) ?? AttributedString(text))
    }
}
