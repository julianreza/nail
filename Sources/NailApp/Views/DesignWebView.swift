import SwiftUI
import WebKit

struct DesignPin: Codable, Equatable {
    let number: Int
    let path: String
}

/// Menampilkan satu layar desain dan melaporkan elemen yang diklik saat mode komentar.
///
/// HTML-nya buatan agent, jadi diperlakukan sebagai isi asing: skripnya tidak dijalankan,
/// tidak boleh membuka jaringan atau halaman lain, dan tidak menyimpan data. Skrip Nail
/// sendiri berjalan di dunia terpisah yang tidak terlihat oleh halamannya.
struct DesignWebView: NSViewRepresentable {
    let html: String
    /// Tema yang ditambahkan di atas desainnya.
    var css = ""
    /// Lebar layar yang ditiru, dalam piksel CSS.
    let pageWidth: CGFloat
    let picking: Bool
    let pins: [DesignPin]
    let onPick: (_ path: String, _ label: String) -> Void

    static let world = WKContentWorld.world(name: "nail")

    /// Memblokir semua alamat jaringan; isi `data:` tetap boleh.
    static func offlineRules() async -> WKContentRuleList? {
        try? await WKContentRuleListStore.default()?.compileContentRuleList(
            forIdentifier: "nail-design",
            encodedContentRuleList: #"[{"trigger":{"url-filter":"^[a-z]+://"},"action":{"type":"block"}}]"#)
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> DesignPage {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.defaultWebpagePreferences.allowsContentJavaScript = false
        let content = config.userContentController
        content.addUserScript(WKUserScript(source: Self.script, injectionTime: .atDocumentEnd,
                                           forMainFrameOnly: true, in: Self.world))
        content.add(context.coordinator, contentWorld: Self.world, name: "nail")
        let view = DesignPage(frame: .zero, configuration: config)
        view.navigationDelegate = context.coordinator
        view.setAccessibilityLabel("Pratinjau desain")
        context.coordinator.view = view
        return view
    }

    func updateNSView(_ view: DesignPage, context: Context) {
        let coordinator = context.coordinator
        coordinator.onPick = onPick
        view.pageWidth = pageWidth
        coordinator.show(html: html, css: css, picking: picking, pins: pins)
    }

    static func dismantleNSView(_ view: DesignPage, coordinator: Coordinator) {
        view.configuration.userContentController.removeAllScriptMessageHandlers()
        view.stopLoading()
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
        weak var view: DesignPage?
        var onPick: (String, String) -> Void = { _, _ in }
        private var html: String?
        private var css = ""
        private var picking = false
        private var pins: [DesignPin] = []
        private var loaded = false

        func show(html: String, css: String, picking: Bool, pins: [DesignPin]) {
            let changed = css != self.css || picking != self.picking || pins != self.pins
            self.picking = picking
            self.pins = pins
            self.css = css
            if html != self.html {
                self.html = html
                loaded = false
                Task { await load(html) }
            } else if changed {
                push()
            }
        }

        /// Tanpa daftar blokir halamannya tidak dimuat sama sekali.
        private func load(_ html: String) async {
            guard let list = await DesignWebView.offlineRules(), let view, html == self.html else { return }
            view.configuration.userContentController.removeAllContentRuleLists()
            view.configuration.userContentController.add(list)
            // Tema ikut dimuat, supaya warna aslinya tidak sempat berkedip.
            view.loadHTMLString(css.isEmpty ? html : html + "<style id=\"nail-tema\">\(css)</style>", baseURL: nil)
        }

        private func push() {
            guard loaded, let view, let data = try? JSONEncoder().encode(pins),
                  let json = String(data: data, encoding: .utf8) else { return }
            view.callAsyncJavaScript("window.nail.theme(css); window.nail.set(picking, JSON.parse(pins))",
                                     arguments: ["css": css, "picking": picking, "pins": json],
                                     in: nil, in: DesignWebView.world) { _ in
                MainActor.assumeIsolated { view.photographIfOffscreen() }
            }
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            loaded = true
            push()
        }

        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
            // Hanya halaman yang dimuat Nail; tautan dan formulir di desain tidak ke mana-mana.
            action.request.url?.absoluteString == "about:blank" && action.navigationType == .other ? .allow : .cancel
        }

        func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
            guard picking, let body = message.body as? [String: String],
                  let path = body["path"], let label = body["label"] else { return }
            onPick(path, label)
        }
    }

