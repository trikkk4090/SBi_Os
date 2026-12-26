import SwiftUI
import WebKit

@main
struct SiriusApp: App {
    var body: some Scene {
        WindowGroup { ForumView().ignoresSafeArea(.container) }
    }
}

struct ForumView: UIViewRepresentable {
    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.userContentController.addScriptMessageHandler(ForumAPI(), contentWorld: .page, name: "forum")
        let view = WKWebView(frame: .zero, configuration: config)
        view.scrollView.contentInsetAdjustmentBehavior = .never
        if let file = Bundle.main.url(forResource: "index", withExtension: "html") {
            view.loadFileURL(file, allowingReadAccessTo: file)
        }
        return view
    }
    func updateUIView(_ view: WKWebView, context: Context) {}
}

final class ForumAPI: NSObject, WKScriptMessageHandlerWithReply {
    private let base = "https://176.124.219.176/api/v1/"
    private let session = URLSession(configuration: .ephemeral)
    private let paths = ["program", "news", "participants?avatars=lazy&live=1",
                         "meetings", "auth/login", "auth/logout"]
    @MainActor
    func userContentController(_ userContentController: WKUserContentController,
                               didReceive message: WKScriptMessage,
                               replyHandler: @escaping (Any?, String?) -> Void) {
        guard message.frameInfo.isMainFrame,
              message.webView?.url?.isFileURL == true,
              let input = message.body as? [String: Any],
              let path = input["path"] as? String, paths.contains(path),
              let url = URL(string: base + path) else {
            replyHandler(nil, "Недопустимый запрос")
            return
        }
        var request = URLRequest(url: url, timeoutInterval: 15)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let token = input["token"] as? String, !token.isEmpty {
            request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        }
        if path.hasPrefix("auth/"), let body = input["body"] as? [String: Any] {
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        }
        Task { @MainActor in
            do {
                let (bytes, response) = try await session.data(for: request)
                let status = (response as? HTTPURLResponse)?.statusCode ?? 0
                replyHandler(["status": status, "json": String(decoding: bytes, as: UTF8.self)], nil)
            } catch {
                replyHandler(nil, error.localizedDescription)
            }
        }
    }
}
