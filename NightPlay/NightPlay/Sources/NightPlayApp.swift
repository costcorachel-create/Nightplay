import SwiftUI
import WebKit
import AVFoundation
import UIKit

@main
struct NightPlayApp: App {
    init() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .moviePlayback)
        try? session.setActive(true)
    }

    var body: some Scene {
        WindowGroup { ContentView() }
    }
}

struct ContentView: View {
    @StateObject private var store = TabStore()
    @AppStorage("np.mode") private var mode = "system"   // system, light or dark
    @AppStorage("np.loop") private var loop = "off"       // off, list or one
    @Environment(\.colorScheme) private var systemScheme

    private var isDark: Bool { mode == "dark" || (mode == "system" && systemScheme == .dark) }
    private var palette: Palette { isDark ? Palette.dark : Palette.light }
    private var forcedScheme: ColorScheme? {
        if mode == "system" { return nil }
        return mode == "dark" ? .dark : .light
    }

    var body: some View {
        let p = palette
        VStack(spacing: 0) {
            ZStack {
                TabsContainer(tabs: store.tabs, current: store.current?.id)
                if store.showHome {
                    HomeView(palette: p,
                             onSearch: { store.search($0) },
                             onOpen: { store.open($0) },
                             onToggleMode: toggleMode)
                        .transition(.opacity)
                }
            }
            TabStrip(store: store, palette: p)
            HLine().stroke(p.petal, style: StrokeStyle(lineWidth: 5, lineCap: .round, dash: [0.1, 9]))
                .frame(height: 5).padding(.horizontal, 8).background(p.bg)
            HStack {
                barButton("chevron.left", "Back", p) { store.current?.webView.goBack() }
                Spacer()
                barButton("chevron.right", "Forward", p) { store.current?.webView.goForward() }
                Spacer()
                barButton("crown.fill", "Home", p) { withAnimation { store.showHome.toggle() } }
                Spacer()
                barButton("arrow.clockwise", "Reload", p) { store.current?.webView.reload() }
                Spacer()
                barButton(loop == "one" ? "repeat.1" : "repeat", "Loop", p) { cycleLoop() }
                    .opacity(loop == "off" ? 0.35 : 1.0)
                Spacer()
                barButton(p.isDark ? "sun.max.fill" : "moon.fill", "Light or dark mode", p) { toggleMode() }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
            .background(p.bg)
        }
        .background(p.bg.ignoresSafeArea())
        .preferredColorScheme(forcedScheme)
        .onAppear {
            store.applyTheme(palette)
            store.setLoop(loop)
        }
        .onChange(of: isDark) { _ in store.applyTheme(palette) }
    }

    private func toggleMode() { mode = isDark ? "light" : "dark" }

    private func cycleLoop() {
        loop = loop == "off" ? "list" : (loop == "list" ? "one" : "off")
        store.setLoop(loop)
    }

    private func barButton(_ symbol: String, _ label: String, _ p: Palette, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 19, weight: .semibold))
                .foregroundColor(p.accent)
                .frame(width: 40, height: 40)
        }
        .accessibilityLabel(label)
    }
}

// MARK: - Tabs

/// Every tab's web view stays on screen (the chosen one in front), so tabs behind it keep playing.
struct TabsContainer: UIViewRepresentable {
    let tabs: [BrowserTab]
    let current: UUID?

    func makeUIView(context: Context) -> UIView {
        let host = UIView()
        host.clipsToBounds = true
        return host
    }

    func updateUIView(_ host: UIView, context: Context) {
        let wanted = tabs.map { $0.webView }
        for sub in host.subviews where !wanted.contains(where: { $0 === sub }) {
            sub.removeFromSuperview()
        }
        for tab in tabs {
            let wv = tab.webView
            if wv.superview !== host {
                wv.frame = host.bounds
                wv.autoresizingMask = [.flexibleWidth, .flexibleHeight]
                host.addSubview(wv)
            }
            wv.isUserInteractionEnabled = tab.id == current
        }
        if let front = tabs.first(where: { $0.id == current }) {
            host.bringSubviewToFront(front.webView)
        }
    }
}

