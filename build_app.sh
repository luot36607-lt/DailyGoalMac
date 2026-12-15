#!/bin/zsh
set -euo pipefail

export TMPDIR="/tmp"
SCRIPT_DIR="${0:A:h}"
MODE="${1:-Release}"

if [[ "$MODE" == "Debug" ]]; then
    OUT_DIR="$SCRIPT_DIR/build_debug"
    SWIFT_FLAGS=(-Onone -g -D DEBUG)
else
    OUT_DIR="$SCRIPT_DIR/dist"
    SWIFT_FLAGS=(-O -whole-module-optimization)
fi

APP_BUNDLE="$OUT_DIR/DailyGoal.app"
CONTENTS_DIR="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"
MODULE_CACHE="/tmp/dailygoal_swift_module_cache"

rm -rf "$APP_BUNDLE"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR" "$MODULE_CACHE"

# 1. 直接将多分辨率 Retina PNG 组装为标准 macOS AppIcon.icns
SRC_ICONS="$SCRIPT_DIR/DailyGoalApp/Assets.xcassets/AppIcon.appiconset" \
OUT_ICNS="$RESOURCES_DIR/AppIcon.icns" \
/usr/bin/python3 - << 'PYEOF'
import os, struct

src = os.environ["SRC_ICONS"]
out = os.environ["OUT_ICNS"]
entries = [
    (b"icp4", "icon_16.png"),
    (b"ic11", "icon_16@2x.png"),
    (b"icp5", "icon_32.png"),
    (b"ic12", "icon_32@2x.png"),
    (b"ic07", "icon_128.png"),
    (b"ic13", "icon_128@2x.png"),
    (b"ic08", "icon_256.png"),
    (b"ic14", "icon_256@2x.png"),
    (b"ic09", "icon_512.png"),
    (b"ic10", "icon_512@2x.png"),
]
chunks = bytearray()
for ostype, fname in entries:
    with open(os.path.join(src, fname), "rb") as f:
        data = f.read()
    chunks += ostype + struct.pack(">I", 8 + len(data)) + data

with open(out, "wb") as f:
    f.write(b"icns" + struct.pack(">I", 8 + len(chunks)) + chunks)
PYEOF

# 2. 写入 Info.plist 与 PkgInfo
cat > "$CONTENTS_DIR/Info.plist" << 'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>zh_CN</string>
    <key>CFBundleDisplayName</key>
    <string>每日目标</string>
    <key>CFBundleExecutable</key>
    <string>DailyGoal</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>local.dailygoal.app</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>每日目标</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSApplicationCategoryType</key>
    <string>public.app-category.productivity</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSPrincipalClass</key>
    <string>NSApplication</string>
</dict>
</plist>
EOF

printf "APPL????" > "$CONTENTS_DIR/PkgInfo"

# 3. 编译全部 Swift 源码为原生可执行文件（无需完整 Xcode，仅需 Command Line Tools）
ARCH="$(uname -m)"
SDK_PATH="$(xcrun --sdk macosx --show-sdk-path)"

swiftc \
    -sdk "$SDK_PATH" \
    -target "${ARCH}-apple-macosx14.0" \
    -module-cache-path "$MODULE_CACHE" \
    -parse-as-library \
    "${SWIFT_FLAGS[@]}" \
    "$SCRIPT_DIR"/DailyGoalApp/*.swift \
    -framework AppKit \
    -framework SwiftUI \
    -framework Combine \
    -framework ServiceManagement \
    -framework UserNotifications \
    -framework UniformTypeIdentifiers \
    -o "$MACOS_DIR/DailyGoal"

# 4. 本地 Ad-hoc 签名
codesign --force --deep --sign - "$APP_BUNDLE"

echo "✅ 打包成功 [$MODE]: $APP_BUNDLE"
