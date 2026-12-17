workflows:
  xyegram-macos:
    name: Xyegram Rust Diagnostic
    instance_type: mac_mini_m2
    max_build_duration: 30

    environment:
      xcode: latest
      vars:
        MACOSX_DEPLOYMENT_TARGET: "12.0"
        RUSTUP_TOOLCHAIN: "1.96.1"
        CARGO_INCREMENTAL: "0"
        CMAKE_POLICY_VERSION_MINIMUM: "3.5"

    scripts:
      - name: Download dependencies
        script: |
          set -e
          git submodule update --init --recursive

      - name: Install Rust
        script: |
          set -e

          export PATH="$HOME/.cargo/bin:$PATH"

          if ! command -v rustup >/dev/null 2>&1; then
            curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y --profile minimal
          fi

          rustup toolchain install 1.96.1 --profile minimal
          rustup default 1.96.1

          rustup target add aarch64-apple-darwin
          rustup target add x86_64-apple-darwin

          echo "PATH=$PATH" >> "$CM_ENV"

          rustc --version
          cargo --version

      - name: Diagnose WalletEngine
        script: |
          set -e
          set -o pipefail

          export PATH="$HOME/.cargo/bin:$PATH"

          unset RUSTFLAGS
          unset CARGO_ENCODED_RUSTFLAGS
          unset RUSTC_WRAPPER
          unset RUSTC_WORKSPACE_WRAPPER
          unset SDKROOT
          unset DYLD_LIBRARY_PATH
          unset DYLD_FRAMEWORK_PATH
          unset DYLD_FALLBACK_LIBRARY_PATH
          unset CARGO_BUILD_TARGET

          export RUSTC="$(rustup which rustc --toolchain 1.96.1)"
          export CARGO="$(rustup which cargo --toolchain 1.96.1)"
          export MACOSX_DEPLOYMENT_TARGET=12.0
          export CARGO_INCREMENTAL=0

          ROOT="$PWD"
          mkdir -p "$ROOT/artifacts"

          cd submodules/telegram-ios/third-party/wallet-engine/wallet-engine

          echo "=== Rust toolchain ==="
          rustup show
          rustc -vV
          cargo -vV

          echo "=== Cargo configuration ==="

          for f in .cargo/config .cargo/config.toml "$HOME/.cargo/config.toml"; do
            if [ -f "$f" ]; then
              echo "$f"
              cat "$f"
            fi
          done

          export CARGO_TARGET_DIR="$(mktemp -d)/wallet-engine"

          echo "=== Standalone WalletEngine build ==="

          "$CARGO" build \
            --package wallet-engine \
            --release \
            --locked \
            --target aarch64-apple-darwin \
            -vv 2>&1 | tee "$ROOT/artifacts/rust-build.log"

          echo "=== Swift bindings test ==="

          "$CARGO" run \
            --manifest-path xtask/Cargo.toml \
            --locked \
            -- bindings swift \
            2>&1 | tee "$ROOT/artifacts/bindings.log"

          echo "=== DIAGNOSTIC SUCCESS ==="

    artifacts:
      - artifacts/*.log
