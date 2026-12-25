import Foundation
import NailCore
import WebKit

/// Menjadikan HTML Stitch berdiri sendiri: CSS Tailwind dihitung sekali, lalu font dan gambarnya
/// ditanam di halaman. Hasilnya tampil di kanvas tanpa skrip dan tanpa internet.
///
/// Halamannya dibuka tanpa jaringan dan skripnya tidak dijalankan. Hanya Tailwind yang berjalan,
/// di dunia terpisah. Yang diunduh hanya dari alamat Google dan Tailwind di `hosts`.
@MainActor
final class DesignLocalizer: NSObject, WKNavigationDelegate {
    private static let hosts: Set<String> = [
        "cdn.tailwindcss.com", "fonts.googleapis.com", "fonts.gstatic.com", "lh3.googleusercontent.com",
    ]
    private static let maxBytes = 8_000_000
    private static let world = WKContentWorld.world(name: "nail-siapkan")

    private struct Parts: Decodable {
        let sheets: [String]
        let images: [String]
        let icons: [String]
    }

    private let view: WKWebView
    private var loading: CheckedContinuation<Void, Never>?
    private var missing = 0

    static func localize(_ html: String) async throws -> (html: String, missing: Int) {
        guard let rules = await DesignWebView.offlineRules() else {
            throw AgentFailure.other("Halaman desain tidak bisa disiapkan")
        }
        return try await DesignLocalizer(rules: rules).run(html)
    }

    private init(rules: WKContentRuleList) {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.defaultWebpagePreferences.allowsContentJavaScript = false
        config.userContentController.add(rules)
        view = WKWebView(frame: CGRect(x: 0, y: 0, width: 390, height: 844), configuration: config)
        super.init()
        view.navigationDelegate = self
    }

