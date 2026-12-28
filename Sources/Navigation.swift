import AppKit
import WebKit

extension Chat: WKNavigationDelegate, WKUIDelegate {
    func locationChanged() {
        guard let url = web.url else { return }
        let home = Rules.chat(url)
        canvas.header.nameLabel.stringValue = home ? "Mini Whale" : (url.host ?? "Sign in")
        canvas.header.nameLabel.sizeToFit()
        canvas.header.compose.isHidden = !home || url.path.hasPrefix("/sign_")
        canvas.header.needsLayout = true
        if home { focus() }
    }

    func webView(_ view: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard action.targetFrame?.isMainFrame != false else { decisionHandler(.allow); return }
        guard let url = action.request.url else { decisionHandler(.cancel); return }
        if Rules.chat(url) || Rules.identity(url) || (url.absoluteString == "about:blank" && action.targetFrame == nil) {
            decisionHandler(.allow)
        } else {
            decisionHandler(.cancel)
            if ["http", "https", "mailto"].contains(url.scheme), action.navigationType == .linkActivated || action.targetFrame == nil {
                NSWorkspace.shared.open(url)
            } else if view === web && web.isHidden {
                showProblem("This address couldn’t open inside Mini Whale.")
            }
        }
    }

    func webView(_ view: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        guard view === web else { return }
        if web.isHidden { canvas.status("Opening chat…") }
        loadingTimeout?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.web.isHidden else { return }
            self.web.stopLoading()
            self.showProblem("Chat took too long to respond. Check your connection and try again.")
        }
        loadingTimeout = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 25, execute: work)
    }

    func webView(_ view: WKWebView, didFinish navigation: WKNavigation!) {
        guard view === web else { return }
        loadingTimeout?.cancel()
        canvas.status()
        locationChanged()
        DispatchQueue.main.asyncAfter(deadline: .now()+0.45) { [weak self] in self?.focus() }
    }

    func webView(_ view: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        let e = error as NSError
        guard e.code != NSURLErrorCancelled, !(e.domain == WKError.errorDomain && e.code == 102) else { return }
        if view === web { showProblem(error.localizedDescription) }
        else { popup?.title = "Couldn’t connect. Close to try again." }
    }

    func webView(_ view: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        webView(view, didFail: navigation, withError: error)
    }

    func webViewWebContentProcessDidTerminate(_ view: WKWebView) {
        if view === web { showProblem("The chat page stopped responding. Reload to reconnect.") }
        else { popup?.close() }
    }

    private func showProblem(_ description: String) {
        loadingTimeout?.cancel()
        canvas.status(description, error: true)
    }

    func webView(_ view: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        guard let url = action.request.url, action.targetFrame == nil, popup == nil else { return nil }
        if Rules.chat(url), !url.path.contains("auth"), !url.path.contains("sign") {
            web.load(action.request)
            return nil
        }
        guard Rules.identity(url) || Rules.chat(url) || url.absoluteString == "about:blank" else { return nil }
        let auth = WKWebView(frame: .zero, configuration: configuration)
        auth.navigationDelegate = self
        auth.uiDelegate = self
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 540, height: 680),
                              styleMask: [.closable, .titled, .resizable], backing: .buffered, defer: false)
        window.contentView = auth
        window.delegate = self
        window.title = url.host ?? "Sign in"
        window.isReleasedWhenClosed = false
        window.level = .floating
        window.center()
        popup = window
        window.makeKeyAndOrderFront(nil)
        return auth
    }

    func webView(_ view: WKWebView, didCommit navigation: WKNavigation!) {
        if view !== web { popup?.title = view.url?.host ?? "Sign in" }
    }

    func webViewDidClose(_ view: WKWebView) {
        if view === popup?.contentView { popup?.close() }
    }

    func webView(_ view: WKWebView, runOpenPanelWith parameters: WKOpenPanelParameters,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping ([URL]?) -> Void) {
        guard let window = current, view === web, frame.isMainFrame,
              let url = view.url, Rules.chat(url) else { completionHandler(nil); return }
        let picker = NSOpenPanel()
        picker.allowsMultipleSelection = parameters.allowsMultipleSelection
        modal = true
        picker.beginSheetModal(for: window) { [weak self] result in
            self?.modal = false
            completionHandler(result == .OK ? picker.urls : nil)
        }
    }
}
