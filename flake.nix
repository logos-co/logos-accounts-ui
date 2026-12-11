{
  description = "logos-accounts-ui: hold an account's key, write its log, publish it.";

  inputs = {
    # Follows master; flake.lock holds the revision. The view compiles against
    # the host's design system at runtime, so a release branch pins the
    # builder its Basecamp release builds with.
    logos-module-builder.url = "github:logos-co/logos-module-builder";

    # The LEZ wallet, which pays for every write to the account registry.
    lez_core.url = "github:logos-blockchain/logos-execution-zone-module/fdd6a75a74c6b18a11f5d92eb625c628fd251ac8";

    # libp2p, which carries a publish to an account relay.
    libp2p_module.url = "github:logos-co/logos-libp2p-module/v1.1.1";

    # The account crates need a newer Rust than the builder's 1.89. Official
    # binaries, built against an old glibc, so the archive still links into a
    # plugin built against the builder's.
    rust-overlay.url = "github:oxalica/rust-overlay";
    rust-overlay.inputs.nixpkgs.follows = "logos-module-builder/nixpkgs";

    # The LEZ release the registry client pins. Its `lee` build script embeds
    # program binaries from an artifacts/ directory it looks for above itself,
    # which the vendored crate lacks.
    logos-execution-zone = {
      url = "github:logos-blockchain/logos-execution-zone/v0.4.1";
      flake = false;
    };
  };

  outputs = inputs@{ logos-module-builder, rust-overlay, logos-execution-zone, ... }:
    let
      common = logos-module-builder.lib.common;
      lib = logos-module-builder.inputs.nixpkgs.lib;

      # The archive is linked into the plugin, so it has to reach every target
      # the plugin does. x86_64-windows is the builder's cross pseudo-system,
      # and common.mkPkgs is what routes it to logos-nix's mingw package set --
      # nixpkgs.legacyPackages has no such attribute.
      targets = common.systems ++ [ "x86_64-windows" ];

      # The account write path.
      #
      # It is built HERE rather than in a repository of its own, and handed to
      # externalLibInputs as a package rather than as a flake input, because
      # that entry is resolved as `input.packages.<system>.<name>` and nothing
      # requires the thing holding those packages to be a flake. Two things
      # follow, both of them the reason for doing it this way: the archive is
      # built against logos-module-builder's own nixpkgs by construction, which
      # is what a separate library flake needs a `follows` to achieve; and the
      # library and the plugin that links it are versioned by one commit.
      accountCore = system:
        let
          pkgs = common.mkPkgs system;
          # rust-bin from the build system, as the builder does for
          # nix.rust.toolchain: extending the mingw set with the overlay
          # rebuilds its build tools from source, and sqlite fails there.
          bpkgs = common.mkPkgsWith [ rust-overlay.overlays.default ] (common.buildSystemFor system);
          rust = bpkgs.rust-bin.stable."1.93.0".minimal.override {
            targets = [ pkgs.stdenv.hostPlatform.rust.rustcTarget ];
          };
          rustPlatform = pkgs.makeRustPlatform { cargo = rust; rustc = rust; };
        in rustPlatform.buildRustPackage {
          pname = "logos-account-core";
          version = "0.4.2";

          # Never copy a local `target/` into the store: it is hundreds of MB of
          # build cache, and nix path: sources do not honour .gitignore.
          src = pkgs.lib.cleanSourceWith {
            src = ./rust-core;
            filter = path: _type: baseNameOf path != "target";
          };

          cargoLock = {
            lockFile = ./rust-core/Cargo.lock;
            # Cargo records no checksum for a git dependency; the pure
            # alternative is an `outputHashes` entry rewritten at every re-pin.
            allowBuiltinFetchGit = true;
          };

          preBuild = ''
            cp -r ${logos-execution-zone}/artifacts "$NIX_BUILD_TOP/artifacts"
          '';

          # The vault, the staging rules and the C ABI, all of which are correct
          # or not without a runtime to host them. Under cross the test binary
          # is a PE the Linux builder cannot run.
          doCheck = pkgs.stdenv.hostPlatform == pkgs.stdenv.buildPlatform;

          # A staticlib crate installs nothing by default. Ship the archive and
          # the header in the lib/+include/ layout LogosModule.cmake resolves.
          installPhase = ''
            runHook preInstall
            mkdir -p $out/lib $out/include
            find target -name 'liblogos_account_core.a' -exec cp {} $out/lib/ \;
            cp ${./include/account_core.h} $out/include/account_core.h
            test -f $out/lib/liblogos_account_core.a
            runHook postInstall
          '';
        };
      base = logos-module-builder.lib.mkLogosQmlModule {
        src = ./.;
        configFile = ./metadata.json;
        flakeInputs = inputs;

        externalLibInputs = {
          logos_account_core = {
            input = {
              packages = lib.genAttrs targets (system: {
                logos_account_core = accountCore system;
              });
            };
            packages.default = "logos_account_core";
          };
        };
      };

      # `nix run .#walkthrough`: write a whole account log headless -- make a
      # key, name the account, endorse an installation, publish -- and hold the
      # finished window open. It captures the numbered screenshots in
      # doctests/images on the way through, and the doc-test launches it to
      # capture one shot of the published log (see doctests/accounts-ui.test.yaml).
      # APP_BIN is this flake's standalone runner; the driver scripts are
      # bundled from ./doctests/walkthrough.
      walkthroughRunner = system:
        let pkgs = import logos-module-builder.inputs.nixpkgs { inherit system; };
        in pkgs.writeShellApplication {
          name = "accounts-ui-walkthrough";
          runtimeInputs = with pkgs; [ nodejs coreutils util-linux procps bash ];
          text = ''
            export APP_BIN="${base.apps.${system}.default.program}"
            exec bash ${./doctests/walkthrough}/run-walkthrough-show.sh "$@"
          '';
        };

      # x86_64-windows is the builder's cross pseudo-system: nixpkgs has no such
      # package set, and there is nothing here to run a headless walkthrough on,
      # so it gets the base outputs unchanged.
      runnable = system: lib.hasSuffix "-linux" system || lib.hasSuffix "-darwin" system;

      withWalkthrough = attr: entry: builtins.mapAttrs
        (system: outputs:
          if runnable system then outputs // { walkthrough = entry system; } else outputs)
        attr;
    in
    base // {
      apps = withWalkthrough base.apps
        (system: { type = "app"; program = "${walkthroughRunner system}/bin/accounts-ui-walkthrough"; });
      # Also a package so `nix build .#walkthrough` resolves: the doc-test runner
      # pre-builds its launch target that way to warm the store before the run.
      packages = withWalkthrough base.packages walkthroughRunner;
    };
}
