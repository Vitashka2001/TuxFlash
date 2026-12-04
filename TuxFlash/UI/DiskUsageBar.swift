import SwiftUI

/// Used / free space of the selected stick: a slim bar split by partition, like
/// Disk Utility's, and a legend underneath. Hovering a part names the partition.
struct DiskUsageBar: View {
    let usage: DiskUsage

    private enum Style {
        static let used = Color.accentColor
        static let free = Color.accentColor.opacity(0.25)
        static let unmounted = Color(nsColor: .systemGray).opacity(0.75)
        static let track = Color.primary.opacity(0.08)
        static let height: CGFloat = 6
        /// Gap between partitions; the track shows through.
        static let divider: CGFloat = 1.5
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            bar
            legend
        }
        .animation(.easeInOut(duration: 0.35), value: usage)
    }

    // MARK: Bar

    private var bar: some View {
        GeometryReader { geo in
            HStack(spacing: 0) {
                ForEach(usage.segments) { segment in
                    segmentView(segment)
                        .padding(.trailing, Style.divider)
                        .frame(width: width(of: segment.size, in: geo.size.width))
                        .help(segment.title)
                }
                Style.track.opacity(0) // the track itself shows the unallocated rest
                    .contentShape(Rectangle())
                    .help(L("Не розмічено: %@", ByteFormat.size(usage.unallocated)))
            }
        }
        .frame(height: Style.height)
        .background(Style.track)
        .clipShape(Capsule())
        .accessibilityElement()
        .accessibilityLabel(L("Зайнятість флешки"))
        .accessibilityValue(legendItems.map(\.text).joined(separator: ", "))
    }

    @ViewBuilder
    private func segmentView(_ segment: DiskUsage.Segment) -> some View {
        switch segment.kind {
        case .mounted(let used, _):
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Style.free
                    Style.used.frame(width: geo.size.width * fraction(used, of: segment.size))
                }
            }
        case .unmounted:
            Style.unmounted
        }
    }

    private func width(of bytes: Int64, in total: CGFloat) -> CGFloat {
        guard usage.diskSize > 0 else { return 0 }
        return total * CGFloat(Double(bytes) / Double(usage.diskSize))
    }

    private func fraction(_ part: Int64, of whole: Int64) -> CGFloat {
        whole > 0 ? CGFloat(min(1, max(0, Double(part) / Double(whole)))) : 0
    }

    // MARK: Legend

    private struct LegendItem: Identifiable {
        let id: String
        let color: Color
        let outlined: Bool
        let text: String
        let help: String
    }

    private var legendItems: [LegendItem] {
        var items: [LegendItem] = []
        if usage.hasMountedVolume {
            items.append(LegendItem(id: "used", color: Style.used, outlined: false,
                                    text: L("Зайнято %@", ByteFormat.size(usage.used)),
                                    help: L("Зайнято файлами на змонтованих томах")))
            items.append(LegendItem(id: "free", color: Style.free, outlined: true,
                                    text: L("Вільно %@", ByteFormat.size(usage.free)),
                                    help: L("Вільне місце на змонтованих томах")))
        }
        // An EFI partition or the alignment gap of a normal stick is just noise here.
        if usage.unmounted > 0, !(usage.hasMountedVolume && usage.isNegligible(usage.unmounted)) {
            let parts = usage.segments.filter { $0.kind == .unmounted }.map(\.title)
            items.append(LegendItem(id: "unmounted", color: Style.unmounted, outlined: false,
                                    text: L("Не змонтовано %@", ByteFormat.size(usage.unmounted)),
                                    help: L("Розділи, які macOS не відкриває (Linux, образ ISO, службові):") + "\n" + parts.joined(separator: "\n")))
        }
        if usage.unallocated > 0, !usage.isNegligible(usage.unallocated) || usage.segments.isEmpty {
            items.append(LegendItem(id: "unallocated", color: Style.track, outlined: true,
                                    text: L("Не розмічено %@", ByteFormat.size(usage.unallocated)),
                                    help: L("Місце поза розділами — щоб ним користуватися, відформатуйте флешку")))
        }
        return items
    }

    /// With the volume name on the right when it fits whole; without it otherwise.
    private var legend: some View {
        ViewThatFits(in: .horizontal) {
            legendRow(showsVolume: true)
            legendRow(showsVolume: false)
        }
    }

    private func legendRow(showsVolume: Bool) -> some View {
        HStack(spacing: 10) {
            ForEach(legendItems) { item in
                HStack(spacing: 5) {
                    Circle()
                        .fill(item.color)
                        .overlay(Circle().strokeBorder(Color.primary.opacity(item.outlined ? 0.18 : 0), lineWidth: 0.5))
                        .frame(width: 7, height: 7)
                    Text(item.text)
                        .monospacedDigit()
                        .fixedSize()
                }
                .help(item.help)
            }
            if showsVolume, let main = usage.mainSegment {
                Spacer(minLength: 8)
                Text(main.shortTitle)
                    .foregroundStyle(.tertiary)
                    .fixedSize()
                    .help(main.title)
            } else {
                Spacer(minLength: 0)
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .lineLimit(1)
    }
}
