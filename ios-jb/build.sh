#!/usr/bin/env bash
# Build Magic V2Ray for Jailbroken iOS (Rootless iphoneos-arm64 & Rootful iphoneos-arm)
# Requirements on macOS: Xcode (iPhoneOS SDK), Go (matching core/xray-core/go.mod), ldid, dpkg-deb
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
OUT_DIR="$SCRIPT_DIR/dist"

if [ "$(uname -s)" != "Darwin" ]; then
    echo "Error: ios-jb/build.sh must be run on macOS with Xcode iPhoneOS SDK installed." >&2
    exit 1
fi

for tool in xcrun go ldid python3; do
    if ! command -v "$tool" >/dev/null 2>&1; then
        echo "Error: required tool '$tool' not found in PATH." >&2
        exit 1
    fi
done

VER_RAW="${MV_VERSION:-$(sed -n 's/^version=//p' "$ROOT_DIR/module/module.prop" | head -n 1 | tr -d '\r')}"
VER_RAW="${VER_RAW:-8.1.5}"
DEB_VER="${VER_RAW#v}"
MIN_IOS="${MIN_IOS:-14.0}"

SDK="$(xcrun --sdk iphoneos --show-sdk-path)"
CLANG="$(xcrun --sdk iphoneos --find clang)"
IOS_FLAGS="-arch arm64 -isysroot $SDK -miphoneos-version-min=$MIN_IOS"

echo "==> Building Magic V2Ray iOS Jailbreak v$DEB_VER (SDK: $SDK, min iOS $MIN_IOS)"

# 1. Ensure Xray-core submodule & apply Darwin/iOS patch if not already applied
if [ ! -f "$ROOT_DIR/core/xray-core/go.mod" ]; then
    echo "Error: core/xray-core submodule is missing. Run: git submodule update --init --depth 1 core/xray-core" >&2
    exit 1
fi

if [ -f "$SCRIPT_DIR/patches/xray-core-ios-jb.patch" ]; then
    if (cd "$ROOT_DIR/core/xray-core" && git apply --check "$SCRIPT_DIR/patches/xray-core-ios-jb.patch" 2>/dev/null); then
        echo "==> Applying xray-core-ios-jb.patch..."
        (cd "$ROOT_DIR/core/xray-core" && git apply "$SCRIPT_DIR/patches/xray-core-ios-jb.patch")
    else
        echo "==> xray-core-ios-jb.patch already applied."
    fi
fi

STAGE="$OUT_DIR/stage"
rm -rf "$STAGE"
mkdir -p "$STAGE/bin" "$STAGE/MagicV2Ray.app"

# 2. Build patched Xray-core for iOS arm64
echo "==> Compiling xray (GOOS=ios GOARCH=arm64)..."
(
    cd "$ROOT_DIR/core/xray-core"
    GOOS=ios GOARCH=arm64 CGO_ENABLED=1 \
        CC="$CLANG $IOS_FLAGS" \
        CGO_CFLAGS="$IOS_FLAGS" \
        CGO_LDFLAGS="$IOS_FLAGS" \
        go build -trimpath -ldflags="-s -w" -o "$STAGE/bin/xray" ./main
)

# 3. Build Magic V2Ray daemon (desktop/ ported to iOS)
echo "==> Compiling magicv2ray-ios (GOOS=ios GOARCH=arm64)..."
(
    cd "$ROOT_DIR/desktop"
    GOOS=ios GOARCH=arm64 CGO_ENABLED=1 \
        CC="$CLANG $IOS_FLAGS" \
        CGO_CFLAGS="$IOS_FLAGS" \
        CGO_LDFLAGS="$IOS_FLAGS" \
        go build -mod=mod -trimpath -ldflags="-s -w -X 'main.version=$VER_RAW'" \
        -o "$STAGE/bin/magicv2ray-ios" .
)

# 4. Build native WKWebView Home Screen app (MagicV2Ray.app)
echo "==> Compiling MagicV2Ray.app (UIKit + WKWebView)..."
"$CLANG" $IOS_FLAGS -O2 -fobjc-arc \
    -framework Foundation -framework CoreGraphics -framework UIKit -framework WebKit \
    -o "$STAGE/MagicV2Ray.app/MagicV2Ray" \
    "$SCRIPT_DIR/app/main.m"

sed "s/@@VERSION@@/$DEB_VER/g" "$SCRIPT_DIR/app/Info.plist" > "$STAGE/MagicV2Ray.app/Info.plist"
cp "$ROOT_DIR/app/src/main/assets/webroot/apple-touch-icon.png" "$STAGE/MagicV2Ray.app/AppIcon.png"

