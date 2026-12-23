{
  lib,
  stdenv,
  xrt-combined,
  requireFile,
  dpkg,
  runCommandCC,
  writeShellApplication,
  python312,
  libuuid,
  ncurses,
  zlib,
  jq,
  coreutils,
}:
let
  version = "1.9.0";
  amd =
    name: sha256:
    requireFile {
      url = "https://download.amd.com/opendownload/RyzenAI/${version}/${name}";
      inherit name sha256;
    };
  rai = amd "ryzen-ai-runtime_1.9.0-1_amd64.deb" "7928fef49241f301d04287b06872d6ee051afad45125206e9a9240c27b1e4622";
  # Keep the vendor runtime isolated from the system ONNX Runtime and Mail Cat.
  runtime = stdenv.mkDerivation {
    pname = "ryzen-ai-probe-runtime";
    inherit version;
    preferLocalBuild = true;
    allowSubstitutes = false;

    dontUnpack = true;
    dontStrip = true;
    dontPatchELF = true;
    nativeBuildInputs = [ dpkg ];
    installPhase =
      if builtins.getEnv "RYZEN_AI_ACCEPT_LICENSES" != "1" then
        ''
          echo "Read https://ryzenai.docs.amd.com/en/latest/licenses.html and pkgs/ryzen-ai-probe/README.md" >&2
          exit 1
        ''
      else
        ''
          dpkg-deb -x ${rai} rai
          mkdir -p "$out"
          ln -s ${xrt-combined} "$out/xrt"
          cd rai/opt/amd/ryzenai/${version}
          cp -a onnxruntime voe-* quicktest "$out/"
          rm "$out/onnxruntime/lib/libstdc++.so.6"
        '';
  };
  probe = runCommandCC "ryzen-ai-probe-bin" { } ''
    mkdir -p "$out/bin"
    c++ -std=c++17 -O2 -I${runtime}/onnxruntime/include/onnxruntime ${./probe.cc} \
      -L${runtime}/onnxruntime/lib -lonnxruntime -o "$out/bin/probe"
  '';
in
writeShellApplication {
  name = "ryzen-ai-probe";
  runtimeInputs = [
    jq
    coreutils
  ];
  meta.platforms = [ "x86_64-linux" ];
  text = ''
    model=${runtime}/quicktest/test_model.onnx
    if (( $# )); then model=$(realpath -e "$1"); fi
    if ! [[ -r /dev/accel/accel0 && -w /dev/accel/accel0 ]]; then
      echo "NPU unavailable or inaccessible" >&2
      exit 2
    fi
    if [[ $(ulimit -Hl) != unlimited ]] && (( $(ulimit -Hl) < 65536 )); then
      echo "XRT needs at least 64 MiB locked memory. Check LimitMEMLOCK." >&2
      exit 2
    fi
    ulimit -Sl "$(ulimit -Hl)"
    tmp=$(mktemp -d)
    trap 'rm -rf "$tmp"' EXIT
    cd "$tmp"
    HOME="$tmp" XILINX_XRT=${runtime}/xrt RYZEN_AI_INSTALLATION_PATH=${runtime} \
      LD_LIBRARY_PATH=${runtime}/onnxruntime/lib:${runtime}/xrt/lib:${
        lib.makeLibraryPath [
          stdenv.cc.cc
          python312
          libuuid
          ncurses
          zlib
        ]
      } \
      ${probe}/bin/probe "$model"
    jq '[.[] | select(.args.provider == "VitisAIExecutionProvider") | .args.op_name] | unique' profile*.json
    jq -e '[.[].args.provider | select(. != null)] | group_by(.) |
      map({key: .[0],value:length}) | from_entries |
      if .VitisAIExecutionProvider then . else error("CPU fallback only") end' profile*.json
  '';
}
