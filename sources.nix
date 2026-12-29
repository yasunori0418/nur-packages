# .tack/pins.toml の [inputs.sources.<name>] を、パッケージ定義に渡す
# { pname, version, src } の形にする。
# version は、タグを追う pin ではタグ、コミットを追う pin では rev になる。
tack:
let
  pins = fromTOML (builtins.readFile ./.tack/pins.toml);
in
builtins.mapAttrs (
  pname: _:
  let
    meta = tack._meta.${pname};
  in
  {
    inherit pname;
    version = meta.tag or meta.rev;
    src = tack.${pname};
  }
) pins.inputs.sources
