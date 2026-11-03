#!/bin/zsh
# Build DivanMode.app with only the Xcode Command Line Tools (no Xcode, no SwiftPM).
# Useful on older Macs where SwiftPM from the CLT cannot find the platform SDK path.
#
#   Scripts/build-clt.sh            build .build-clt/DivanMode.app
#   Scripts/build-clt.sh --install  also copy it to /Applications and launch it
#
# Signing: set DIVANMODE_SIGN_IDENTITY to a code signing identity (e.g. a self-signed
# one from Keychain Access) so macOS keeps the Accessibility permission across rebuilds.
# Without it the app is signed ad hoc and the permission must be granted again each build.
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
    -framework GameController -framework CoreGraphics -framework ApplicationServices \
    -framework AppKit -framework SwiftUI -o $OUT/DivanMode

APP=$OUT/DivanMode.app
rm -rf $APP
mkdir -p $APP/Contents/MacOS $APP/Contents/Resources
cp $ROOT/Distribution/Info.plist $APP/Contents/
cp $OUT/DivanMode $APP/Contents/MacOS/DivanMode
cp $ROOT/Distribution/AppIcon.icns $ROOT/Distribution/Resources/* $ROOT/Scripts/allow-lid-mode.sh $APP/Contents/Resources/
printf 'APPL????' > $APP/Contents/PkgInfo
codesign --force --sign "${DIVANMODE_SIGN_IDENTITY:--}" \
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
