{
  description = "z13ctl — control RGB, fans, TDP, and undervolting on the 2025 ASUS ROG Flow Z13";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs = { self, nixpkgs }:
    let
      system = "x86_64-linux";
      pkgs = nixpkgs.legacyPackages.${system};
      version = self.shortRev or (self.dirtyShortRev or "dev");

      mkZ13ctl = pkgs: pkgs.buildGoModule {
        pname = "z13ctl";
        inherit version;
        src = ./.;

        vendorHash = "sha256-ftkcianIR36PNAoMOVuk4lUr7goWUcHhjyNseUraJU0=";

        subPackages = [ "." ];

        ldflags = [
          "-s"
          "-w"
          "-X github.com/dahui/z13ctl/cmd.Version=${version}"
        ];

        postInstall = ''
          install -Dm644 contrib/systemd/user/z13ctl.socket  $out/lib/systemd/user/z13ctl.socket
          install -Dm644 contrib/systemd/user/z13ctl.service $out/lib/systemd/user/z13ctl.service
        '';

        meta = with pkgs.lib; {
          description = "RGB, fan, TDP and undervolt control for the 2025 ASUS ROG Flow Z13";
          homepage = "https://github.com/dahui/z13ctl";
          license = licenses.asl20;
          mainProgram = "z13ctl";
          platforms = [ "x86_64-linux" ];
        };
      };

      z13ctlPkg = mkZ13ctl pkgs;
    in
    {
      packages.${system} = {
        default = z13ctlPkg;
        z13ctl = z13ctlPkg;
      };

      apps.${system}.default = {
        type = "app";
        program = "${z13ctlPkg}/bin/z13ctl";
      };

      devShells.${system}.default = pkgs.mkShell {
        packages = with pkgs; [ go gopls golangci-lint goreleaser gnumake ];
      };

      overlays.default = final: _prev: { z13ctl = mkZ13ctl final; };

      nixosModules.default = self.nixosModules.z13ctl;
      nixosModules.z13ctl = { config, lib, pkgs, ... }:
        let
          cfg = config.services.z13ctl;
          chgrp = "${pkgs.coreutils}/bin/chgrp";
          chmod = "${pkgs.coreutils}/bin/chmod";
          sh = "${pkgs.bash}/bin/sh";

          # NOTE: Mirrors cmd/setup.go::buildRulesContent. The Go path is what
          # `z13ctl setup` writes on non-NixOS distros; here the same rules are
          # rendered into services.udev.extraRules. Keep both in sync.
          udevRules = ''
            # z13ctl — ASUS ROG Flow Z13 device access (group: ${cfg.group})
            SUBSYSTEM=="hidraw", ATTRS{idVendor}=="0b05", ATTRS{idProduct}=="18c6", MODE="0660", GROUP="${cfg.group}"
            SUBSYSTEM=="hidraw", ATTRS{idVendor}=="0b05", ATTRS{idProduct}=="1a30", MODE="0660", GROUP="${cfg.group}"
            ACTION=="add", SUBSYSTEM=="platform-profile", RUN+="${chgrp} ${cfg.group} /sys%p/profile", RUN+="${chmod} g+w /sys%p/profile"
            ACTION=="add", SUBSYSTEM=="platform-profile", KERNELS=="asus-nb-wmi", RUN+="${chgrp} ${cfg.group} /sys/class/power_supply/BAT0/charge_control_end_threshold", RUN+="${chmod} g+w /sys/class/power_supply/BAT0/charge_control_end_threshold"
            ACTION=="add", SUBSYSTEM=="input", KERNEL=="event*", ATTRS{name}=="Asus WMI hotkeys", MODE="0660", GROUP="${cfg.group}"
            ACTION=="add", SUBSYSTEM=="firmware-attributes", KERNEL=="asus-armoury", RUN+="${chgrp} ${cfg.group} /sys/class/firmware-attributes/asus-armoury/attributes/boot_sound/current_value", RUN+="${chmod} g+w /sys/class/firmware-attributes/asus-armoury/attributes/boot_sound/current_value"
            ACTION=="add", SUBSYSTEM=="firmware-attributes", KERNEL=="asus-armoury", RUN+="${chgrp} ${cfg.group} /sys/class/firmware-attributes/asus-armoury/attributes/panel_overdrive/current_value", RUN+="${chmod} g+w /sys/class/firmware-attributes/asus-armoury/attributes/panel_overdrive/current_value"
            ACTION=="add", SUBSYSTEM=="hwmon", ATTR{name}=="asus_custom_fan_curve", RUN+="${sh} -c '${chgrp} ${cfg.group} /sys%p/pwm*; ${chmod} g+w /sys%p/pwm*'"
            ACTION=="add", SUBSYSTEM=="hwmon", ATTR{name}=="asus", RUN+="${sh} -c 'for f in /sys%p/pwm*_enable; do [ -e \"$$f\" ] && ${chgrp} ${cfg.group} \"$$f\" && ${chmod} g+w \"$$f\"; done'"
            ACTION=="add", SUBSYSTEM=="platform", KERNEL=="asus-nb-wmi", RUN+="${sh} -c 'for f in /sys/devices/platform/asus-nb-wmi/ppt_*; do [ -e \"$$f\" ] && ${chgrp} ${cfg.group} \"$$f\" && ${chmod} g+w \"$$f\"; done'"
          '';
        in
        {
          options.services.z13ctl = {
            enable = lib.mkEnableOption "z13ctl daemon and ASUS ROG Flow Z13 device permissions";

            package = lib.mkOption {
              type = lib.types.package;
              default = self.packages.${pkgs.stdenv.hostPlatform.system}.z13ctl;
              defaultText = lib.literalExpression "z13ctl.packages.\${pkgs.system}.z13ctl";
              description = "The z13ctl package to use.";
            };

            group = lib.mkOption {
              type = lib.types.str;
              default = "users";
              example = "wheel";
              description = ''
                Unix group granted read/write access to the Z13's HID devices,
                sysfs profile/battery/fan/TDP/firmware-attributes nodes, and the
                Armoury Crate button input device. Members of this group can
                run `z13ctl` without sudo.
              '';
            };

            permsService.enable = lib.mkOption {
              type = lib.types.bool;
              default = true;
              description = ''
                Install `z13ctl-perms.service`, a system oneshot that fixes
                permissions on sysfs nodes which appear after udev's
                observable ADD events (battery charge threshold,
                firmware-attributes current_value, ryzen_smu sysfs).
              '';
            };

            userUnits.enable = lib.mkOption {
              type = lib.types.bool;
              default = true;
              description = ''
                Install the z13ctl systemd *user* socket and service so the
                daemon starts on login (socket-activated). Disable if you
                want to manage the daemon manually.
              '';
            };
          };

          config = lib.mkIf cfg.enable {
            environment.systemPackages = [ cfg.package ];

            services.udev.extraRules = udevRules;

            systemd.services.z13ctl-perms = lib.mkIf cfg.permsService.enable {
              description = "z13ctl sysfs permissions (battery + firmware-attributes + ryzen_smu)";
              wantedBy = [ "multi-user.target" ];
              after = [ "sysinit.target" ];
              serviceConfig = {
                Type = "oneshot";
                RemainAfterExit = true;
              };
              script = ''
                for f in /sys/class/power_supply/BAT*/charge_control_end_threshold; do
                  [ -e "$f" ] && ${chgrp} ${cfg.group} "$f" && ${chmod} g+w "$f"
                done
                for f in /sys/class/firmware-attributes/asus-armoury/attributes/boot_sound/current_value \
                         /sys/class/firmware-attributes/asus-armoury/attributes/panel_overdrive/current_value; do
                  [ -e "$f" ] && ${chgrp} ${cfg.group} "$f" && ${chmod} g+w "$f"
                done
                for f in /sys/kernel/ryzen_smu_drv/smu_args \
                         /sys/kernel/ryzen_smu_drv/mp1_smu_cmd \
                         /sys/kernel/ryzen_smu_drv/rsmu_cmd; do
                  [ -e "$f" ] && ${chgrp} ${cfg.group} "$f" && ${chmod} g+w "$f" || true
                done
              '';
            };

            systemd.user.sockets.z13ctl = lib.mkIf cfg.userUnits.enable {
              description = "z13ctl control socket";
              wantedBy = [ "sockets.target" ];
              socketConfig = {
                ListenStream = "%t/z13ctl/z13ctl.sock";
                SocketMode = "0660";
                DirectoryMode = "0750";
              };
            };

            systemd.user.services.z13ctl = lib.mkIf cfg.userUnits.enable {
              description = "z13ctl device daemon";
              requires = [ "z13ctl.socket" ];
              after = [ "z13ctl.socket" ];
              wantedBy = [ "graphical-session.target" ];
              serviceConfig = {
                Type = "notify";
                ExecStart = "${cfg.package}/bin/z13ctl daemon";
                Restart = "on-failure";
              };
            };
          };
        };
    };
}
