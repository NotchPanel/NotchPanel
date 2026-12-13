import SwiftUI

@available(macOS 14.2, *)
struct PluginsView: View {
    @ObservedObject private var store = PluginStore.shared
    @ObservedObject var engine: MixerEngine

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Plugins")
                    .font(.system(size: 13, weight: .medium))
                Spacer(minLength: 8)
                Button("Reload") { store.reload() }
                    .buttonStyle(.plain)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                Button("Folder") { store.revealFolder() }
                    .buttonStyle(.plain)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, NotchMetrics.contentInset)
            .frame(height: NotchMetrics.moduleHeader)

            if store.plugins.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "puzzlepiece.extension")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(.tertiary)
                    Text("No plugins")
                        .font(.system(size: 13, weight: .medium))
                    Text("Add JSON files to the Plugins folder.")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(store.plugins) { plugin in
                            Button {
                                store.run(plugin, engine: engine)
                            } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: plugin.symbol)
                                        .font(.system(size: 14, weight: .medium))
                                        .foregroundStyle(.secondary)
                                        .frame(width: 28, height: 28)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(plugin.name)
                                            .font(.system(size: 13, weight: .medium))
                                            .foregroundStyle(.primary)
                                        Text(plugin.action.rawValue)
                                            .font(.system(size: 11))
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Image(systemName: "play.fill")
                                        .font(.system(size: 10, weight: .semibold))
                                        .foregroundStyle(.secondary)
                                }
                                .padding(.horizontal, NotchMetrics.contentInset)
                                .frame(height: NotchMetrics.row)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .scrollBounceBehavior(.basedOnSize)
                .scrollContentBackground(.hidden)
                .frame(maxHeight: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onAppear { store.reload() }
    }
}
