#!/usr/bin/env bash
# 选股看板 iOS 打包脚本：在 macOS（Xcode 15+）或 GitHub Actions 上运行，产出可被 TrollStore（巨魔）安装的 IPA。
# 本机是 Windows，无法直接编译 iOS 工程，因此把脚本和完整工程准备好，到 Mac 上双击/执行即可。
# 用法：
#   cd stock_ios
#   bash build_trollstore_ipa.sh
# 产物：
#   stock_ios/选股看板-巨魔版.ipa
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
cd "$ROOT"

echo "[1/6] 检查工具链"
if ! command -v xcodebuild >/dev/null 2>&1; then
  echo "错误：未找到 xcodebuild，请在 macOS 安装 Xcode 并执行 xcode-select -s /Applications/Xcode.app" >&2
  exit 1
fi
if ! command -v node >/dev/null 2>&1; then
  echo "错误：未找到 Node.js 20+" >&2
  exit 1
fi

echo "[2/6] 安装依赖并同步 Capacitor Web 资源"
# 若同目录下存在最新看板 HTML，则先同步到 www（点击股票可拉起同花顺 v32+）
if [[ -f "../看板改造/apk_v2/index.html" ]]; then
  cp "../看板改造/apk_v2/index.html" "www/index.html"
  echo "已同步最新看板 HTML（../看板改造/apk_v2/index.html -> www/index.html）"
fi
npm install
npx cap sync ios

echo "[3/6] 清理旧产物"
rm -rf build/App.xcarchive build/ipa
mkdir -p build/ipa/Payload

echo "[4/6] 编译未签名 App（巨魔需要的裸包）"
xcodebuild \
  -project ios/App/App.xcodeproj \
  -scheme App \
  -configuration Release \
  -destination 'generic/platform=iOS' \
  -archivePath build/App.xcarchive \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY="" \
  PROVISIONING_PROFILE_SPECIFIER="" \
  SKIP_INSTALL=NO \
  BUILD_LIBRARY_FOR_DISTRIBUTION=YES \
  archive

echo "[5/6] 组装 IPA 并用 ldid 伪签名（保留 entitlements）"
APP_PATH="$(find build/App.xcarchive/Products/Applications -maxdepth 1 -name '*.app' -print -quit)"
if [[ -z "$APP_PATH" ]]; then
  echo "错误：archive 中没有找到 .app" >&2
  exit 1
fi
APP_NAME="$(basename "$APP_PATH")"
APP_BUNDLE="build/ipa/Payload/${APP_NAME}"
cp -R "$APP_PATH" build/ipa/Payload/
# 去掉 Xcode 可能写入的签名目录，避免与 ldid 伪签名冲突
rm -rf "${APP_BUNDLE}/_CodeSignature" "${APP_BUNDLE}/embedded.mobileprovision"

if command -v ldid >/dev/null 2>&1; then
  BINARY_NAME="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleExecutable' "${APP_BUNDLE}/Info.plist" 2>/dev/null || echo "${APP_NAME%.app}")"
  ldid -Sentitlements.plist "${APP_BUNDLE}/${BINARY_NAME}"
  echo "已用 ldid 伪签名（${APP_NAME}/${BINARY_NAME}），entitlements: get-task-allow=true"
else
  echo "提示：未安装 ldid，将生成未签名 IPA。巨魔通常也能安装；若报签名错误，请执行 brew install ldid 后重跑，或在巨魔设置里安装 ldid。"
fi

echo "[6/6] 压缩 IPA"
(cd build/ipa && zip -qry ../选股看板-巨魔版.ipa Payload)
echo "完成：$(cd "$ROOT" && pwd)/build/选股看板-巨魔版.ipa"
echo
echo "安装：把 IPA 传到 iPhone → 打开 TrollStore → 右上 + → 选择 IPA 安装。"
echo "前提：设备需已安装 TrollStore，且 iOS 版本在 14.0 beta2 - 16.6.1、16.7 RC(20H18) 或 17.0；17.0.1+ 暂不支持。"
echo "本工程 deployment target 为 iOS 15.0，因此实际可用范围还需要设备不低于 iOS 15.0。"
