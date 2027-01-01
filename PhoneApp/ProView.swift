import StoreKit
import SwiftUI

/// What Pro adds, what stays free, and one button to buy it.
struct ProView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.purchase) private var purchase
    private let store = ProStore.shared

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Siesta Pro").font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
                        Text("For people who nap often. Pay once, no subscription.").foregroundStyle(.secondary)
                    }
                    VStack(alignment: .leading, spacing: 18) {
                        feature("bed.double.fill", "Nap advice", "A nap that fits your break after a short sleep")
                        feature("list.bullet", "All your naps", "Free shows the last \(PhoneModel.freeNaps)")
                        feature("chart.bar.fill", "Trends", "How long you sleep and how fast you fall asleep")
                        feature("face.smiling", "Best nap length", "The length you feel best after, from your answers")
                        feature("cup.and.saucer.fill", "My breaks", "Save a break and pick it on your watch")
                        feature("square.and.arrow.up", "Export", "Your naps as a spreadsheet")
                    }
                    Label {
                        Text("Sleep detection, every nap length and all three alarms are free, always.")
                    } icon: {
                        Image(systemName: "checkmark.seal.fill").foregroundStyle(Color.accent)
                    }
                    .font(.subheadline)
                }
                .padding(EdgeInsets(top: 8, leading: 24, bottom: 24, trailing: 24))
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .safeAreaInset(edge: .bottom) { footer }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close", systemImage: "xmark") { dismiss() } }
            }
        }
        .tint(.accent)
        .task { await store.load() }
    }

    private var footer: some View {
        VStack(spacing: 10) {
            if store.isOwned {
                Label("You have Siesta Pro", systemImage: "checkmark.circle.fill").font(.headline)
            } else {
                if let message { Text(message).font(.footnote).foregroundStyle(.secondary) }
                if let product = store.product {
                    Button {
                        Task { await store.buy { try await purchase($0) } }
                    } label: {
                        Text(store.status == .buying ? "Buying…" : "Buy once for \(product.displayPrice)").wide()
                    }
                    .buttonStyle(.plain)
                    .disabled(store.status == .buying || store.status == .waiting)
                }
                #if TEST_VERSION
                    if store.product == nil, store.status != .loading {
                        Button {
                            store.isTrying.toggle()
                            if store.isTrying { dismiss() }
                        } label: {
                            Text(store.isTrying ? "Lock Pro again" : "Try Pro in this test version").wide()
                        }
                        .buttonStyle(.plain)
                    }
                #endif
                Button("Restore purchase") { Task { await store.restore() } }.font(.subheadline)
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(EdgeInsets(top: 12, leading: 24, bottom: 8, trailing: 24))
        .background(.background)
    }

    private var message: String? {
        switch store.status {
        case .notOnSale: "Pro isn't on sale yet."
        case .waiting: "Waiting for approval. Pro turns on by itself."
        case .failed(let reason): reason
        case .ready where store.product?.isFamilyShareable == true: "Shared with your family group."
        case .loading, .ready, .buying: nil
        }
    }

    private func feature(_ icon: String, _ title: String, _ detail: String) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icon).font(.title2).foregroundStyle(Color.accent).frame(width: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(detail).font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

extension View {
    /// The one main button on a screen.
    func wide() -> some View {
        font(.headline).frame(maxWidth: .infinity, minHeight: 54)
            .background(Color.accent, in: .capsule).foregroundStyle(Color.onAccent)
            .contentShape(.capsule)
    }
}
