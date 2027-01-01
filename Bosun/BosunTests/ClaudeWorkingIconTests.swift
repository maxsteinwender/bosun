import Foundation
import Testing
@testable import Bosun

/// "Loading containers" icon and shimmer.
@MainActor
struct ClaudeWorkingIconTests {
    private let period = ClaudeWorkingIcon.period

    @Test func cratesLoadHoldAndClearInTurn() {
        let scale = { (phase: Double, index: Int) in
            ClaudeWorkingIcon.crateScale(at: phase * self.period + Double(index) * ClaudeWorkingIcon.stagger, index: index)
        }
        for index in 0..<3 {
            #expect(scale(0.02, index) == 0)              // empty
            #expect(scale(0.18, index) > 0.3)             // growing
            #expect(scale(0.18, index) < 0.7)
            #expect(scale(0.5, index) == 1)               // full
            #expect(scale(0.95, index) == 0)              // cleared
        }
        // Staggered: when the first one has just finished, the third is still growing.
        let time = 0.28 * period
        #expect(ClaudeWorkingIcon.crateScale(at: time, index: 0) == 1)
        #expect(ClaudeWorkingIcon.crateScale(at: time, index: 2) < 1)
    }

    @Test func crateScaleStaysInRangeAtAnyTime() {
        for step in 0..<500 {
            let time = Double(step) * 0.013 - 1
            for index in 0..<3 {
                let value = ClaudeWorkingIcon.crateScale(at: time, index: index)
                #expect((0...1).contains(value))
            }
        }
    }

    @Test func shimmerSweepsAcrossThenPauses() {
        let period = 2.6
        func position(_ phase: Double) -> Double {
            ShimmerText.position(at: Date(timeIntervalSinceReferenceDate: phase * period), period: period)
        }
        #expect(abs(position(0) - -0.3) < 0.001)
        #expect(position(0.3) > 0.4 && position(0.3) < 0.6)
        #expect(abs(position(0.6) - 1.3) < 0.001)
        #expect(abs(position(0.9) - 1.3) < 0.001)
    }
}
