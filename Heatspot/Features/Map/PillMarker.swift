import Foundation
#if canImport(GoogleMaps)
import GoogleMaps
import UIKit

/// Builds reusable white capsule pill marker icons for the map (Section 5, 12).
/// Live pills are white with dark text; planned pills carry a faint blue tint + dot.
enum PillMarker {

    // Status dot colors (match the heat gradients): live = light red, planned = blue.
    private static let liveDot = UIColor(red: 1.00, green: 0.30, blue: 0.33, alpha: 1)
    private static let plannedDot = UIColor(red: 0.24, green: 0.56, blue: 0.97, alpha: 1)

    /// Marker for a live place aggregate. Returns nil below K (defense in depth).
    static func live(for agg: HeatAggregate) -> GMSMarker? {
        guard agg.meetsKAnonymity, let label = agg.pillLabel else { return nil }
        let marker = GMSMarker(position: agg.coordinate)
        marker.icon = image(text: label, dotColor: liveDot, tint: nil)
        marker.groundAnchor = CGPoint(x: 0.5, y: 1.0)
        marker.userData = MarkerPayload.place(agg.placeId)
        marker.zIndex = Int32(agg.liveCount) // busier places draw on top
        return marker
    }

    /// Marker for a planned event (e.g. "6 PM · Wall Ball").
    static func planned(for event: PlannedEvent) -> GMSMarker {
        let time = Self.timeFormatter.string(from: event.scheduledAt)
        let text = "\(time) · \(event.primaryTagLabel)"
        let marker = GMSMarker(position: event.coordinate)
        marker.icon = image(text: text, dotColor: plannedDot,
                            tint: plannedDot.withAlphaComponent(0.10))
        marker.groundAnchor = CGPoint(x: 0.5, y: 1.0)
        marker.userData = MarkerPayload.planned(event.id)
        marker.zIndex = Int32(event.interestedCount)
        return marker
    }

    enum MarkerPayload {
        case place(UUID)
        case planned(UUID)
    }

    private static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "h a"
        return f
    }()

    // MARK: - Rendering

    /// A clean white (light) / dark capsule with a leading status dot, hairline border,
    /// and one soft drop shadow. Rendered at screen scale (crisp on retina).
    private static func image(text: String, dotColor: UIColor, tint: UIColor?) -> UIImage {
        let font = UIFont.systemFont(ofSize: 13, weight: .semibold)
        let dotDiameter: CGFloat = 7
        let dotGap: CGFloat = 6
        let hPad: CGFloat = 13, vPad: CGFloat = 8
        let shadowPad: CGFloat = 6

        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: UIColor.label,
            .kern: 0.1
        ]
        let textSize = (text as NSString).size(withAttributes: attrs)
        let contentWidth = dotDiameter + dotGap + ceil(textSize.width)
        let pillSize = CGSize(width: contentWidth + hPad * 2,
                              height: ceil(textSize.height) + vPad * 2)
        let canvas = CGSize(width: pillSize.width + shadowPad * 2,
                            height: pillSize.height + shadowPad * 2)

        let format = UIGraphicsImageRendererFormat.preferred()
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(size: canvas, format: format)
        return renderer.image { ctx in
            let cg = ctx.cgContext
            let rect = CGRect(x: shadowPad, y: shadowPad - 1,
                              width: pillSize.width, height: pillSize.height)
            let path = UIBezierPath(roundedRect: rect, cornerRadius: rect.height / 2)

            // 1) Soft shadow under an opaque base.
            cg.saveGState()
            cg.setShadow(offset: CGSize(width: 0, height: 2), blur: 6,
                         color: UIColor.black.withAlphaComponent(0.20).cgColor)
            UIColor.systemBackground.setFill()
            path.fill()
            cg.restoreGState()

            // 2) Optional faint tint (planned) on top of the base, no shadow.
            if let tint {
                tint.setFill()
                path.fill()
            }

            // 3) Hairline border for crispness on busy map areas.
            UIColor.label.withAlphaComponent(0.10).setStroke()
            path.lineWidth = 1
            path.stroke()

            // 4) Leading status dot, vertically centered.
            let dotRect = CGRect(x: rect.minX + hPad,
                                 y: rect.midY - dotDiameter / 2,
                                 width: dotDiameter, height: dotDiameter)
            dotColor.setFill()
            UIBezierPath(ovalIn: dotRect).fill()

            // 5) Label.
            let textOrigin = CGPoint(x: dotRect.maxX + dotGap,
                                     y: rect.midY - textSize.height / 2)
            (text as NSString).draw(at: textOrigin, withAttributes: attrs)
        }
    }
}
#endif
