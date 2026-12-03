// FillTube – watch YouTube on a Mac across the whole screen, including the area beside the notch.
// Not affiliated with, endorsed by, or sponsored by YouTube or Google.
// MIT License – see LICENSE.

import Cocoa
import WebKit

let fullscreenShim = #"""
(() => {
  let fsEl = null;
  const root = () => document.documentElement;
  const fire = () => {
    ['fullscreenchange', 'webkitfullscreenchange'].forEach(t =>
      document.dispatchEvent(new Event(t, { bubbles: true })));
    [0, 100, 400].forEach(ms => setTimeout(() => window.dispatchEvent(new Event('resize')), ms));
  };
  const enter = function () {
    fsEl = (this && this.nodeType === 1) ? this : (document.querySelector('#movie_player') || root());
    root().classList.add('fill-all'); fire();
    try { webkit.messageHandlers.filltube.postMessage('enter'); } catch (e) {}
    return Promise.resolve();
  };
  const exit = function () {
    if (!fsEl && !root().classList.contains('fill-all')) return Promise.resolve();
    fsEl = null; root().classList.remove('fill-all'); fire();
    try { webkit.messageHandlers.filltube.postMessage('exit'); } catch (e) {}
    return Promise.resolve();
  };
  for (const n of ['requestFullscreen', 'webkitRequestFullscreen', 'webkitRequestFullScreen'])
    Element.prototype[n] = enter;
  for (const n of ['exitFullscreen', 'webkitExitFullscreen', 'webkitCancelFullScreen'])
    Document.prototype[n] = exit;
  for (const n of ['fullscreenElement', 'webkitFullscreenElement', 'webkitCurrentFullScreenElement'])
    Object.defineProperty(Document.prototype, n, { get() { return fsEl; }, configurable: true });
  for (const n of ['fullscreenEnabled', 'webkitFullscreenEnabled'])
    Object.defineProperty(Document.prototype, n, { get() { return true; }, configurable: true });
  Object.defineProperty(Document.prototype, 'webkitIsFullScreen', { get() { return !!fsEl; }, configurable: true });
  window.__fillToggle = () => root().classList.contains('fill-all') ? exit.call(document) : enter.call(null);
  window.__fillExit = () => exit.call(document);
})();
"""#

let pageScript = #"""
(() => {
  const style = document.createElement('style');
  style.textContent = `
    html.hide-recs ytd-watch-flexy #secondary,
    html.hide-recs ytd-watch-next-secondary-results-renderer { display: none !important; }
    html.hide-recs ytd-watch-flexy #primary { max-width: none !important; }
    html.hide-desc ytd-watch-metadata #description,
    html.hide-desc ytd-watch-metadata #bottom-row { display: none !important; }
    html.hide-comments ytd-watch-flexy #comments,
    html.hide-comments ytd-comments#comments { display: none !important; }
    html.fill-all, html.fill-all body { overflow: hidden !important; background: #000 !important; }
    html.fill-all body { visibility: hidden !important; }
    html.fill-all #movie_player { visibility: visible !important; }
    html.fill-all #movie_player { position: fixed !important; inset: 0 !important;
      width: 100vw !important; height: 100vh !important; z-index: 2147483647 !important; }
    html.fill-all #movie_player .html5-video-container { position: absolute !important; inset: 0 !important;
      width: 100% !important; height: 100% !important; }
    html.fill-all #movie_player video { position: absolute !important; left: 0 !important; top: 0 !important;
      right: auto !important; bottom: auto !important;
      width: 100vw !important; height: 100vh !important; object-fit: cover !important; }
    html.fill-all.fit-mode #movie_player video { top: var(--notch, 0px) !important;
      height: calc(100vh - var(--notch, 0px)) !important; object-fit: contain !important; }
  `;
  document.documentElement.appendChild(style);
  try { if (localStorage.getItem('filltube-fit') === '1') document.documentElement.classList.add('fit-mode'); } catch (e) {}
  window.__setHidden = (list) => {
    ['recs', 'desc', 'comments'].forEach(k =>
      document.documentElement.classList.toggle('hide-' + k, list.includes(k)));
    try { localStorage.setItem('filltube-hidden', JSON.stringify(list)); } catch (e) {}
    [0, 200].forEach(ms => setTimeout(() => window.dispatchEvent(new Event('resize')), ms));
  };
  try { window.__setHidden(JSON.parse(localStorage.getItem('filltube-hidden') || '[]')); } catch (e) {}
  window.__fitToggle = () => {
    const on = document.documentElement.classList.toggle('fit-mode');
    try { localStorage.setItem('filltube-fit', on ? '1' : '0'); } catch (e) {}
    if (!document.documentElement.classList.contains('fill-all') && window.__fillToggle) window.__fillToggle();
    window.dispatchEvent(new Event('resize'));
  };

})();
"""#

let userAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.5 Safari/605.1.15"
let homeURL = URL(string: "https://www.youtube.com")!
let optionFScript = "document.documentElement.classList.contains('fill-all') ? (window.__fitToggle && window.__fitToggle()) : (window.__fillToggle && window.__fillToggle())"
let windowedMask: NSWindow.StyleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
let panelLevel = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 1)

// Window that can switch between a normal window and a borderless whole-panel window.
final class AppWindow: NSWindow {
    var allowAnyFrame = false
    var onToggleFullScreen: (() -> Void)?
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
    override func constrainFrameRect(_ r: NSRect, to s: NSScreen?) -> NSRect {
        allowAnyFrame ? r : super.constrainFrameRect(r, to: s)
    }
    // Green button and Ctrl+Cmd+F go to our whole-panel mode instead of macOS full screen.
    override func toggleFullScreen(_ sender: Any?) { onToggleFullScreen?() }
}

final class Tab {
    let web: WKWebView
    var title = "YouTube"
    var observer: NSKeyValueObservation?
    var urlObserver: NSKeyValueObservation?
    var pendingURL: URL?          // restored tab that loads when first opened
    init(web: WKWebView) { self.web = web }
}

// Tab strip drawn by hand: tabs, close buttons and a "+" button.
final class TabBarView: NSView {
    weak var app: AppDelegate?
    let leftInset: CGFloat = 80   // room for the traffic-light buttons
    override var isFlipped: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }

    func tabRects() -> [NSRect] {
        let n = app?.tabs.count ?? 0
        guard n > 0 else { return [] }
        let avail = bounds.width - leftInset - 50 - togglesWidth - 12
        let w = max(70, min(230, avail / CGFloat(n)))
        return (0..<n).map { NSRect(x: leftInset + CGFloat($0) * w, y: 6, width: w - 4, height: bounds.height - 10) }
    }
    var plusRect: NSRect {
        let x = (tabRects().last?.maxX ?? leftInset) + 6
        return NSRect(x: x, y: 6, width: 26, height: bounds.height - 10)
    }
    func closeRect(_ r: NSRect) -> NSRect { NSRect(x: r.maxX - 22, y: r.midY - 9, width: 18, height: 18) }

    // Collapse toggles for YouTube's side and bottom sections.
    let sections: [(key: String, label: String, width: CGFloat)] =
        [("recs", "Up next", 84), ("desc", "Description", 104), ("comments", "Comments", 96)]
    var togglesWidth: CGFloat { sections.reduce(0) { $0 + $1.width + 6 } }
    func toggleRects() -> [NSRect] {
        var x = bounds.width - 10 - togglesWidth
        return sections.map { s in
            defer { x += s.width + 6 }
            return NSRect(x: x, y: 8, width: s.width, height: bounds.height - 14)
        }
    }

    override func draw(_ dirty: NSRect) {
        NSColor(calibratedWhite: 0.09, alpha: 1).setFill(); bounds.fill()
        guard let app = app else { return }
        let para = NSMutableParagraphStyle(); para.lineBreakMode = .byTruncatingTail
        for (i, r) in tabRects().enumerated() {
            let sel = i == app.current
            NSColor(calibratedWhite: sel ? 0.24 : 0.15, alpha: 1).setFill()
            NSBezierPath(roundedRect: r, xRadius: 7, yRadius: 7).fill()
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 12, weight: sel ? .medium : .regular),
                .foregroundColor: NSColor(calibratedWhite: sel ? 1 : 0.68, alpha: 1),
                .paragraphStyle: para]
            (app.tabs[i].title as NSString).draw(in: NSRect(x: r.minX + 10, y: r.midY - 8, width: r.width - 36, height: 17), withAttributes: attrs)
            ("×" as NSString).draw(in: closeRect(r).offsetBy(dx: 4, dy: -1),
                withAttributes: [.font: NSFont.systemFont(ofSize: 14), .foregroundColor: NSColor(calibratedWhite: 0.6, alpha: 1)])
        }
        ("+" as NSString).draw(in: plusRect.offsetBy(dx: 7, dy: -1),
            withAttributes: [.font: NSFont.systemFont(ofSize: 18), .foregroundColor: NSColor(calibratedWhite: 0.8, alpha: 1)])
        let center = NSMutableParagraphStyle(); center.alignment = .center
        for (s, r) in zip(sections, toggleRects()) {
            let shown = !app.hidden.contains(s.key)
            NSColor(calibratedWhite: shown ? 0.2 : 0.12, alpha: 1).setFill()
            NSBezierPath(roundedRect: r, xRadius: r.height / 2, yRadius: r.height / 2).fill()
            ((shown ? "▾ " : "▸ ") + s.label as NSString).draw(
                in: NSRect(x: r.minX, y: r.midY - 8, width: r.width, height: 17),
                withAttributes: [.font: NSFont.systemFont(ofSize: 11.5),
                                 .foregroundColor: NSColor(calibratedWhite: shown ? 0.9 : 0.45, alpha: 1),
                                 .paragraphStyle: center])
        }
    }

    override func mouseDown(with e: NSEvent) {
        guard let app = app else { return }
        let p = convert(e.locationInWindow, from: nil)
        for (s, r) in zip(sections, toggleRects()) where r.contains(p) { app.toggleSection(s.key); return }
        for (i, r) in tabRects().enumerated() where r.contains(p) {
            if closeRect(r).insetBy(dx: -3, dy: -3).contains(p) { app.closeTab(i) } else { app.select(i) }
            return
        }
        if plusRect.contains(p) { app.newTab(nil); return }
        if e.clickCount == 2 { window?.zoom(nil); return }
        window?.performDrag(with: e)
    }
    override func otherMouseDown(with e: NSEvent) {   // middle-click closes a tab
        let p = convert(e.locationInWindow, from: nil)
        if let i = tabRects().firstIndex(where: { $0.contains(p) }) { app?.closeTab(i) }
    }
}

final class RootView: NSView {
    let bar: NSView, content: NSView
    var showBar = true { didSet { needsLayout = true } }
    let barHeight: CGFloat = 40
    init(bar: NSView, content: NSView) {
        self.bar = bar; self.content = content
        super.init(frame: .zero)
        addSubview(content); addSubview(bar)
    }
    required init?(coder: NSCoder) { fatalError() }
    override func layout() {
        super.layout()
        let h = showBar ? barHeight : 0
        bar.isHidden = !showBar
        bar.frame = NSRect(x: 0, y: bounds.height - h, width: bounds.width, height: h)
        content.frame = NSRect(x: 0, y: 0, width: bounds.width, height: bounds.height - h)
        for v in content.subviews { v.frame = content.bounds }
    }
}

final class WeakHandler: NSObject, WKScriptMessageHandler {
    weak var target: WKScriptMessageHandler?
    init(_ t: WKScriptMessageHandler) { target = t }
    func userContentController(_ u: WKUserContentController, didReceive m: WKScriptMessage) {
        target?.userContentController(u, didReceive: m)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, WKUIDelegate, WKNavigationDelegate, WKScriptMessageHandler {
    var window: AppWindow!
    var root: RootView!
    let bar = TabBarView()
    let content = NSView()
    let ucc = WKUserContentController()
    var tabs: [Tab] = []
    var current = 0
    var panel = false          // window covers the whole screen, notch included
    var panelByVideo = false   // panel was entered by video full screen (leave it when the video exits)
    var savedFrame = NSRect.zero
    var currentWeb: WKWebView? { tabs.indices.contains(current) ? tabs[current].web : nil }
    var hidden = Set(UserDefaults.standard.stringArray(forKey: "hiddenSections") ?? [])
    var restoring = false

    func applicationDidFinishLaunching(_ n: Notification) {
        NSApp.setActivationPolicy(.regular)
        buildMenu()

        let screen = NSScreen.main ?? NSScreen.screens[0]
        var notch: CGFloat = 0
        if #available(macOS 12.0, *) { notch = screen.safeAreaInsets.top }
        ucc.addUserScript(WKUserScript(source: fullscreenShim, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        ucc.addUserScript(WKUserScript(source: pageScript, injectionTime: .atDocumentEnd, forMainFrameOnly: true))
        ucc.addUserScript(WKUserScript(source: "document.documentElement.style.setProperty('--notch', '\(Int(notch))px')",
                                       injectionTime: .atDocumentEnd, forMainFrameOnly: true))
        ucc.add(WeakHandler(self), name: "filltube")

        let vf = screen.visibleFrame
        let start = NSRect(x: vf.midX - vf.width * 0.4, y: vf.midY - vf.height * 0.4,
                           width: vf.width * 0.8, height: vf.height * 0.8)
        window = AppWindow(contentRect: start, styleMask: windowedMask, backing: .buffered, defer: false)
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.backgroundColor = .black
        window.minSize = NSSize(width: 480, height: 320)
        window.collectionBehavior = [.fullScreenPrimary]
        window.onToggleFullScreen = { [weak self] in self?.togglePanel(nil) }
        window.setFrameAutosaveName("FillTubeMainWindow")

        bar.app = self
        content.wantsLayer = true
        content.layer?.backgroundColor = NSColor.black.cgColor
        root = RootView(bar: bar, content: content)
        window.contentView = root

        restoreSession()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)

        // Shortcuts handled natively so they work whatever the page does (letters, so any keyboard layout).
        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
            guard let self = self else { return e }
            let mods = e.modifierFlags.intersection([.command, .option, .control, .shift])
            let key = e.charactersIgnoringModifiers?.lowercased() ?? ""
            let web = self.currentWeb
            if mods == .command && key == "q" { NSApp.terminate(nil); return nil }
            if mods == .option && key == "f" {           // Option+F: start full screen, then switch Fill / Fit
                web?.evaluateJavaScript(optionFScript); return nil
            }
            if mods == .option && key == "z" {
                web?.evaluateJavaScript("window.__fitToggle && window.__fitToggle()"); return nil
            }
            if mods.isEmpty && e.keyCode == 53 {                         // Esc
                if self.panel && !self.panelByVideo { self.setPanel(false); return nil }
                web?.evaluateJavaScript("window.__fillExit && window.__fillExit()")
                return e
            }
            if mods == .control && e.keyCode == 48 { self.cycle(1); return nil }               // Ctrl+Tab
            if mods == [.control, .shift] && e.keyCode == 48 { self.cycle(-1); return nil }    // Ctrl+Shift+Tab
            if mods == .command, let d = Int(key), (1...9).contains(d) {
                self.select(d == 9 ? self.tabs.count - 1 : d - 1); return nil
            }
            return e
        }
    }

    // MARK: Tabs
    func makeWeb(_ given: WKWebViewConfiguration? = nil) -> WKWebView {
        let cfg: WKWebViewConfiguration
        if let g = given { cfg = g } else {
            cfg = WKWebViewConfiguration()
            cfg.userContentController = ucc
            cfg.mediaTypesRequiringUserActionForPlayback = []
        }
        let w = WKWebView(frame: content.bounds, configuration: cfg)
        w.customUserAgent = userAgent
        w.uiDelegate = self
        w.navigationDelegate = self
        w.allowsBackForwardNavigationGestures = true
        return w
    }

    @discardableResult
    func addTab(_ web: WKWebView, select: Bool) -> Tab {
        let t = Tab(web: web)
        observe(t)
        let insertAt = tabs.isEmpty ? 0 : min(current + 1, tabs.count)
        tabs.insert(t, at: insertAt)
        if select { self.select(insertAt) } else { bar.needsDisplay = true }
        return t
    }

    func observe(_ t: Tab) {
        t.observer = t.web.observe(\.title, options: [.new]) { [weak self, weak t] w, _ in
            guard let t = t else { return }
            let s = (w.title ?? "").replacingOccurrences(of: " - YouTube", with: "")
            if !s.isEmpty { t.title = s }
            self?.bar.needsDisplay = true
            self?.saveSession()
        }
        t.urlObserver = t.web.observe(\.url, options: [.new]) { [weak self] _, _ in self?.saveSession() }
    }

    // MARK: Saved tabs
    func saveSession() {
        guard !restoring else { return }
        let d = UserDefaults.standard
        d.set(tabs.map { ($0.web.url ?? $0.pendingURL ?? homeURL).absoluteString }, forKey: "savedTabs")
        d.set(tabs.map { $0.title }, forKey: "savedTabTitles")
        d.set(current, forKey: "savedCurrentTab")
    }

    func restoreSession() {
        let d = UserDefaults.standard
        let urls = (d.stringArray(forKey: "savedTabs") ?? []).compactMap { URL(string: $0) }
            .filter { $0.scheme == "https" || $0.scheme == "http" }
        guard !urls.isEmpty else { newTab(nil); return }
        let titles = d.stringArray(forKey: "savedTabTitles") ?? []
        restoring = true
        for (i, u) in urls.enumerated() {
            let t = Tab(web: makeWeb())
            t.pendingURL = u
            if i < titles.count, !titles[i].isEmpty { t.title = titles[i] }
            observe(t)
            tabs.append(t)
        }
        current = -1
        select(min(max(0, d.integer(forKey: "savedCurrentTab")), tabs.count - 1))
        restoring = false
        saveSession()
    }

    // MARK: Collapsible sections
    func applyHidden(_ web: WKWebView) {
        let list = hidden.map { "'\($0)'" }.joined(separator: ",")
        web.evaluateJavaScript("window.__setHidden && window.__setHidden([\(list)])")
    }
    func toggleSection(_ key: String) {
        if hidden.contains(key) { hidden.remove(key) } else { hidden.insert(key) }
        UserDefaults.standard.set(Array(hidden), forKey: "hiddenSections")
        tabs.forEach { applyHidden($0.web) }
        bar.needsDisplay = true
    }
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { applyHidden(webView) }

    @objc func newTab(_ sender: Any?) {
        let w = makeWeb()
        addTab(w, select: true)
        w.load(URLRequest(url: homeURL))
    }

    func select(_ i: Int) {
        guard tabs.indices.contains(i) else { return }
        if i != current, let old = currentWeb {
            old.evaluateJavaScript("window.__fillExit && window.__fillExit()")
        }
        content.subviews.forEach { $0.removeFromSuperview() }
        current = i
        let w = tabs[i].web
        if let u = tabs[i].pendingURL { tabs[i].pendingURL = nil; w.load(URLRequest(url: u)) }
        w.frame = content.bounds
        content.addSubview(w)
        window.makeFirstResponder(w)
        bar.needsDisplay = true
        saveSession()
    }

    func closeTab(_ i: Int) {
        guard tabs.indices.contains(i) else { return }
        let wasCurrent = i == current
        let t = tabs.remove(at: i)
        t.observer = nil
        t.urlObserver = nil
        t.web.removeFromSuperview()
        t.web.loadHTMLString("", baseURL: nil)   // stops any video still playing
        if tabs.isEmpty { saveSession(); NSApp.terminate(nil); return }
        if wasCurrent && panelByVideo { panelByVideo = false; setPanel(false) }
        if i < current || current >= tabs.count { current = max(0, current - 1) }
        let target = current
        current = -1                              // force a refresh of the shown tab
        select(target)
    }

    @objc func closeCurrentTab(_ s: Any?) { closeTab(current) }
    func cycle(_ d: Int) { guard !tabs.isEmpty else { return }; select((current + d + tabs.count) % tabs.count) }
    @objc func nextTab(_ s: Any?) { cycle(1) }
    @objc func previousTab(_ s: Any?) { cycle(-1) }

    // Links that ask for a new window open in a new tab.
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        let w = makeWeb(configuration)
        addTab(w, select: true)
        return w
    }

    // Cmd-click a link: open it in a new background tab.
    func webView(_ webView: WKWebView, decidePolicyFor a: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        if a.navigationType == .linkActivated, a.modifierFlags.contains(.command), let url = a.request.url {
            let w = makeWeb()
            addTab(w, select: false)
            w.load(URLRequest(url: url))
            decisionHandler(.cancel); return
        }
        decisionHandler(.allow)
    }

    // MARK: Whole-panel mode
    func userContentController(_ u: WKUserContentController, didReceive m: WKScriptMessage) {
        guard let s = m.body as? String, m.webView === currentWeb else { return }
        if s == "enter" && !panel { panelByVideo = true; setPanel(true) }
        if s == "exit" && panelByVideo { panelByVideo = false; setPanel(false) }
    }

    @objc func togglePanel(_ s: Any?) {
        if panel {
            panelByVideo = false
            currentWeb?.evaluateJavaScript("window.__fillExit && window.__fillExit()")
            setPanel(false)
        } else {
            setPanel(true)
        }
    }

    func setPanel(_ on: Bool) {
        guard on != panel, let window = window else { return }
        panel = on
        let screen = window.screen ?? NSScreen.main ?? NSScreen.screens[0]
        if on {
            savedFrame = window.frame
            window.styleMask = [.borderless]
            window.allowAnyFrame = true
            window.level = panelLevel
            NSApp.presentationOptions = [.hideDock, .hideMenuBar]
            root.showBar = false
            window.setFrame(screen.frame, display: true)
        } else {
            NSApp.presentationOptions = []
            window.level = .normal
            window.styleMask = windowedMask
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.allowAnyFrame = false
            root.showBar = true
            window.setFrame(savedFrame, display: true)
        }
        window.makeKeyAndOrderFront(nil)
        if let w = currentWeb { window.makeFirstResponder(w) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            self?.currentWeb?.evaluateJavaScript("window.dispatchEvent(new Event('resize'))")
        }
    }

    @objc func toggleVideoFill(_ s: Any?) { currentWeb?.evaluateJavaScript("window.__fillToggle && window.__fillToggle()") }
    @objc func optionF(_ s: Any?) { currentWeb?.evaluateJavaScript(optionFScript) }
    @objc func toggleFit(_ s: Any?) { currentWeb?.evaluateJavaScript("window.__fitToggle && window.__fitToggle()") }

    // Only sit above everything while FillTube is the active app, so Cmd+Tab works.
    func applicationDidBecomeActive(_ n: Notification) {
        if panel {
            window?.level = panelLevel
            NSApp.presentationOptions = [.hideDock, .hideMenuBar]
        }
    }
    func applicationDidResignActive(_ n: Notification) {
        if panel { window?.level = .normal }
    }
    func applicationWillTerminate(_ n: Notification) {
        saveSession()
        if panel { panelByVideo = false; setPanel(false) }   // so the saved window size stays a window size
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ a: NSApplication) -> Bool { true }

    // MARK: Navigation
    @objc func goBack(_ s: Any?) { currentWeb?.goBack() }
    @objc func goForward(_ s: Any?) { currentWeb?.goForward() }
    @objc func reload(_ s: Any?) { currentWeb?.reload() }
    @objc func goHome(_ s: Any?) { currentWeb?.load(URLRequest(url: homeURL)) }

    // MARK: Menu
    func item(_ title: String, _ action: Selector?, _ key: String, _ mods: NSEvent.ModifierFlags = .command) -> NSMenuItem {
        let i = NSMenuItem(title: title, action: action, keyEquivalent: key)
        i.keyEquivalentModifierMask = mods
        if let a = action, responds(to: a) { i.target = self }
        return i
    }
    func menu(_ title: String, _ items: [NSMenuItem], in main: NSMenu) {
        let top = NSMenuItem(); let m = NSMenu(title: title)
        items.forEach { m.addItem($0) }
        top.submenu = m; main.addItem(top)
    }
    func buildMenu() {
        let main = NSMenu()
        menu("FillTube", [
            item("Hide FillTube", #selector(NSApplication.hide(_:)), "h"),
            .separator(),
            item("Quit FillTube", #selector(NSApplication.terminate(_:)), "q")], in: main)
        menu("File", [
            item("New Tab", #selector(newTab(_:)), "t"),
            item("Close Tab", #selector(closeCurrentTab(_:)), "w")], in: main)
        menu("Edit", [
            item("Undo", Selector(("undo:")), "z"),
            item("Redo", Selector(("redo:")), "z", [.command, .shift]),
            .separator(),
            item("Cut", #selector(NSText.cut(_:)), "x"),
            item("Copy", #selector(NSText.copy(_:)), "c"),
            item("Paste", #selector(NSText.paste(_:)), "v"),
            item("Select All", #selector(NSText.selectAll(_:)), "a")], in: main)
        menu("View", [
            item("Whole Screen (with notch)", #selector(togglePanel(_:)), "f", [.command, .control]),
            item("Video Full Screen On / Off", #selector(toggleVideoFill(_:)), ""),
            item("Video Full Screen: Fill / Fit 16:9", #selector(optionF(_:)), "f", .option)], in: main)
        menu("Navigate", [
            item("Back", #selector(goBack(_:)), "["),
            item("Forward", #selector(goForward(_:)), "]"),
            item("Reload", #selector(reload(_:)), "r"),
            item("YouTube Home", #selector(goHome(_:)), "h", [.command, .shift])], in: main)
        menu("Window", [
            item("Minimize", #selector(NSWindow.performMiniaturize(_:)), "m"),
            item("Zoom", #selector(NSWindow.performZoom(_:)), ""),
            .separator(),
            item("Next Tab", #selector(nextTab(_:)), "}", .command),
            item("Previous Tab", #selector(previousTab(_:)), "{", .command)], in: main)
        NSApp.mainMenu = main
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