    /// Selector dibuat dari urutan elemen, jadi tetap menunjuk elemen yang sama selama
    /// susunannya tidak berubah.
    private static let script = """
    (() => {
      const layer = document.createElement('div');
      layer.setAttribute('aria-hidden', 'true');
      layer.style.cssText = 'position:absolute;left:0;top:0;width:0;height:0;z-index:2147483647;pointer-events:none';
      const box = document.createElement('div');
      box.style.cssText = 'position:absolute;display:none;border:2px solid #2FB3A8;border-radius:6px;background:rgba(47,179,168,.14);box-sizing:border-box';
      layer.append(box);
      document.documentElement.append(layer);
      let picking = false, pins = [], marks = [];
      const target = e => {
        let el = e.target;
        if (!(el instanceof Element) || layer.contains(el)) return null;
        el = el.closest('svg') || el.closest('button,a') || el;
        return el === document.documentElement || el === document.body ? null : el;
      };
      const path = el => {
        const parts = [];
        for (; el && el !== document.body && el.parentElement; el = el.parentElement) {
          const same = [...el.parentElement.children].filter(x => x.tagName === el.tagName);
          parts.unshift(el.tagName.toLowerCase() + ':nth-of-type(' + (same.indexOf(el) + 1) + ')');
        }
        return ['body', ...parts].join(' > ');
      };
      const label = el => {
        const tag = el.tagName.toLowerCase();
        const kind = tag === 'button' || el.getAttribute('role') === 'button' ? 'Tombol'
          : tag === 'a' ? 'Tautan' : ['svg', 'img', 'canvas', 'picture'].includes(tag) ? 'Gambar'
          : ['input', 'select', 'textarea'].includes(tag) ? 'Isian'
          : el.children.length === 0 ? 'Teks' : 'Bagian';
        const words = (el.getAttribute('aria-label') || el.getAttribute('alt') || (tag === 'svg' ? '' : el.innerText) || '')
          .replace(/\\s+/g, ' ').trim();
        return words ? kind + ': ' + (words.length > 40 ? words.slice(0, 40) + '…' : words) : kind;
      };
      const place = () => pins.forEach((pin, i) => {
        let el = null;
        try { el = document.querySelector(pin.path); } catch {}
        const r = el && el.getBoundingClientRect();
        marks[i].style.display = r ? 'flex' : 'none';
        if (!r) return;
        marks[i].style.left = Math.max(2, r.left + scrollX - 13) + 'px';
        marks[i].style.top = Math.max(2, r.top + scrollY - 13) + 'px';
      });
      let style = document.getElementById('nail-tema');
      if (!style) {
        style = document.createElement('style');
        document.head.append(style);
      }
      window.nail = { theme(css) { if (style.textContent !== css) style.textContent = css; }, set(on, list) {
        picking = on; pins = list;
        document.documentElement.style.cursor = on ? 'crosshair' : '';
        if (!on) box.style.display = 'none';
        marks.forEach(m => m.remove());
        marks = pins.map(pin => {
          const m = document.createElement('div');
          m.textContent = pin.number;
          m.style.cssText = 'position:absolute;width:26px;height:26px;border-radius:50%;align-items:center;justify-content:center;background:#2FB3A8;color:#2B2A2D;border:2px solid #fff;box-sizing:border-box;font:700 13px/1 -apple-system,system-ui,sans-serif';
          layer.append(m);
          return m;
        });
        place();
      } };
      addEventListener('mousemove', e => {
        const el = picking && target(e);
        box.style.display = el ? 'block' : 'none';
        if (!el) return;
        const r = el.getBoundingClientRect();
        Object.assign(box.style, { left: r.left + scrollX + 'px', top: r.top + scrollY + 'px', width: r.width + 'px', height: r.height + 'px' });
      }, true);
      addEventListener('click', e => {
        if (!picking) return;
        e.preventDefault(); e.stopPropagation();
        const el = target(e);
        if (el) webkit.messageHandlers.nail.postMessage({ path: path(el), label: label(el) });
      }, true);
      addEventListener('scroll', place, true);
      addEventListener('resize', place);
    })();
    """
}

/// Halaman desain yang diperkecil supaya lebarnya selalu `pageWidth` piksel CSS.
final class DesignPage: WKWebView {
    var pageWidth: CGFloat = 390 { didSet { fit() } }

    override func setFrameSize(_ size: NSSize) {
        super.setFrameSize(size)
        fit()
    }

    private func fit() {
        guard bounds.width > 0 else { return }
        let zoom = bounds.width / pageWidth
        if abs(pageZoom - zoom) > 0.001 { pageZoom = zoom }
    }

    /// Isi WKWebView digambar proses lain, jadi foto layar memerlukan salinan gambarnya.
    func photographIfOffscreen() {
        guard Capture.isOffscreen else { return }
        takeSnapshot(with: nil) { [weak self] image, _ in
            guard let self, let image else { return }
            subviews.filter { $0 is NSImageView }.forEach { $0.removeFromSuperview() }
            let photo = NSImageView(frame: bounds)
            photo.image = image
            photo.imageScaling = .scaleAxesIndependently
            addSubview(photo)
        }
    }
}
