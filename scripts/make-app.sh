#!/usr/bin/env bash
# Membangun build/Nail.app. Hanya berjalan di macOS.
set -euo pipefail
cd "$(dirname "$0")/.."
# CommandLineTools tidak cukup untuk makro SwiftUI dan swift-testing; pakai Xcode saat ada.
if [[ -z "${DEVELOPER_DIR:-}" && -d /Applications/Xcode.app/Contents/Developer ]]; then
  export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi

# Alamat dan publishable key Supabase dari supabase.env, kalau ada. Berkasnya hanya dibaca sebagai
# teks, tidak dijalankan, dan nilainya tidak pernah dicetak. Aturannya sama dengan CloudConfig.
setting() {
  local value
  value="$(sed -n "s/^[[:space:]]*$1=//p" supabase.env | tail -n 1 | tr -d '\r' | sed 's/[[:space:]]*$//')"
  case "$value" in
    \"*\" | \'*\') value="${value:1:${#value}-2}" ;;
  esac
  printf '%s' "$value"
}
refuse() { echo "supabase.env: $1" >&2; exit 1; }
read_cloud() {
  # Rentang huruf di pola hanya ASCII.
  local LC_ALL=C
  local url_pattern='^(https://[A-Za-z0-9.-]+|http://127\.0\.0\.1)(:[0-9]+)?/?$'
  local key_pattern='^sb_publishable_[A-Za-z0-9_-]+$'
  cloud_url="$(setting NAIL_SUPABASE_URL)"
  cloud_key="$(setting NAIL_SUPABASE_KEY)"
  [[ -n "$cloud_url" ]] || refuse "NAIL_SUPABASE_URL belum diisi."
  [[ -n "$cloud_key" ]] || refuse "NAIL_SUPABASE_KEY belum diisi."
  [[ "$cloud_url$cloud_key" != *sb_secret_* ]] \
    || refuse "secret key (sb_secret_…) tidak boleh ada di dalam app. Pakai publishable key (sb_publishable_…)."
  [[ "$cloud_key" != eyJ* ]] || refuse "kunci lama (eyJ…) tidak dipakai. Pakai publishable key (sb_publishable_…)."
  [[ "$cloud_url" =~ $url_pattern ]] \
    || refuse "NAIL_SUPABASE_URL harus alamat https tanpa path, mis. https://nama.supabase.co. http hanya untuk 127.0.0.1."
  [[ "$cloud_key" =~ $key_pattern ]] || refuse "NAIL_SUPABASE_KEY harus publishable key yang diawali sb_publishable_."
}
cloud_url="" cloud_key=""
if [[ -e supabase.env ]]; then read_cloud; fi

swift build -c release --product NailApp
app=build/Nail.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$(swift build -c release --show-bin-path)/NailApp" "$app/Contents/MacOS/NailApp"
cp THIRD_PARTY_NOTICES.md "$app/Contents/Resources/"
cp -R Resources/skills "$app/Contents/Resources/skills"
# Ikon terang dan gelap; gambarnya dibuat oleh scripts/make-icon.swift.
xcrun actool "$PWD/Resources/Nail.icon" --compile "$PWD/$app/Contents/Resources" --app-icon Nail \
  --platform macosx --minimum-deployment-target 26.0 --output-partial-info-plist "$PWD/build/icon.plist" \
  --errors --warnings >build/icon.log || { cat build/icon.log >&2; exit 1; }
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>Nail</string>
  <key>CFBundleDisplayName</key><string>Nail</string>
  <key>CFBundleIdentifier</key><string>com.julianreza.nail</string>
  <key>CFBundleExecutable</key><string>NailApp</string>
  <key>CFBundleIconFile</key><string>Nail</string>
  <key>CFBundleIconName</key><string>Nail</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>0.1</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>CFBundleDevelopmentRegion</key><string>id</string>
  <key>LSMinimumSystemVersion</key><string>26.0</string>
  <key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
if [[ -n "$cloud_url" ]]; then
  plutil -insert NailSupabaseURL -string "$cloud_url" "$app/Contents/Info.plist"
  plutil -insert NailSupabaseKey -string "$cloud_key" "$app/Contents/Info.plist"
fi
codesign --sign - --force "$app"
echo "Jadi: $app"