# 5. Sign binaries with jailbreak entitlements via ldid
echo "==> Signing binaries with ldid..."
ldid -S"$SCRIPT_DIR/entitlements.plist" "$STAGE/bin/xray"
ldid -S"$SCRIPT_DIR/entitlements.plist" "$STAGE/bin/magicv2ray-ios"
ldid -S"$SCRIPT_DIR/app-entitlements.plist" "$STAGE/MagicV2Ray.app/MagicV2Ray"

package_deb() {
    local variant="$1"   # rootless | rootful
    local arch="$2"      # iphoneos-arm64 | iphoneos-arm
    local prefix="$3"    # /var/jb | ""

    local pkg_root="$OUT_DIR/pkg-$variant"
    rm -rf "$pkg_root"

    local p="$pkg_root$prefix"
    mkdir -p \
        "$pkg_root/DEBIAN" \
        "$p/usr/libexec/magicv2ray" \
        "$p/usr/share/magicv2ray" \
        "$p/usr/bin" \
        "$p/Library/LaunchDaemons" \
        "$p/Applications"

    # Binaries & bundled geo assets (seedGeo looks next to xrayBin)
    cp "$STAGE/bin/xray" "$p/usr/libexec/magicv2ray/xray"
    cp "$STAGE/bin/magicv2ray-ios" "$p/usr/libexec/magicv2ray/magicv2ray-ios"
    chmod 755 "$p/usr/libexec/magicv2ray/xray" "$p/usr/libexec/magicv2ray/magicv2ray-ios"

    cp -R "$ROOT_DIR/app/src/main/assets/webroot" "$p/usr/share/magicv2ray/webroot"
    cp "$ROOT_DIR/module/bin/geoip.dat" "$ROOT_DIR/module/bin/geosite.dat" "$p/usr/share/magicv2ray/"
    ln -sf "$prefix/usr/share/magicv2ray/geoip.dat" "$p/usr/libexec/magicv2ray/geoip.dat"
    ln -sf "$prefix/usr/share/magicv2ray/geosite.dat" "$p/usr/libexec/magicv2ray/geosite.dat"

    # Native launcher app
    cp -R "$STAGE/MagicV2Ray.app" "$p/Applications/MagicV2Ray.app"
    chmod 755 "$p/Applications/MagicV2Ray.app/MagicV2Ray"

    # LaunchDaemon & CLI
    sed "s|@@PREFIX@@|$prefix|g" "$SCRIPT_DIR/daemon/com.magicv2ray.daemon.plist.in" \
        > "$p/Library/LaunchDaemons/com.magicv2ray.daemon.plist"
    chmod 644 "$p/Library/LaunchDaemons/com.magicv2ray.daemon.plist"

    sed "s|@@PREFIX@@|$prefix|g" "$SCRIPT_DIR/daemon/mv2-ios.in" \
        > "$p/usr/bin/mv2-ios"
    chmod 755 "$p/usr/bin/mv2-ios"

    # DEBIAN control & maintainer scripts
    sed -e "s|@@DEB_VERSION@@|$DEB_VER|g" -e "s|@@ARCH@@|$arch|g" \
        "$SCRIPT_DIR/debian/control.in" > "$pkg_root/DEBIAN/control"

    for script in postinst prerm postrm; do
        sed "s|@@PREFIX@@|$prefix|g" "$SCRIPT_DIR/debian/$script.in" > "$pkg_root/DEBIAN/$script"
        chmod 755 "$pkg_root/DEBIAN/$script"
    done

    local deb_file="$OUT_DIR/magic_v2ray_${DEB_VER}_${variant}_${arch}.deb"
    echo "==> Packaging $deb_file..."
    if command -v dpkg-deb >/dev/null 2>&1; then
        dpkg-deb --root-owner-group -Zxz -b "$pkg_root" "$deb_file" 2>/dev/null \
            || dpkg-deb -Zgzip -b "$pkg_root" "$deb_file"
    else
        python3 "$SCRIPT_DIR/mkdeb.py" "$pkg_root" "$deb_file"
    fi
}

package_deb "rootless" "iphoneos-arm64" "/var/jb"
package_deb "rootful"  "iphoneos-arm"   ""

echo "==> Done! Packages written to $OUT_DIR:"
ls -lh "$OUT_DIR"/*.deb
