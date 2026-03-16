import SwiftUI

@main
struct ContactShareApp: App {
    @State private var model = ContactBrowserModel()

    var body: some Scene {
        WindowGroup {
            ContentView(model: model)
                .task {
                    await model.start()
                }
                .frame(minWidth: 960, minHeight: 640)
        }
        .defaultSize(width: 1160, height: 760)
    }
}
