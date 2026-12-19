import Foundation

/// The schedule panel's size in points: the size the person dragged, as Chatta's window, independent of
/// the text scale (⌘+ and ⌘− change only the text). The card fills the window, so its edges are the resize edges.
public enum SchedulePanelSize {
    public static let standard = CGSize(width: 600, height: 680)
    public static let minimum = CGSize(width: 600, height: 520)
    /// Below this height the card cannot show its header, a few rows and the footer.
    public static let floorHeight: CGFloat = 400

    /// `available` is the room on the screen: its width less margins, and the height below the panel's top.
    public static func size(stored: CGSize?, available: CGSize) -> CGSize {
        let wanted = stored ?? standard
        let width = min(max(wanted.width, minimum.width), available.width)
        let height = max(floorHeight, min(max(wanted.height, minimum.height), available.height))
        return CGSize(width: width, height: height)
    }

    /// The smallest size dragging may reach, never more than the screen allows.
    public static func minimumSize(available: CGSize) -> CGSize {
        CGSize(width: min(minimum.width, available.width),
               height: min(minimum.height, max(floorHeight, available.height)))
    }

    /// The size to remember after a drag.
    public static func stored(from size: CGSize) -> CGSize {
        CGSize(width: size.width.rounded(), height: size.height.rounded())
    }
}
