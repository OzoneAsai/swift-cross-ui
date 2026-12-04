# ModelObserver batching benchmark

The optimization is adapted from [WellSpent-OC/swift-cross-ui@6d4f212](https://github.com/WellSpent-OC/swift-cross-ui/commit/6d4f212a325cea66b05952c04d804efbb6c89653), discussed in [upstream issue #791](https://github.com/moreSwift/swift-cross-ui/issues/791). Baseline: moreSwift/swift-cross-ui@d624dcce32f7d9670d59cf87eb821fdc60c63a42.

This standalone harness compiles the actual ModelObserver.swift from either revision against ObservationPolyfillCore, with a minimal deterministic backend queue and native Apple Observation. It is not a rendering or application benchmark. The queue alternates forward and reverse delivery. It checks that every view sees the newest state, unrelated observation is not refreshed, and two mutations before delivery retain the latest value. The optimized build additionally checks that redundant descendant callbacks are eliminated.

## Results

Apple M1, arm64 macOS, Swift 6.4 in Swift 5 language mode, `-O`, linked with existing Debug ObservationPolyfillCore object files. Five paired runs following one initial pair. Median reported.

| Metric | Baseline | Batching |
|---|---:|---:|
| Elapsed time for 200 updates (ms) | 109.17 | 79.18 |
| Total synthetic node layout calls (including initial and final update) | 24,510 | 16,362 |
| Main-thread queue submissions | 24,391 | 202 |
| Redundant descendant callbacks | 8,148 | 0 |

These are synthetic counts and elapsed wall times, not CPU utilization measurements. Actual app performance, AppKit/UIKit rendering, and other backends need separate profiling.

## Reproduction

Compile `Benchmark.swift` alongside the baseline or modified `Sources/SwiftCrossUI/State/ModelObserver.swift` using `swiftc -O -swift-version 5`, the module search path for the built ObservationPolyfillCore module, and the object files (or library) for ObservationPolyfillCore and its dependencies. Add `-D OPTIMIZED` only when compiling the modified implementation.

For the local NativeCross Apple-profile swift-build output on macOS, the exact dependency object directories were:

- `App/.build/out/Intermediates.noindex/swift-observation.build/Debug/ObservationPolyfillCore-t.build/Objects-normal/arm64`
- `App/.build/out/Intermediates.noindex/swift-issue-reporting.build/Debug/IssueReporting-t.build/Objects-normal/arm64`
- `App/.build/out/Intermediates.noindex/xctest-dynamic-overlay.build/Debug/_IssueReporting-t.build/Objects-normal/arm64`

Pass `-I App/.build/out/Products/Debug` and all `*.o` files from those three directories. Run both resulting executables five or more times. The harness requires macOS 14 or newer for native Observation. No GUI is started.
