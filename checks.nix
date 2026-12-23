{
  self,
  pkgs,
  nixpkgs,
  system,
  packages,
}:
let
  evaluate =
    enable:
    (nixpkgs.lib.nixosSystem {
      inherit system;
      modules = [
        self.nixosModules.default
        {
          hardware.amd-npu.enable = enable;
          system.stateVersion = "26.11";
        }
      ];
    }).config;
  on = evaluate true;
  off = evaluate false;
  examine = on.systemd.services.amd-npu-examine;
  xrt = packages.xrt-combined;
in
{
  module =
    assert !(off.systemd.services ? amd-npu-examine);
    assert !(off.environment.sessionVariables ? XILINX_XRT);
    assert builtins.elem "amdxdna" on.boot.kernelModules;
    assert builtins.any (p: p.name == "amd-xdna-udev") on.services.udev.packages;
    assert builtins.elem xrt on.environment.systemPackages;
    assert on.environment.sessionVariables.XRT_PATH == "${xrt}";
    assert examine.wantedBy == [ ] && examine.serviceConfig.LimitMEMLOCK == "1G";
    assert on.security.pam.loginLimits == off.security.pam.loginLimits;
    pkgs.runCommand "amd-npu-module-check" { } "touch $out";
  layout = pkgs.runCommand "amd-npu-layout-check" { } ''
    test -x ${xrt}/bin/xrt-smi
    test -e ${xrt}/lib/libxrt_coreutil.so
    test -e ${xrt}/lib/libxrt_driver_xdna.so.2
    grep -F "${xrt}" ${xrt}/lib/pkgconfig/xrt.pc
    touch "$out"
  '';
}
