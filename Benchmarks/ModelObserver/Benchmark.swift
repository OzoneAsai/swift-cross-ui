import Foundation
import Observation

protocol BaseAppBackend: Sendable {
    func runInMainThread(action: @escaping @MainActor () -> Void)
}

final class TestBackend: BaseAppBackend, @unchecked Sendable {
    private let lock = NSLock()
    private var queue: [@MainActor () -> Void] = []
    private(set) var scheduled = 0
    func runInMainThread(action: @escaping @MainActor () -> Void) {
        lock.lock()
        queue.append(action)
        scheduled += 1
        lock.unlock()
    }
    @MainActor func drain(reverse: Bool = false) {
        while true {
            lock.lock()
            let actions = queue
            queue.removeAll()
            lock.unlock()
            if actions.isEmpty { return }
            for action in reverse ? Array(actions.reversed()) : actions { action() }
        }
    }
}

@Observable final class State {
    var shared = 0
    var independent = 0
}

@MainActor final class Node: ModelObserver {
    var currentViewModelObservationID: UUID?
    var changes = 0
    var layouts = 0
    var value = -1
    let state: State
    let independent: Bool
    var children: [Node] = []
    init(_ state: State, independent: Bool = false) {
        self.state = state
        self.independent = independent
    }
    func layout<B: BaseAppBackend>(_ backend: B) {
        layouts += 1
        observe(with: backend) {
            value = independent ? state.independent : state.shared
            for child in children { child.layout(backend) }
        }
    }
    func viewModelDidChange<B: BaseAppBackend>(backend: B) {
        changes += 1
        layout(backend)
    }
}

@main struct Benchmark {
    @MainActor static func main() {
        let iterations = 200
        let rows = 80
        let state = State()
        let backend = TestBackend()
        let root = Node(state)
        root.children = (0..<rows).map { _ in Node(state) }
        let independent = Node(state, independent: true)
        independent.layout(backend)
        root.layout(backend)
        let start = ProcessInfo.processInfo.systemUptime
        for n in 1...iterations {
            state.shared = n
            backend.drain(reverse: n.isMultiple(of: 2))
            precondition(root.value == n && root.children.allSatisfy { $0.value == n })
        }
        let elapsed = ProcessInfo.processInfo.systemUptime - start
        precondition(independent.changes == 0)
        state.independent = 8
        backend.drain()
        precondition(independent.value == 8 && independent.changes == 1)
        state.shared = 999
        state.shared = 1000
        backend.drain()
        precondition(root.value == 1000 && root.children.allSatisfy { $0.value == 1000 })
        let layouts = root.layouts + root.children.reduce(0) { $0 + $1.layouts }
        let childChanges = root.children.reduce(0) { $0 + $1.changes }
        print("iterations=\(iterations) rows=\(rows) rootUpdates=\(root.changes) childCallbacks=\(childChanges) layouts=\(layouts) scheduled=\(backend.scheduled) elapsed_ms=\(elapsed * 1000)")
        #if OPTIMIZED
        precondition(childChanges == 0, "redundant child callbacks")
        precondition(root.changes == iterations + 1)
        precondition(backend.scheduled == iterations + 2)
        #endif
    }
}
