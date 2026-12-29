{ pkgs ? import <nixpkgs> {} }:

pkgs.mkShell {
  name = ".dotfiles nix dev shell";
  packages = [ pkgs.go ];

  shellHook = ''
    export GOROOT=$(go env GOROOT)
    export GOPATH=$HOME/go
    export PATH=$GOROOT/bin:$GOPATH/bin:$PATH

    # Mason expects Go at /usr/local/go; create that symlink once manually:
    # sudo ln -s "$GOROOT" /usr/local/go
  '';
}

