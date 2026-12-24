#!/bin/zsh
# Assemble an unsigned DivanMode.app around a built binary. The Makefile, build-clt.sh and the
# release workflow all use it, so every build carries the same resources.
#   Scripts/bundle-app.sh <binary> <path/to/DivanMode.app>
set -euo pipefail

ROOT=${0:A:h:h}
BINARY=$1
APP=$2
[[ $APP == *.app ]] || { echo "the second argument must end in .app"; exit 1; }

rm -rf $APP
mkdir -p $APP/Contents/MacOS $APP/Contents/Resources/Controllers
cp $BINARY $APP/Contents/MacOS/DivanMode
cp $ROOT/Distribution/Info.plist $APP/Contents/
cp $ROOT/Distribution/AppIcon.icns $ROOT/Distribution/Resources/* $ROOT/Scripts/allow-lid-mode.sh \
    $ROOT/Examples/profiles/tv.json $APP/Contents/Resources/
cp $ROOT/Controllers/*.json $APP/Contents/Resources/Controllers/
printf 'APPL????' > $APP/Contents/PkgInfo

BUILD_STAMP="$(LC_ALL=en_US.UTF-8 date '+%-d %b %H:%M'), $(git -C $ROOT rev-parse --short HEAD 2>/dev/null || echo local)"
[[ -n $(git -C $ROOT status --porcelain 2>/dev/null) ]] && BUILD_STAMP+="+"
/usr/libexec/PlistBuddy -c "Add :DivanModeBuild string $BUILD_STAMP" $APP/Contents/Info.plist
