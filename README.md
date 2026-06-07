# z13ctl

RGB lighting, performance profiles, battery limit, fan curves, TDP control,
CPU undervolting, and display settings for the 2025 ASUS ROG Flow Z13 on
Linux.

[![License](https://img.shields.io/badge/license-Apache%202.0-blue.svg)](LICENSE)

`z13ctl` implements the Aura HID protocol directly against the Linux `hidraw`
interface — no kernel patches, no external daemons. System settings (profiles,
battery limit, boot sound, panel overdrive, fan curves, TDP) use the standard
asus-wmi and asus-armoury sysfs interfaces. CPU undervolting uses the
`ryzen_smu` kernel module for AMD Curve Optimizer control. A background daemon
persists state across reboots, restores volatile settings after sleep/resume,
and watches the Armoury Crate button.

## Install

```sh
# Arch Linux (AUR)
yay -S z13ctl-bin

# Debian / Ubuntu
sudo apt install ./z13ctl_*.deb

# Fedora / RHEL
sudo dnf install ./z13ctl_*.rpm

# Manual (from release tarball)
tar xzf z13ctl_*_linux_amd64.tar.gz
sudo install -Dm755 z13ctl /usr/local/bin/z13ctl
sudo z13ctl setup
```

### NixOS

This repo ships a flake with a NixOS module that declaratively replaces
`sudo z13ctl setup` + `make install-perms-service` + `make install-service`:

```nix
# flake.nix
{
  inputs.z13ctl.url = "github:dahui/z13ctl";

  outputs = { self, nixpkgs, z13ctl }: {
    nixosConfigurations.my-z13 = nixpkgs.lib.nixosSystem {
      system = "x86_64-linux";
      modules = [
        z13ctl.nixosModules.default
        ({ ... }: {
          services.z13ctl.enable = true;
          # services.z13ctl.group = "wheel";  # optional, defaults to "users"
        })
      ];
    };
  };
}
```

Or try it without installing: `nix run github:dahui/z13ctl -- list`.

See the [Installation guide](https://dahui.github.io/z13ctl/installation/) for
systemd service setup, source builds, and uninstall instructions.

## Quick Start

```sh
# Solid cyan at full brightness
z13ctl apply --color cyan --brightness high

# Breathing red
z13ctl apply --mode breathe --color red --speed slow

# Rainbow wave
z13ctl apply --mode rainbow --speed normal

# Turn off lighting
z13ctl off

# Set performance profile
z13ctl profile --set balanced

# Cap battery charge at 80%
z13ctl batterylimit --set 80

# Custom fan curve (8-point, temp:pwm pairs — both fans)
z13ctl fancurve --set "48:2,53:22,57:30,60:43,63:56,65:68,70:89,76:102"

# Set TDP to 50W
z13ctl tdp --set 50

# Undervolt CPU by -20 (Curve Optimizer, requires ryzen_smu)
z13ctl undervolt --set -20
```

## Documentation

Full documentation at **<https://dahui.github.io/z13ctl>**

- [Installation](https://dahui.github.io/z13ctl/installation/)
- [Quick Start](https://dahui.github.io/z13ctl/getting-started/)
- [Commands](https://dahui.github.io/z13ctl/commands/)
- [Daemon](https://dahui.github.io/z13ctl/daemon/)
- [API](https://dahui.github.io/z13ctl/api/)
- [Contributing](https://dahui.github.io/z13ctl/contributing/)

## GUI

For a graphical interface, see [z13gui](https://github.com/dahui/z13gui) — a
touch-friendly GTK4 overlay that controls all z13ctl features via the daemon.

## License

[Apache 2.0](LICENSE)
