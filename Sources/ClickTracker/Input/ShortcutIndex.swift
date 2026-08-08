import Foundation

/// One entry in an app's menus, reduced to the two things worth reading: what
/// it is called, and what key equivalent invokes it.
///
/// A protocol so the walk over the tree can be tested against a menu written
/// out by hand. The real one is an accessibility element belonging to another
/// process, which no test can construct.
protocol MenuNode {
    var title: String? { get }
    var chord: Chord? { get }
    var children: [Self] { get }
}

/// What each of an app's shortcuts is called, so `⇧⌘S` can be shown as
/// `Save As…`.
///
/// The chord is the key: several menu items can share a name (`Close`) but a
/// working shortcut is unique within an app, which is what makes the lookup
/// unambiguous in the direction it is actually used.
struct ShortcutIndex: Sendable, Equatable {

    /// Ceiling on how much of a menu tree is walked.
    ///
    /// Each step is an interprocess call, and some apps carry thousands of items
    /// once every submenu and recent-documents list is counted. A shortcut worth
    /// naming is near the top; this stops a pathological app from turning one
    /// key press into a minute of traffic.
    static let limit = 1_500

    private var actions: [Chord: String]

    init(_ actions: [Chord: String] = [:]) {
        self.actions = actions
    }

    var isEmpty: Bool { actions.isEmpty }
    var count: Int { actions.count }

    func action(for chord: Chord) -> String? { actions[chord] }

    /// Walks a menu bar breadth first, collecting everything that has both a
    /// name and a key equivalent.
    ///
    /// Breadth first on purpose. The interesting shortcuts live directly under
    /// File and Edit, and the deep ends of the tree are recent documents and
    /// window lists - so if the ceiling is going to cut something off, this is
    /// the order that makes it cut off the right things.
    static func build<Node: MenuNode>(from root: Node) -> ShortcutIndex {
        var actions: [Chord: String] = [:]
        var queue = root.children
        var visited = 0

        while !queue.isEmpty, visited < limit {
            let node = queue.removeFirst()
            visited += 1

            if let chord = node.chord, let title = node.title, !title.isEmpty {
                // First writer wins. The earlier item is the shallower one, and
                // a shortcut listed twice is listed most plainly the first time.
                if actions[chord] == nil { actions[chord] = title }
            }
            queue.append(contentsOf: node.children)
        }
        return ShortcutIndex(actions)
    }
}
