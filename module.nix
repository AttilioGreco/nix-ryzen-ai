{ packages }:
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.hardware.amd-npu;
in
{
  options.hardware.amd-npu = {
    enable = lib.mkEnableOption "AMD XDNA NPU access and XRT";
    package = lib.mkOption {
      type = lib.types.package;
      default = packages.xrt-combined;
      defaultText = lib.literalExpression "nix-ryzen-ai.packages.x86_64-linux.xrt-combined";
      description = "XRT including the XDNA userspace plugin.";
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = config.nixpkgs.hostPlatform.system == "x86_64-linux";
        message = "AMD XDNA support in nix-ryzen-ai requires x86_64-linux.";
      }
    ];
    boot.kernelModules = [ "amdxdna" ];
    # Tag before 73-seat-late.rules applies the active seat ACL.
    services.udev.packages = [
      (pkgs.writeTextFile {
        name = "amd-xdna-udev";
        destination = "/lib/udev/rules.d/70-amd-npu.rules";
        text = ''
          SUBSYSTEM=="accel", DRIVERS=="amdxdna", GROUP="render", MODE="0660", TAG+="uaccess"
        '';
      })
    ];
    # No wantedBy: run only when the administrator requests a diagnostic.
    systemd.services.amd-npu-examine = {
      description = "List AMD accelerators visible to XRT";
      unitConfig.ConditionPathExistsGlob = "/dev/accel/accel*";
      serviceConfig = {
        Type = "oneshot";
        ExecStart = "${cfg.package}/bin/xrt-smi examine";
        DynamicUser = true;
        SupplementaryGroups = [ "render" ];
        LimitMEMLOCK = "1G";
        PrivateTmp = true;
        PrivateNetwork = true;
        ProtectHome = true;
        NoNewPrivileges = true;
      };
    };
    environment.systemPackages = [ cfg.package ];
    environment.sessionVariables = {
      XILINX_XRT = "${cfg.package}";
      XRT_PATH = "${cfg.package}";
    };
  };
}
