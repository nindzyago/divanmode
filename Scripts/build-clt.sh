#!/bin/zsh
# Build DivanMode.app with only the Xcode Command Line Tools (no Xcode, no SwiftPM).
# Useful on older Macs where SwiftPM from the CLT cannot find the platform SDK path.
#
#   Scripts/build-clt.sh            build .build-clt/DivanMode.app
#   Scripts/build-clt.sh --install  also copy it to /Applications and launch it
#
# Signing: a stable identity keeps the Accessibility permission across rebuilds, because
# macOS then remembers the certificate rather than the hash of this exact build.
# DIVANMODE_SIGN_IDENTITY picks one; otherwise the self-signed "JoyMapKit Local Signing"
# certificate in the login keychain is used when present (it need not be trusted).
# Without either the app is signed ad hoc and the permission must be granted again each build.
set -euo pipefail

ROOT=${0:A:h:h}
OUT=$ROOT/.build-clt
ARCH=${DIVANMODE_ARCH:-$(uname -m)}
TARGET=$ARCH-apple-macos13.0
SWIFT_LOG_VERSION=1.5.4
FLAGS=(-target $TARGET -O -wmo -parse-as-library)

mkdir -p $OUT
if [[ ! -d $OUT/swift-log ]]; then
    git clone -q --depth 1 --branch $SWIFT_LOG_VERSION https://github.com/apple/swift-log.git $OUT/swift-log
fi
if [[ ! -f $OUT/Logging.o ]]; then
    swiftc $FLAGS -module-name Logging -emit-module -emit-module-path $OUT/Logging.swiftmodule \
        -c $OUT/swift-log/Sources/Logging/*.swift -o $OUT/Logging.o
fi

swiftc $FLAGS -module-name DivanModeCore -I $OUT -emit-module -emit-module-path $OUT/DivanModeCore.swiftmodule \
    -c $(find $ROOT/Sources/DivanModeCore -name '*.swift') -o $OUT/DivanModeCore.o
swiftc $FLAGS -module-name DivanModeApp -I $OUT \
    -c $(find $ROOT/Sources/DivanModeApp -name '*.swift') -o $OUT/DivanModeApp.o
swiftc -target $TARGET $OUT/DivanModeApp.o $OUT/DivanModeCore.o $OUT/Logging.o \
    -framework GameController -framework IOKit -framework CoreGraphics -framework ApplicationServices \
    -framework AppKit -framework SwiftUI -o $OUT/DivanMode

APP=$OUT/DivanMode.app
rm -rf $APP
mkdir -p $APP/Contents/MacOS $APP/Contents/Resources
cp $ROOT/Distribution/Info.plist $APP/Contents/
BUILD_STAMP="$(LC_ALL=en_US.UTF-8 date '+%-d %b %H:%M'), $(git -C $ROOT rev-parse --short HEAD 2>/dev/null || echo local)"
[[ -n $(git -C $ROOT status --porcelain 2>/dev/null) ]] && BUILD_STAMP+="+"
/usr/libexec/PlistBuddy -c "Add :DivanModeBuild string $BUILD_STAMP" $APP/Contents/Info.plist
cp $OUT/DivanMode $APP/Contents/MacOS/DivanMode
cp $ROOT/Distribution/AppIcon.icns $ROOT/Distribution/Resources/* $ROOT/Scripts/allow-lid-mode.sh $APP/Contents/Resources/
printf 'APPL????' > $APP/Contents/PkgInfo
SIGN_IDENTITY=${DIVANMODE_SIGN_IDENTITY:-}
if [[ -z $SIGN_IDENTITY ]] && security find-identity -p codesigning | grep -q '"JoyMapKit Local Signing"'; then
    SIGN_IDENTITY="JoyMapKit Local Signing"
fi
echo "Signing with: ${SIGN_IDENTITY:-ad hoc}"
codesign --force --sign "${SIGN_IDENTITY:--}" \
    --entitlements $ROOT/Distribution/Entitlements/DivanMode.entitlements $APP
codesign --verify --deep --strict $APP
echo "Built $APP"

if [[ ${1:-} == --install ]]; then
    pkill -x DivanMode || true
    sleep 1
    rm -rf /Applications/DivanMode.app
    ditto $APP /Applications/DivanMode.app
    open -a /Applications/DivanMode.app --stdout $OUT/run.log --stderr $OUT/run.log
    echo "Installed and launched /Applications/DivanMode.app (log: $OUT/run.log)"
fi
