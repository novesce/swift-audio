// SPDX-License-Identifier: GPL-3.0-only
import Adwaita
import Glibc

@main
struct SwiftAudioApp {
    @MainActor
    static func main() {
        let app = Application(id: "io.github.novesce.SwiftAudio")
        var current: SwiftAudioWindow?
        app.onActivate {
            if current == nil {
                let controller = SwiftAudioWindow(app: app)
                controller.window.onCloseRequest {
                    current = nil
                    return false
                }
                current = controller
            }
            current?.window.present()
        }
        exit(Int32(app.run()))
    }
}
