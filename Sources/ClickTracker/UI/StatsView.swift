import SwiftUI

/// The session breakdown: headline numbers on top, a ranked bar list below.
struct StatsView: View {
    let session: Session
    var onReset: () -> Void
    var onExport: () -> Void

    @State private var query = ""
    @State private var sort: SortOrder = .count

    enum SortOrder: String, CaseIterable, Identifiable {
        case count = "Count"
        case key = "Key"
        case recent = "Recent"
        var id: String { rawValue }
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            controls
            Divider()
            content
        }
        // Ideal sizes drive the window's opening dimensions; minimums keep the
        // header tiles and the bar column from being squeezed into nonsense.
        .frame(minWidth: 620, idealWidth: 760, minHeight: 420, idealHeight: 580)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    // MARK: - Header

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(session.totalPresses.formatted())
                .font(.system(size: 30, weight: .semibold, design: .rounded))
                .monospacedDigit()
            Text(session.totalPresses == 1 ? "key press this session" : "key presses this session")
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
    }

    // MARK: - Controls

    private var controls: some View {
        HStack(spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField("Filter keys", text: $query)
                    .textFieldStyle(.plain)
                if !query.isEmpty {
                    Button {
                        query = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.tertiary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(RoundedRectangle(cornerRadius: 7).fill(Color(nsColor: .controlBackgroundColor)))
            .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(Color(nsColor: .separatorColor)))
            .frame(width: 200)

            Picker("", selection: $sort) {
                ForEach(SortOrder.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()

            Spacer()

            Button("Export CSV…", action: onExport)
                .fixedSize()
                .disabled(session.totalPresses == 0)
            Button("Reset", action: onReset)
                .fixedSize()
                .disabled(session.totalPresses == 0)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    // MARK: - List

    private var rows: [(key: KeyIdentity, count: Int)] {
        var entries = session.ranked
        if !query.isEmpty {
            entries = entries.filter {
                $0.key.name.localizedCaseInsensitiveContains(query) || $0.key.symbol.localizedCaseInsensitiveContains(query)
            }
        }
        switch sort {
        case .count:
            break
        case .key:
            entries.sort { $0.key.name.localizedStandardCompare($1.key.name) == .orderedAscending }
        case .recent:
            entries.sort { (session.lastPressed[$0.key] ?? .distantPast) > (session.lastPressed[$1.key] ?? .distantPast) }
        }
        return entries
    }

    @ViewBuilder
    private var content: some View {
        let rows = rows
        if rows.isEmpty {
            emptyState
        } else {
            let maxCount = rows.map(\.count).max() ?? 1
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(Array(rows.enumerated()), id: \.element.key) { index, entry in
                        StatsRow(
                            rank: index + 1,
                            key: entry.key,
                            count: entry.count,
                            fill: Double(entry.count) / Double(maxCount)
                        )
                        .background(index.isMultiple(of: 2) ? Color.clear : Color.primary.opacity(0.03))
                    }
                }
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: session.totalPresses == 0 ? "keyboard" : "magnifyingglass")
                .font(.system(size: 34, weight: .light))
                .foregroundStyle(.tertiary)
            Text(session.totalPresses == 0 ? "No keys pressed yet" : "No keys match “\(query)”")
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Pieces

private struct StatsRow: View {
    let rank: Int
    let key: KeyIdentity
    let count: Int
    let fill: Double

    var body: some View {
        HStack(spacing: 12) {
            Text("\(rank)")
                .font(.system(size: 11))
                .monospacedDigit()
                .foregroundStyle(.tertiary)
                .frame(width: 26, alignment: .trailing)

            Text(key.symbol)
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(width: 46, height: 28)
                .background(RoundedRectangle(cornerRadius: 7).fill(Color.primary.opacity(0.07)))
                .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(Color.primary.opacity(0.08)))

            Text(key.isSelfDescribing ? "" : key.name)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .frame(width: 120, alignment: .leading)

            Capsule()
                .fill(Color.accentColor.opacity(0.22))
                .frame(width: max(2, 180 * fill), height: 8)
                .frame(width: 180, alignment: .leading)

            Spacer(minLength: 0)

            Text(count.formatted())
                .font(.system(size: 13, weight: .medium))
                .monospacedDigit()
                .frame(width: 56, alignment: .trailing)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
    }
}