struct TabStrip: View {
    @ObservedObject var store: TabStore
    let palette: Palette

    var body: some View {
        let p = palette
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(store.tabs) { tab in
                    TabChip(tab: tab, palette: p, selected: tab.id == store.current?.id,
                            onSelect: { store.select(tab) },
                            onClose: { store.close(tab) })
                }
                if store.tabs.count < TabStore.maxTabs {
                    Button(action: { store.newTab() }) {
                        Image(systemName: "plus")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(p.accent)
                            .frame(width: 36, height: 36)
                            .background(Circle().fill(p.surface))
                            .overlay(Circle().stroke(p.petal2, lineWidth: 1))
                    }
                    .accessibilityLabel("New tab")
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
        }
        .background(p.bg)
    }
}

struct TabChip: View {
    @ObservedObject var tab: BrowserTab
    let palette: Palette
    let selected: Bool
    var onSelect: () -> Void
    var onClose: () -> Void

    var body: some View {
        let p = palette
        HStack(spacing: 4) {
            Button(action: onSelect) {
                HStack(spacing: 6) {
                    if tab.isPlaying {
                        Image(systemName: "speaker.wave.2.fill")
                            .font(.system(size: 11))
                            .foregroundColor(p.accent)
                    }
                    Text(tab.title)
                        .font(serifFont(14, .semibold))
                        .foregroundColor(selected ? p.text : p.subtext)
                        .lineLimit(1)
                        .frame(maxWidth: 120, alignment: .leading)
                }
            }
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(p.subtext)
                    .frame(width: 28, height: 28)
            }
            .accessibilityLabel("Close tab")
        }
        .padding(.leading, 12)
        .padding(.trailing, 4)
        .frame(height: 36)
        .background(Capsule().fill(selected ? p.surface : p.petal.opacity(0.18)))
        .overlay(Capsule().stroke(selected ? p.petal2 : p.line, lineWidth: selected ? 1.5 : 1))
        .shadow(color: selected ? p.shade : .clear, radius: 3, y: 2)
    }
}

final class BrowserTab: NSObject, ObservableObject, Identifiable {
    let id = UUID()
    let webView: WKWebView
    @Published var title = "New tab"
    @Published var isPlaying = false
    private var titleWatch: NSKeyValueObservation?

    init(webView: WKWebView) {
        self.webView = webView
        super.init()
        titleWatch = webView.observe(\.title, options: [.new]) { [weak self] wv, _ in
            let t = (wv.title ?? "").replacingOccurrences(of: " - YouTube", with: "")
            DispatchQueue.main.async { self?.title = t.isEmpty ? "New tab" : t }
        }
    }
}

/// Passes page messages on without the web view keeping the store alive forever.
final class WeakHandler: NSObject, WKScriptMessageHandler {
    weak var target: WKScriptMessageHandler?
    init(_ target: WKScriptMessageHandler) { self.target = target }
    func userContentController(_ ucc: WKUserContentController, didReceive message: WKScriptMessage) {
        target?.userContentController(ucc, didReceive: message)
    }
}

final class TabStore: NSObject, ObservableObject, WKUIDelegate, WKScriptMessageHandler {
    static let maxTabs = 6

    @Published var tabs: [BrowserTab] = []
    @Published var currentID: UUID?
    @Published var showHome = true

    private let home = URL(string: "https://m.youtube.com")!
    private var palette = Palette.light
    private var loopMode = "off"
    private var adRules: WKContentRuleList?
    private var observers: [NSObjectProtocol] = []

    var current: BrowserTab? { tabs.first(where: { $0.id == currentID }) ?? tabs.first }