    private func run(_ html: String) async throws -> (html: String, missing: Int) {
        await withCheckedContinuation { continuation in
            loading = continuation
            view.loadHTMLString(html, baseURL: nil)
        }
        guard let json = try await evaluate(Self.inspect) as? String,
              let parts = try? JSONDecoder().decode(Parts.self, from: Data(json.utf8)) else {
            throw AgentFailure.other("Halaman desain tidak terbaca")
        }

        async let styles = styles(parts)
        async let images = images(parts.images)
        // WebKit membuang elemen script selama skrip halaman dimatikan, jadi dibaca dari teksnya.
        if html.contains("cdn.tailwindcss.com") {
            let address = html.firstMatch(of: /<script[^>]*\ssrc="(https:\/\/cdn\.tailwindcss\.com[^"]*)"/)
                .map { $0.1.replacingOccurrences(of: "&amp;", with: "&") }
            let config = html.firstMatch(of: /<script[^>]*\sid="tailwind-config"[^>]*>([\s\S]*?)<\/script>/)
                .map { String($0.1) } ?? ""
            guard let address, let data = await Self.fetch(address)?.data else {
                throw AgentFailure.other("CSS desain tidak bisa diunduh. Periksa internet.")
            }
            _ = try await evaluate(String(decoding: data, as: UTF8.self) + "\n;" + config + "\n;return ''")
            guard try await evaluate(Self.waitForTailwind) as? Bool == true else {
                throw AgentFailure.other("CSS desain tidak bisa disiapkan")
            }
        }
        let page = try await evaluate(Self.finish, ["fonts": await styles, "images": await images]) as? String
        guard let page else { throw AgentFailure.other("Halaman desain tidak terbaca") }
        return (page, missing)
    }

    private func evaluate(_ script: String, _ arguments: [String: Any] = [:]) async throws -> Any? {
        do {
            return try await view.callAsyncJavaScript(script, arguments: arguments, in: nil, contentWorld: Self.world)
        } catch {
            throw AgentFailure.other("Halaman desain tidak bisa disiapkan")
        }
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { finishLoading() }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: any Error) { finishLoading() }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: any Error) { finishLoading() }
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { finishLoading() }

    private func finishLoading() {
        loading?.resume()
        loading = nil
    }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
        action.request.url?.absoluteString == "about:blank" && action.navigationType == .other ? .allow : .cancel
    }

    // MARK: - Unduhan

    /// Lembar gaya font dengan berkas fontnya tertanam. Hanya huruf Latin, dan untuk ikon hanya
    /// ikon yang dipakai; berkas penuhnya lebih dari 1 MB.
    private func styles(_ parts: Parts) async -> String {
        var result = ""
        for address in Set(parts.sheets).sorted() {
            var sheet: Data?
            if address.contains("Material+Symbols"), !parts.icons.isEmpty {
                let names = Set(parts.icons).sorted().joined(separator: ",")
                sheet = await Self.fetch(address + "&icon_names=" + names)?.data
            }
            if sheet == nil { sheet = await Self.fetch(address)?.data }
            guard let sheet else { missing += 1; continue }
            var css = String(decoding: sheet, as: UTF8.self)
            for face in css.matches(of: /@font-face\s*\{[^}]*\}/).map({ String($0.output) }) {
                guard !face.contains("unicode-range") || face.contains("U+0000-00FF"),
                      let link = face.firstMatch(of: /url\((https:[^)]+)\)/)?.1 else {
                    css = css.replacingOccurrences(of: face, with: "")
                    continue
                }
                guard let font = await Self.fetch(String(link)) else {
                    missing += 1
                    css = css.replacingOccurrences(of: face, with: "")
                    continue
                }
                css = css.replacingOccurrences(of: String(link), with: Self.dataURL(font.data, "font/woff2"))
            }
            result += css + "\n"
        }
        return result
    }

    private func images(_ addresses: [String]) async -> [String: String] {
        var result: [String: String] = [:]
        for address in Set(addresses) {
            if let image = await Self.fetch(address), let type = image.type, type.hasPrefix("image/") {
                result[address] = Self.dataURL(image.data, type)
            } else {
                missing += 1
            }
        }
        return result
    }

    private static func dataURL(_ data: Data, _ type: String) -> String {
        "data:\(type);base64,\(data.base64EncodedString())"
    }

    private static func isAllowed(_ url: URL?) -> Bool {
        url?.scheme == "https" && url?.host().map(hosts.contains) == true
    }

    private static func fetch(_ address: String) async -> (data: Data, type: String?)? {
        guard let url = URL(string: address), isAllowed(url) else { return nil }
        var request = URLRequest(url: url, timeoutInterval: 30)
        // Google Fonts mengirim woff2 hanya ke browser yang dikenalnya.
        request.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15",
                         forHTTPHeaderField: "User-Agent")
        let session = URLSession(configuration: .ephemeral, delegate: RedirectGuard(), delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        guard let (data, response) = try? await session.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200, data.count <= maxBytes else { return nil }
        return (data, response.mimeType)
    }

    /// Pengalihan ke alamat lain tidak diikuti.
    private nonisolated final class RedirectGuard: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest) async -> URLRequest? {
            await DesignLocalizer.isAllowed(request.url) ? request : nil
        }
    }

    // MARK: - Skrip

    private static let inspect = """
        const all = s => [...document.querySelectorAll(s)];
        const images = all('img[src^="https:"]').map(e => e.getAttribute('src'));
        for (const e of all('[style*="url("]'))
          for (const m of e.getAttribute('style').matchAll(/url\\(["']?(https:[^"')]+)/g)) images.push(m[1]);
        return JSON.stringify({
          sheets: all('link[rel="stylesheet"][href^="https:"]').map(e => e.getAttribute('href')),
          images,
          icons: all('[class*="material-symbols"]').map(e => e.textContent.trim()).filter(t => /^[a-z0-9_]+$/.test(t)),
        });
        """

    private static let waitForTailwind = """
        const ready = () => [...document.querySelectorAll('style')].some(s => s.textContent.includes('tailwindcss v'));
        for (let i = 0; i < 100 && !ready(); i++) await new Promise(r => setTimeout(r, 50));
        return ready();
        """

    private static let finish = """
        document.querySelectorAll('script, link, base, iframe, object, embed, meta[http-equiv]').forEach(e => e.remove());
        for (const [from, to] of Object.entries(images)) {
          document.querySelectorAll('img').forEach(e => { if (e.getAttribute('src') === from) e.setAttribute('src', to); });
          document.querySelectorAll('[style*="url("]').forEach(e => e.setAttribute('style', e.getAttribute('style').split(from).join(to)));
        }
        const style = document.createElement('style');
        style.textContent = fonts;
        document.head.prepend(style);
        return '<!DOCTYPE html>\\n' + document.documentElement.outerHTML;
        """
}
