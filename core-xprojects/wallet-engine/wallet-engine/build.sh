#!/bin/bash

set -euo pipefail
set -x

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

SOURCE_DIR="${1:-}"
BUILD_DIR="${2:-}"
PACKAGE_DIR="${3:-}"

if [ -z "$SOURCE_DIR" ] || [ -z "$BUILD_DIR" ] || [ -z "$PACKAGE_DIR" ]; then
    echo "Usage: $0 SOURCE_DIR BUILD_DIR PACKAGE_DIR"
    exit 1
fi

DEPLOYMENT_TARGET="12.0"

export PATH="$HOME/.cargo/bin:$PATH"
export RUSTUP_TOOLCHAIN="1.96.1"
export CARGO_INCREMENTAL=0

unset RUSTFLAGS
unset CARGO_ENCODED_RUSTFLAGS
unset RUSTC_WRAPPER
unset RUSTC_WORKSPACE_WRAPPER
unset CARGO_BUILD_TARGET
unset SDKROOT
unset CFLAGS
unset CXXFLAGS
unset CPPFLAGS
unset LDFLAGS
unset CPATH
unset LIBRARY_PATH
unset DYLD_LIBRARY_PATH
unset DYLD_FALLBACK_LIBRARY_PATH

if [ ! -f "$SOURCE_DIR/Cargo.toml" ]; then
    echo "wallet-engine sources are missing at $SOURCE_DIR"
    exit 1
fi

mkdir -p "$BUILD_DIR" "$PACKAGE_DIR"

SOURCE_DIR="$(cd "$SOURCE_DIR" && pwd)"
BUILD_DIR="$(cd "$BUILD_DIR" && pwd)"
PACKAGE_DIR="$(cd "$PACKAGE_DIR" && pwd)"

RUSTUP_BIN="$HOME/.cargo/bin/rustup"

if [ ! -x "$RUSTUP_BIN" ]; then
    RUSTUP_BIN="$(command -v rustup)"
fi

"$RUSTUP_BIN" toolchain install 1.96.1 --profile minimal

CARGO_BIN="$("$RUSTUP_BIN" which cargo --toolchain 1.96.1)"
export RUSTC="$("$RUSTUP_BIN" which rustc --toolchain 1.96.1)"

export CARGO="$CARGO_BIN"

"$CARGO_BIN" --version
"$RUSTC" --version

REPOSITORY_ROOT="$(cd "$SCRIPT_DIR/../../.." && pwd -P)"

. "$REPOSITORY_ROOT/buildbox/cache-paths.sh"

telegram_configure_caches "$REPOSITORY_ROOT" "$BUILD_DIR"

ENGINE_CARGO_DIR="$TELEGRAM_CARGO_CACHE_PATH/wallet-engine"

echo "Cleaning WalletEngine caches"

rm -rf "${ENGINE_CARGO_DIR:?}/lib"
rm -rf "${ENGINE_CARGO_DIR:?}/xtask"
rm -rf "$SOURCE_DIR/target/bindings-host"

mkdir -p "$ENGINE_CARGO_DIR"

cd "$SOURCE_DIR"

for RUST_TARGET in aarch64-apple-darwin x86_64-apple-darwin; do

    "$RUSTUP_BIN" target add "$RUST_TARGET" \
        --toolchain 1.96.1

    PATH_REMAP="target.$RUST_TARGET.rustflags=[\"--remap-path-prefix=$HOME/.cargo=~/.cargo\", \"--remap-path-prefix=$REPOSITORY_ROOT=telegrammacos\"]"

    MACOSX_DEPLOYMENT_TARGET="$DEPLOYMENT_TARGET" \
    CARGO_TARGET_DIR="$ENGINE_CARGO_DIR/lib" \
    "$CARGO_BIN" build \
        --config "$PATH_REMAP" \
        --package wallet-engine \
        --release \
        --locked \
        --target "$RUST_TARGET"

done

lipo -create \
    "$ENGINE_CARGO_DIR/lib/aarch64-apple-darwin/release/libwallet_engine.a" \
    "$ENGINE_CARGO_DIR/lib/x86_64-apple-darwin/release/libwallet_engine.a" \
    -output "$BUILD_DIR/libwallet_engine.a"

echo "Generating Swift bindings"

export MACOSX_DEPLOYMENT_TARGET="$DEPLOYMENT_TARGET"

CARGO="$CARGO_BIN" \
CARGO_TARGET_DIR="$ENGINE_CARGO_DIR/xtask" \
"$CARGO_BIN" run \
    --manifest-path xtask/Cargo.toml \
    --target-dir "$ENGINE_CARGO_DIR/xtask" \
    --locked \
    -- bindings swift

mkdir -p "$PACKAGE_DIR/Sources/WalletEngineFFI"

cp \
    "$SOURCE_DIR/bindings/swift/Sources/WalletEngineFFI/WalletEngineFFI.swift" \
    "$PACKAGE_DIR/Sources/WalletEngineFFI/"

python3 "$SCRIPT_DIR/apply-ffi-availability.py" \
    "$SCRIPT_DIR/ffi-availability.txt" \
    "$PACKAGE_DIR/Sources/WalletEngineFFI/WalletEngineFFI.swift"

HEADERS_DIR="$BUILD_DIR/headers"

rm -rf "$HEADERS_DIR"
mkdir -p "$HEADERS_DIR"

cp \
    "$SOURCE_DIR/bindings/swift/Sources/wallet_engineFFI/wallet_engineFFI.h" \
    "$HEADERS_DIR/"

cp \
    "$SOURCE_DIR/bindings/swift/Sources/wallet_engineFFI/module.modulemap" \
    "$HEADERS_DIR/"

rm -rf "$PACKAGE_DIR/wallet_engineFFI.xcframework"

xcodebuild -create-xcframework \
    -library "$BUILD_DIR/libwallet_engine.a" \
    -headers "$HEADERS_DIR" \
    -output "$PACKAGE_DIR/wallet_engineFFI.xcframework"

lipo -info "$BUILD_DIR/libwallet_engine.a"

cp \
    "$PACKAGE_DIR/Sources/WalletEngineFFI/WalletEngineFFI.swift" \
    "$BUILD_DIR/WalletEngineFFI.swift"

echo "WalletEngine build completed successfully"
