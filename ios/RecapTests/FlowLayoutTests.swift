import CoreGraphics
import Testing
@testable import Recap

struct FlowLayoutTests {
    private func arrange(_ sizes: [CGSize], maxWidth: CGFloat?) -> (origins: [CGPoint], size: CGSize) {
        FlowLayout.arrange(sizes: sizes, maxWidth: maxWidth, spacing: 8, lineSpacing: 4)
    }

    @Test func emptyInputIsZero() {
        let result = arrange([], maxWidth: 100)
        #expect(result.origins.isEmpty)
        #expect(result.size == .zero)
    }

    @Test func itemsThatFitShareOneLine() {
        let result = arrange([CGSize(width: 20, height: 10), CGSize(width: 30, height: 10), CGSize(width: 10, height: 10)], maxWidth: 100)
        #expect(result.origins == [CGPoint(x: 0, y: 0), CGPoint(x: 28, y: 0), CGPoint(x: 66, y: 0)])
        #expect(result.size == CGSize(width: 76, height: 10))
    }

    @Test func anItemThatCrossesTheEdgeStartsLineTwo() {
        let result = arrange([CGSize(width: 60, height: 10), CGSize(width: 50, height: 12)], maxWidth: 100)
        #expect(result.origins[1] == CGPoint(x: 0, y: 14))
        #expect(result.size.height == 26)
    }

    @Test func anItemWiderThanTheRowSitsAlone() {
        let result = arrange([CGSize(width: 10, height: 10), CGSize(width: 150, height: 10), CGSize(width: 10, height: 10)], maxWidth: 100)
        #expect(result.origins[1] == CGPoint(x: 0, y: 14))
        #expect(result.origins[2] == CGPoint(x: 0, y: 28))
    }

    @Test func noWidthMeansOneLine() {
        let result = arrange([CGSize(width: 500, height: 10), CGSize(width: 500, height: 10)], maxWidth: nil)
        #expect(result.origins[1] == CGPoint(x: 508, y: 0))
        #expect(result.size.height == 10)
    }

    @Test func lineHeightIsTheTallestItem() {
        let result = arrange([CGSize(width: 40, height: 10), CGSize(width: 40, height: 30), CGSize(width: 40, height: 5)], maxWidth: 100)
        #expect(result.origins[2] == CGPoint(x: 0, y: 34))
        #expect(result.size.height == 39)
    }
}
