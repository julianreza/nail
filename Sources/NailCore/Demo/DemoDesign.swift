import Foundation

/// Desain contoh. Susunannya mengikuti layar yang dibuat Google Stitch saat uji coba
/// 25 Desember 2026, ditulis ulang supaya berdiri sendiri: tanpa font, gambar, atau skrip
/// dari internet, dan tanpa logo pihak lain.
public enum DemoDesign {
    /// Versi pertama membawa tiga kekurangan hasil uji: QR kecil dengan nominal yang salah,
    /// teks tombol yang kurang kontras, dan jarak yang terlalu longgar. Revisi memperbaikinya.
    public static func screens(revised: Bool) -> [DesignScreen] {
        [DesignScreen(id: "bayar", name: "Layar bayar", html: page(title: "Pembayaran QRIS", pay(revised))),
         DesignScreen(id: "rekap", name: "Rekap harian", html: page(title: "Rekap harian", recap))]
    }

    private static func page(title: String, _ main: String) -> String {
        """
        <!DOCTYPE html>
        <html lang="id"><head><meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1"><title>\(title)</title>
        <style>
        :root{--utama:#2FB3A8;--di-atas-utama:#1C1C1A;--utama-teks:#0B625B;--latar:#FAF9F5;--permukaan:#fff;--teks:#1C1C1A;--teks-pelengkap:#55605D;--garis:#E6E4DE;--huruf:-apple-system,system-ui,sans-serif;--sudut:16px}
        *{box-sizing:border-box;margin:0}
        body{min-height:100vh;display:flex;flex-direction:column;background:var(--latar);color:var(--teks);font:400 15px/1.45 var(--huruf)}
        header{display:flex;align-items:center;justify-content:center;height:64px;box-shadow:0 1px 3px #0001;background:var(--latar);position:sticky;top:0}
        h1{font-size:21px;font-weight:700}
        main{flex:1;display:flex;flex-direction:column;width:100%;max-width:448px;margin:0 auto;padding:24px}
        .muted{color:var(--teks-pelengkap);font-size:13px;font-weight:600}
        .total{font-size:34px;font-weight:700;letter-spacing:-.02em}
        .card{background:var(--permukaan);border-radius:var(--sudut);box-shadow:0 4px 16px #1e293b0d;padding:24px}
        .center{text-align:center}
        .qr{display:block;width:240px;height:240px;margin:16px auto;background:#fff;border:1px solid var(--garis);border-radius:12px}
        .status{display:inline-flex;gap:8px;align-items:center;padding:8px 16px;border-radius:99px;background:#DFF4F1;color:#0B625B;font-size:13px;font-weight:600}
        .action{width:100%;min-height:52px;border:0;border-radius:var(--sudut);background:var(--utama);font:600 15px var(--huruf);cursor:pointer}
        .action:hover{filter:brightness(.95)}
        table{width:100%;border-collapse:collapse}
        th{text-align:left;color:var(--teks-pelengkap);font-size:13px}
        td,th{padding:12px 0;border-bottom:1px solid var(--garis)}
        td:last-child,th:last-child{text-align:right;font-variant-numeric:tabular-nums}
        </style></head><body>
        <header><h1>\(title)</h1></header>
        \(main)
        </body></html>
        """
    }

    private static func pay(_ revised: Bool) -> String {
        let gap = revised ? "gap:20px" : "justify-content:space-between"
        let code = revised
            ? "<svg class=\"qr\" viewBox=\"-2 -2 29 29\" role=\"img\" aria-label=\"Kode QR\">\(modules)</svg>"
            : """
              <svg class="qr" viewBox="0 0 120 120" role="img" aria-label="Kode QR">
              <rect x="8" y="26" width="104" height="68" rx="5" fill="#E9EFEE" stroke="#CFD8D6"/>
              <rect x="14" y="32" width="92" height="56" rx="2" fill="#fff"/>
              <text x="60" y="41" font-size="5" text-anchor="middle" fill="#1C1C1A">Total Rp 125.000</text>
              <g transform="translate(44 46) scale(1.3)">\(modules)</g></svg>
              """
        return """
        <main style="\(gap)">
        <section class="center"><p class="muted">Total bayar</p><p class="total">Rp 85.000</p></section>
        <section class="card center"><span class="muted">QRIS</span>
        \(code)
        <span class="status"><span aria-hidden="true">⧗</span><span>Menunggu pembayaran</span></span></section>
        <button class="action" type="button" style="color:\(revised ? "var(--di-atas-utama)" : "#fff")">Cek status pembayaran</button>
        </main>
        """
    }

    private static let recap = """
        <main style="gap:20px">
        <section><p class="muted">Total minggu ini</p><p class="total">Rp 4.910.000</p></section>
        <section class="card"><table>
        <thead><tr><th>Hari</th><th>Penjualan</th></tr></thead>
        <tbody><tr><td>Senin</td><td>1.250.000</td></tr><tr><td>Selasa</td><td>980.000</td></tr>
        <tr><td>Rabu</td><td>1.430.000</td></tr><tr><td>Kamis</td><td>1.250.000</td></tr></tbody></table></section>
        </main>
        """

    /// Kotak 25x25 yang menyerupai kode QR; bukan kode yang bisa dipindai.
    private static let modules: String = {
        let corners = [(0, 0), (18, 0), (0, 18)]
        var path = ""
        for y in 0..<25 {
            for x in 0..<25 {
                let dark: Bool
                if let corner = corners.first(where: { (-1...7).contains(x - $0.0) && (-1...7).contains(y - $0.1) }) {
                    let ring = max(abs(x - corner.0 - 3), abs(y - corner.1 - 3))
                    dark = ring == 3 || ring <= 1
                } else {
                    dark = (x * 7 + y * 13 + x * y * 5 + (x ^ y) * 3) % 11 < 5
                }
                if dark { path += "M\(x) \(y)h1v1h-1z" }
            }
        }
        return "<path fill=\"#1C1C1A\" d=\"\(path)\"/>"
    }()
}
