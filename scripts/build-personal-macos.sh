#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
gpui_dir="$repo_root/apps/desktop-gpui"
app_bundle="$gpui_dir/target/release/bundle/macos/Cap.app"
fw="$app_bundle/Contents/Frameworks/Spacedrive.framework"
sign_id="${CAP_SIGN_IDENTITY:-21A1C3965BB1F1D3DC1DBD51D3ED95094F12FC03}"
install_app="${CAP_INSTALL_APP:-1}"

export PATH="$HOME/.cargo/bin:$PATH"
export MACOSX_DEPLOYMENT_TARGET="${MACOSX_DEPLOYMENT_TARGET:-12.3}"

cd "$gpui_dir"
cargo build --release

rm -rf "$app_bundle"
mkdir -p \
	"$app_bundle/Contents/MacOS" \
	"$app_bundle/Contents/Frameworks" \
	"$app_bundle/Contents/Resources/assets/backgrounds" \
	"$app_bundle/Contents/Resources/assets/music" \
	"$app_bundle/Contents/Resources/onnxruntime/lib"

cp "$gpui_dir/target/release/cap-gpui" "$app_bundle/Contents/MacOS/Cap"
chmod 755 "$app_bundle/Contents/MacOS/Cap"

cp -R "$repo_root/target/Frameworks/Spacedrive.framework" "$fw"
ln -sfn A "$fw/Versions/Current"
ln -sfn Versions/Current/Headers "$fw/Headers"
ln -sfn Versions/Current/Libraries "$fw/Libraries"
ln -sfn Versions/Current/Resources "$fw/Resources"
for link in "$fw/Versions/A/Libraries/"*.dylib; do
	if [[ -L "$link" ]]; then
		ln -sfn "$(basename "$(readlink "$link")")" "$link"
	fi
done

if [[ -f "$gpui_dir/icons/macos/icon.icns" ]]; then
	cp "$gpui_dir/icons/macos/icon.icns" "$app_bundle/Contents/Resources/icon.icns"
fi

for dir in macOS blue cities dark orange purple; do
	if [[ -d "$gpui_dir/assets/backgrounds/$dir" ]]; then
		cp -R "$gpui_dir/assets/backgrounds/$dir" "$app_bundle/Contents/Resources/assets/backgrounds/$dir"
	fi
done

if [[ -d "$gpui_dir/assets/music" ]]; then
	cp -R "$gpui_dir/assets/music/"*.mp3 "$app_bundle/Contents/Resources/assets/music/" 2>/dev/null || true
fi

if [[ -f "$repo_root/target/native-deps/onnxruntime/lib/libonnxruntime.dylib" ]]; then
	cp "$repo_root/target/native-deps/onnxruntime/lib/libonnxruntime.dylib" "$app_bundle/Contents/Resources/onnxruntime/lib/libonnxruntime.dylib"
fi

for lproj in "$gpui_dir/macos/"*.lproj; do
	if [[ -d "$lproj" ]]; then
		cp -R "$lproj" "$app_bundle/Contents/Resources/$(basename "$lproj")"
	fi
done

cat > "$app_bundle/Contents/Info.plist" << 'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleDevelopmentRegion</key>
	<string>en</string>
	<key>CFBundleDisplayName</key>
	<string>Cap</string>
	<key>CFBundleExecutable</key>
	<string>Cap</string>
	<key>CFBundleIconFile</key>
	<string>icon.icns</string>
	<key>CFBundleIdentifier</key>
	<string>so.cap.desktop</string>
	<key>CFBundleInfoDictionaryVersion</key>
	<string>6.0</string>
	<key>CFBundleName</key>
	<string>Cap</string>
	<key>CFBundlePackageType</key>
	<string>APPL</string>
	<key>CFBundleShortVersionString</key>
	<string>0.7.1</string>
	<key>CFBundleVersion</key>
	<string>0.7.1</string>
	<key>LSApplicationCategoryType</key>
	<string>public.app-category.video</string>
	<key>LSMinimumSystemVersion</key>
	<string>12.3</string>
	<key>NSHighResolutionCapable</key>
	<true/>
	<key>CFBundleLocalizations</key>
	<array>
		<string>en</string>
	</array>
	<key>CFBundleDocumentTypes</key>
	<array>
		<dict>
			<key>CFBundleTypeExtensions</key>
			<array>
				<string>cap</string>
			</array>
			<key>CFBundleTypeIconFile</key>
			<string>icon.icns</string>
			<key>CFBundleTypeName</key>
			<string>Cap Recording</string>
			<key>CFBundleTypeRole</key>
			<string>Editor</string>
			<key>LSHandlerRank</key>
			<string>Default</string>
			<key>LSTypeIsPackage</key>
			<true/>
		</dict>
	</array>
	<key>CFBundleURLTypes</key>
	<array>
		<dict>
			<key>CFBundleURLName</key>
			<string>so.cap.desktop</string>
			<key>CFBundleURLSchemes</key>
			<array>
				<string>cap-desktop</string>
			</array>
		</dict>
	</array>
	<key>NSCameraUsageDescription</key>
	<string>Cap uses your camera to record you in your Caps</string>
	<key>NSMicrophoneUsageDescription</key>
	<string>Cap uses your microphone to record you in your Caps</string>
	<key>NSAudioCaptureUsageDescription</key>
	<string>Cap records your computer's audio output during recordings</string>
	<key>NSScreenCaptureUsageDescription</key>
	<string>Cap captures your screen as part of recording your Caps</string>
	<key>NSCameraUseContinuityCameraDeviceType</key>
	<true/>
</dict>
</plist>
EOF

find "$fw" "$app_bundle/Contents/Resources" -type f -name "*.dylib" -exec codesign --force --sign "$sign_id" --timestamp=none {} \;
codesign --force --sign "$sign_id" --timestamp=none "$fw/Versions/A"
codesign --force --sign "$sign_id" --timestamp=none "$app_bundle/Contents/MacOS/Cap"
codesign --force --sign "$sign_id" --timestamp=none "$app_bundle"
codesign --verify --deep --strict "$app_bundle"

if [[ "$install_app" == "1" ]]; then
	osascript -e 'tell application "Cap" to quit' 2>/dev/null || true
	pkill -x Cap 2>/dev/null || true
	rm -rf /Applications/Cap.app
	cp -R "$app_bundle" /Applications/Cap.app
	codesign --verify --deep --strict /Applications/Cap.app
fi