    private static let script = #"""
    (function () {
      var def = function (o, p, v) {
        try { Object.defineProperty(o, p, { get: function () { return v; }, configurable: true }); } catch (e) {}
      };
      def(document, 'hidden', false);
      def(document, 'webkitHidden', false);
      def(document, 'visibilityState', 'visible');
      def(document, 'webkitVisibilityState', 'visible');
      document.hasFocus = function () { return true; };
      var stop = function (e) { e.stopImmediatePropagation(); };
      ['visibilitychange', 'webkitvisibilitychange'].forEach(function (t) {
        document.addEventListener(t, stop, true);
      });
      ['pagehide', 'blur'].forEach(function (t) {
        window.addEventListener(t, function (e) {
          if (e.target === window || e.target === document) { stop(e); }
        }, true);
      });
      var wasPlaying = false;
      window.__npMark = function () {
        var v = document.querySelector('video');
        wasPlaying = !!(v && !v.paused && !v.ended);
      };
      window.__npResume = function () {
        var v = document.querySelector('video');
        if (wasPlaying && v && v.paused) { v.play(); }
      };

      if (window.top !== window) { return; }
      var firstSeen = {};
      try { firstSeen = JSON.parse(sessionStorage.getItem('npFirst') || '{}'); } catch (e) {}
      var params = function () {
        try { return new URLSearchParams(location.search); } catch (e) { return new URLSearchParams(''); }
      };
      setInterval(function () {
        var p = params(), l = p.get('list'), v = p.get('v');
        if (l && v && !firstSeen[l]) {
          firstSeen[l] = v;
          try { sessionStorage.setItem('npFirst', JSON.stringify(firstSeen)); } catch (e) {}
        }
      }, 1500);
      var adShowing = function () { return !!document.querySelector('.ad-showing'); };
      var restart = function (l) {
        var go = function (v) {
          if (!v) { return; }
          try { window.webkit.messageHandlers.np.postMessage('restart'); } catch (e) {}
          location.href = 'https://m.youtube.com/watch?v=' + v + '&list=' + encodeURIComponent(l) + '&index=1';
        };
        fetch('/playlist?list=' + encodeURIComponent(l), { credentials: 'include' })
          .then(function (r) { return r.text(); })
          .then(function (t) {
            var m = t.match(/(?:"|\\x22)videoId(?:"|\\x22):(?:"|\\x22)([\w-]{11})/);
            go(m ? m[1] : firstSeen[l]);
          })
          .catch(function () { go(firstSeen[l]); });
      };
      document.addEventListener('ended', function (e) {
        var v = e.target;
        if (!v || v.tagName !== 'VIDEO' || adShowing()) { return; }
        var mode = window.__npLoop || 'off';
        if (mode === 'one') { v.currentTime = 0; v.play(); return; }
        if (mode !== 'list') { return; }
        var p = params(), l = p.get('list'), id = p.get('v');
        if (!l) { return; }
        setTimeout(function () {
          if ((window.__npLoop || 'off') !== 'list') { return; }
          var c = params(), now = document.querySelector('video');
          var movedOnInList = c.get('list') === l && c.get('v') !== id;
          var stillPlaying = c.get('v') === id && now && !now.paused && !now.ended;
          if (movedOnInList || stillPlaying) { return; }
          restart(l);
        }, 3500);
      }, true);
    })();
    """#

    override init() {
        super.init()
        compileAdRules()
        newTab()

        let nc = NotificationCenter.default
        observers.append(nc.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
            self?.tabs.forEach { $0.webView.evaluateJavaScript("window.__npMark && window.__npMark();", completionHandler: nil) }
        })
        observers.append(nc.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in
            self?.tabs.forEach { self?.keepAlive($0.webView, seconds: 3, playAt: [0.3, 1.0, 2.0],
                                                 js: "window.__npResume && window.__npResume();") }
        })
    }

    // MARK: Tabs

    @discardableResult
    func newTab(url: URL? = nil, showHome: Bool = true) -> BrowserTab? {
        guard tabs.count < Self.maxTabs else { return nil }
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()          // every tab shares your YouTube sign-in
        config.allowsInlineMediaPlayback = true
        config.allowsPictureInPictureMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        config.userContentController.add(WeakHandler(self), name: "np")

        let wv = WKWebView(frame: .zero, configuration: config)
        wv.allowsBackForwardNavigationGestures = true
        wv.isOpaque = false
        wv.uiDelegate = self
        // Present as Safari so Google sign-in and the normal mobile site work.
        wv.customUserAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 17_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.5 Mobile/15E148 Safari/604.1"

        let tab = BrowserTab(webView: wv)
        installScripts(on: tab)
        style(tab)
        tabs.append(tab)
        currentID = tab.id
        wv.load(URLRequest(url: url ?? home))
        withAnimation { self.showHome = showHome }
        return tab
    }

    func select(_ tab: BrowserTab) {
        currentID = tab.id
        withAnimation { showHome = false }
    }

    func close(_ tab: BrowserTab) {
        tab.webView.evaluateJavaScript("document.querySelectorAll('video').forEach(function (v) { v.pause(); });",
                                       completionHandler: nil)
        tab.webView.stopLoading()
        tab.webView.configuration.userContentController.removeScriptMessageHandler(forName: "np")
        guard let i = tabs.firstIndex(where: { $0.id == tab.id }) else { return }
        let wasCurrent = current?.id == tab.id
        tabs.remove(at: i)
        if tabs.isEmpty {
            newTab()
        } else if wasCurrent {
            currentID = tabs[min(i, tabs.count - 1)].id
        }
    }

    /// Opens a YouTube section ("" is the YouTube home feed) in the current tab.
    func open(_ path: String) {
        guard let wv = current?.webView else { return }
        if !path.isEmpty, let url = URL(string: "https://m.youtube.com/" + path) {
            wv.load(URLRequest(url: url))
        } else if path.isEmpty, wv.url?.path != "/" {
            wv.load(URLRequest(url: home))
        }
        withAnimation { showHome = false }
    }

    func search(_ query: String) {
        var parts = URLComponents(string: "https://m.youtube.com/results")!
        parts.queryItems = [URLQueryItem(name: "search_query", value: query)]
        if let url = parts.url { current?.webView.load(URLRequest(url: url)) }
        withAnimation { showHome = false }
    }

    // MARK: Look, loop and ad blocking

    func applyTheme(_ p: Palette) {
        palette = p
        for tab in tabs {
            installScripts(on: tab)
            style(tab)
            tab.webView.evaluateJavaScript(Self.themeScript(p), completionHandler: nil)
        }
    }

    /// "off", "list" (repeat the whole playlist) or "one" (repeat the current video).
    func setLoop(_ mode: String) {
        loopMode = mode
        for tab in tabs {
            installScripts(on: tab)
            tab.webView.evaluateJavaScript("window.__npLoop = '\(mode)';", completionHandler: nil)
        }
    }

    private func style(_ tab: BrowserTab) {
        tab.webView.overrideUserInterfaceStyle = palette.isDark ? .dark : .light
        tab.webView.backgroundColor = UIColor(palette.bg)
        tab.webView.scrollView.backgroundColor = UIColor(palette.bg)
    }

    private func installScripts(on tab: BrowserTab) {
        let ucc = tab.webView.configuration.userContentController
        ucc.removeAllUserScripts()
        ucc.addUserScript(WKUserScript(source: "window.__npLoop = '\(loopMode)';", injectionTime: .atDocumentStart, forMainFrameOnly: true))
        ucc.addUserScript(WKUserScript(source: Self.script, injectionTime: .atDocumentStart, forMainFrameOnly: false))
        ucc.addUserScript(WKUserScript(source: Self.adScript, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        ucc.addUserScript(WKUserScript(source: Self.themeScript(palette), injectionTime: .atDocumentStart, forMainFrameOnly: true))
        if let rules = adRules {
            ucc.removeAllContentRuleLists()
            ucc.add(rules)
        }
    }

    private func compileAdRules() {
        WKContentRuleListStore.default()?.compileContentRuleList(
            forIdentifier: "NightPlayAds", encodedContentRuleList: Self.adRuleJSON) { [weak self] list, _ in
            DispatchQueue.main.async {
                guard let self = self, let list = list else { return }
                self.adRules = list
                for tab in self.tabs { tab.webView.configuration.userContentController.add(list) }
            }
        }
    }

    /// Stops ad and tracking requests before they load.
    private static let adRuleJSON = #"""
    [
      {"trigger": {"url-filter": "doubleclick\\.net"}, "action": {"type": "block"}},
      {"trigger": {"url-filter": "googlesyndication\\.com"}, "action": {"type": "block"}},
      {"trigger": {"url-filter": "googleadservices\\.com"}, "action": {"type": "block"}},
      {"trigger": {"url-filter": "google-analytics\\.com"}, "action": {"type": "block"}},
      {"trigger": {"url-filter": "adservice\\.google\\."}, "action": {"type": "block"}},
      {"trigger": {"url-filter": "youtube\\.com/api/stats/ads"}, "action": {"type": "block"}},
      {"trigger": {"url-filter": "youtube\\.com/pagead/"}, "action": {"type": "block"}},
      {"trigger": {"url-filter": "youtube\\.com/ptracking"}, "action": {"type": "block"}}
    ]
    """#

    /// Hides ad cards, skips or fast-forwards video ads, and tells the app which tabs are playing.
    private static let adScript = #"""
    (function () {
      if (window.top !== window) { return; }
      var report = function (state) { try { window.webkit.messageHandlers.np.postMessage(state); } catch (e) {} };
      document.addEventListener('playing', function (e) { if (e.target && e.target.tagName === 'VIDEO') { report('playing'); } }, true);
      document.addEventListener('pause', function (e) { if (e.target && e.target.tagName === 'VIDEO') { report('paused'); } }, true);
      document.addEventListener('ended', function (e) { if (e.target && e.target.tagName === 'VIDEO') { report('paused'); } }, true);

      var hide = 'ytm-promoted-sparkles-web-renderer, ytm-promoted-video-renderer, ytm-companion-ad-renderer,' +
        ' ad-slot-renderer, ytm-ad-slot-renderer, ytm-promoted-sparkles-text-search-renderer,' +
        ' ytm-paid-content-overlay-renderer, ytm-statement-banner-renderer, ytm-mealbar-promo-renderer,' +
        ' .ytp-ad-overlay-container, .ytp-ad-image-overlay, #player-ads, .ad-container' +
        ' { display: none !important; }';
      var addStyle = function () {
        if (document.getElementById('np-ads')) { return; }
        var root = document.head || document.documentElement;
        if (!root) { return; }
        var s = document.createElement('style');
        s.id = 'np-ads';
        s.textContent = hide;
        root.appendChild(s);
      };
      addStyle();
      document.addEventListener('DOMContentLoaded', addStyle);

      var skip = '.ytp-ad-skip-button, .ytp-ad-skip-button-modern, .ytp-skip-ad-button,' +
        ' .ytp-ad-skip-button-container button, .ytm-skip-ad-button';
      setInterval(function () {
        addStyle();
        var v = document.querySelector('video');
        if (!v) { return; }
        var ad = document.querySelector('.ad-showing, .ad-interrupting');
        if (ad) {
          if (!v.__npAd) { v.__npAd = true; v.__npWasMuted = v.muted; }
          v.muted = true;
          try { v.playbackRate = 16; } catch (e) {}
          if (isFinite(v.duration) && v.duration > 0 && v.currentTime < v.duration - 0.3) {
            v.currentTime = v.duration - 0.1;
          }
          var b = document.querySelector(skip);
          if (b) { b.click(); }
        } else if (v.__npAd) {
          v.__npAd = false;
          v.muted = !!v.__npWasMuted;
          v.playbackRate = 1;
        }
      }, 300);
    })();
    """#

    // MARK: Page messages and background play

    func userContentController(_ ucc: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let wv = message.webView, let tab = tabs.first(where: { $0.webView === wv }) else { return }
        switch message.body as? String {
        case "restart":
            // The page is reloading to restart a playlist: keep the app awake and press play once it loads.
            keepAlive(tab.webView, seconds: 20, playAt: [2.0, 4.0, 6.0, 9.0, 13.0],
                      js: "(function(){var v=document.querySelector('video'); if(v&&v.paused){v.play();}})();")
        case "playing":
            tab.isPlaying = true
        case "paused":
            tab.isPlaying = false
        default:
            break
        }
    }

    // iOS pauses web video when the app leaves the screen; nudge it back on.
    private func keepAlive(_ webView: WKWebView, seconds: Double, playAt delays: [Double], js: String) {
        var task: UIBackgroundTaskIdentifier = .invalid
        task = UIApplication.shared.beginBackgroundTask {
            UIApplication.shared.endBackgroundTask(task)
            task = .invalid
        }
        try? AVAudioSession.sharedInstance().setActive(true)
        for delay in delays {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak webView] in
                webView?.evaluateJavaScript(js, completionHandler: nil)
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) {
            if task != .invalid {
                UIApplication.shared.endBackgroundTask(task)
                task = .invalid
            }
        }
    }

    // Links that open a new window go into a new tab (or this one, if six are open).
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if navigationAction.targetFrame == nil {
            if newTab(url: navigationAction.request.url, showHome: false) == nil {
                webView.load(navigationAction.request)
            }
        }
        return nil
    }

    private static func themeScript(_ p: Palette) -> String {
        let css = """
        :root, html, html[dark], [dark] {
          --yt-spec-base-background: \(p.bgHex) !important;
          --yt-spec-raised-background: \(p.surfaceHex) !important;
          --yt-spec-menu-background: \(p.surfaceHex) !important;
          --yt-spec-general-background-a: \(p.bgHex) !important;
          --yt-spec-general-background-b: \(p.bgHex) !important;
          --yt-spec-general-background-c: \(p.surfaceHex) !important;
          --yt-spec-brand-background-solid: \(p.bgHex) !important;
          --yt-spec-brand-background-primary: \(p.bgHex) !important;
          --yt-spec-brand-background-secondary: \(p.surfaceHex) !important;
          --yt-spec-text-primary: \(p.textHex) !important;
          --yt-spec-text-secondary: \(p.subtextHex) !important;
          --yt-spec-icon-active-other: \(p.textHex) !important;
          --yt-spec-icon-inactive: \(p.textHex) !important;
          --yt-spec-call-to-action: \(p.accentHex) !important;
          --yt-spec-themed-blue: \(p.accentHex) !important;
          --yt-spec-static-brand-red: \(p.accentHex) !important;
          --yt-spec-badge-chip-background: \(p.surfaceHex) !important;
          --yt-spec-additive-background: \(p.surfaceHex) !important;
          --yt-spec-10-percent-layer: \(p.lineCSS) !important;
          --yt-spec-outline: \(p.lineCSS) !important;
          accent-color: \(p.accentHex);
        }
        html, body, ytm-app, ytm-mobile-topbar-renderer, ytm-pivot-bar-renderer,
        ytm-browse, ytm-search, ytm-watch, ytm-single-column-watch-next-results-renderer,
        .mobile-topbar-header, .pivot-bar-item-tab {
          background-color: \(p.bgHex) !important;
        }
        body, ytm-app {
          color: \(p.textHex) !important;
          font-family: Georgia, 'Times New Roman', serif !important;
        }
        a { color: inherit; }
        """
        return """
        (function () {
          var css = `\(css)`;
          var root = document.documentElement;
          if (!root) { return; }
          if (\(p.isDark ? "true" : "false")) { root.setAttribute('dark', ''); } else { root.removeAttribute('dark'); }
          var s = document.getElementById('np-theme');
          if (!s) { s = document.createElement('style'); s.id = 'np-theme'; (document.head || root).appendChild(s); }
          s.textContent = css;
        })();
        """
    }
}
