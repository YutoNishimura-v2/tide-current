import CoreGraphics

public enum TideChartLabelPlacement {
    /// Packs a band's measured labels into rows, keeping their centers near their times.
    /// The first row is nearest the graph. Extra rows increase the band's height.
    public static func frames(minutes: [Int], sizes: [CGSize], width: CGFloat) -> [CGRect] {
        let gap: CGFloat = 4
        let rowHeight = (sizes.map(\.height).max() ?? 0) + gap
        var placed: [CGRect] = []
        for (minute, size) in zip(minutes, sizes) {
            let labelWidth = min(size.width, width)
            let center = width * CGFloat(minute) / 1440
            let x = max(0, min(center - labelWidth / 2, width - labelWidth))
            var rect = CGRect(x: x, y: 0, width: labelWidth, height: size.height)
            while placed.contains(where: { $0.intersects(rect.insetBy(dx: -gap, dy: 0)) }) {
                rect.origin.y += rowHeight
            }
            placed.append(rect)
        }
        return placed
    }
}
