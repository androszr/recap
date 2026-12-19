import SwiftUI
import Testing

@MainActor
struct ScreenCheckTests {
    @Test func blankViewIsCaught() {
        let problems = ScreenCheck.problems(name: "blank", view: Color.clear.frame(width: 100, height: 100))
        #expect(problems.contains { $0.contains("blank") })
    }

    @Test func singleColourViewIsCaught() {
        let problems = ScreenCheck.problems(name: "flat", view: Color.red.frame(width: 100, height: 100))
        #expect(problems.contains { $0.contains("single colour") })
    }

    @Test func overflowIsCaught() {
        let wide = Text("A very long line that cannot wrap and spills off the edge of the screen")
            .font(.system(size: 40))
            .fixedSize()
            .frame(width: 600)
        let problems = ScreenCheck.problems(name: "wide", view: wide)
        #expect(problems.contains { $0.contains("overflow") })
    }

    @Test func plainTextPasses() {
        let problems = ScreenCheck.problems(name: "hello", view: Text("Hello").foregroundStyle(.primary))
        #expect(problems.isEmpty, "\(problems)")
    }

    @Test func tooTallIsCaught() {
        let tall = Color.blue.frame(width: 100, height: 300)
        let problems = ScreenCheck.problems(name: "tall", maxHeight: 100, view: tall)
        #expect(problems.contains { $0.contains("too tall") })
    }

    @Test func identicalLightAndDarkIsCaught() {
        let fixed = Color(red: 0.2, green: 0.4, blue: 0.6).frame(width: 100, height: 100)
        let problems = ScreenCheck.problems(name: "fixed", view: fixed)
        #expect(problems.contains { $0.contains("identical") })
    }
}
