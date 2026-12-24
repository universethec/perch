import Foundation
for count in [0,1,2,4,7,9,10,19,64] {
    var p = Pages(count)
    for page in 0..<max(1,(count+8)/9) {
        precondition(p.index == page)
        for n in 1...9 {
            let target = page*9+n-1
            precondition(p.target(n) == (target < count ? target : nil))
        }
        precondition(p.target(0) == nil && p.target(10) == nil)
        p.move(1)
    }
    p.move(-100)
    precondition(p.index == 0)
}
precondition(Label("index.ts — Example — Visual Studio Code").name == "Example")
precondition(Label("Untitled").name == "Untitled")
precondition(Label("").name == "VS Code")
precondition(Label("Readme — Tools").detail == "Readme")
print("Window labels and page selection passed")
