## System Modules
> reusable NixOS modules
> should only be used if its necessary (system level, root access)

### Structure
> split by layer first (base vs desktop), then by concern within the layer
```
modules/
├── base/              # universal: applies to every host
│   ├── user-group.nix # users, default shell (zsh)
│   ├── ssh.nix        # hardened openssh (key only, no root), host key doubles as sops identity, pins every host key as known
│   ├── nix.nix        # nix.settings, gc, allowUnfree
│   ├── i18n.nix       # timezone, locale
│   ├── packages.nix   # root-level system packages
│   ├── storage.nix    # drive management (smartctl, parted, ddrescue, ...)
│   └── networking/
│       └── firewall.nix # on by default, hosts opt out
├── dev/               # a development machine, imported by desktop, laptop and wsl, not the server
│   ├── docker.nix     # docker, started on first use, the user in its group
│   └── nix-ld.nix     # runs downloaded binaries (uv pythons, native node modules) that expect a normal linux
├── desktop/           # shared graphical config, nothing host-specific
│   ├── fonts.nix
│   ├── peripherals.nix # audio (pipewire), printing (CUPS), bluetooth
│   ├── power.nix      # upower + power-profiles-daemon, both back a noctalia widget
│   ├── graphics.nix   # hardware.graphics only, the driver lives in the host
│   ├── hyprland.nix
│   └── networking/
│       └── networkmanager.nix
├── server/            # headless-server-only
    ├── backup.nix     # restic, service state plus the papra documents and the immich library, nightly to the my book and to a hetzner storage box
    ├── containers.nix # podman + oci-containers, one entry per service (storage: hosts/README.md)
    ├── dashboard.nix  # homepage, links to every service, host resources and the backup status backup.nix writes
    ├── failures.nix   # OnFailure on every service unit, a crash is posted through ntfy.nix
    ├── immich.nix     # photos, the nixos module rather than a container: postgres and redis come wired up
    ├── meal-plan.nix  # headless claude runs the meal-plan skill: the plan on fridays, the list on saturdays, summary via ntfy
    ├── ntfy.nix       # push alerts to the phone, `ntfy-send` for anything on the box
    ├── proxy.nix      # caddy + acme wildcard cert, tls in front of every service (dns: hosts/README.md)
    ├── scanner.nix    # chrooted sftp user for the brother, writes straight into papra's ingestion folder
    ├── smartd.nix     # watches the two usb disks, self-tests on saturdays, alerts through ntfy.nix
    ├── sops.nix       # points sops-nix at secrets/server.yaml
    └── wireguard.nix  # wireguard hub, clients live in hosts/<host>/wireguard.nix
└── wsl/               # nixos as a wsl distribution on the work laptop
    └── default.nix    # wsl.enable, the clipboard bridge, windows path off
```

Each layer's `default.nix` imports its children, so hosts only need to pull in the layers they want:
```nix
imports = [
  ../../modules/base
  ../../modules/desktop
];
```

### When to put something here vs `home/`
- here: kernel, drivers, services, system packages root needs (e.g. nvidia, hyprland's system bits)
- `home/`: tools and dotfiles for your user (e.g. nvim, zsh, kitty)
- rule of thumb: smaller system surface = more secure, more portable

### When to put something in `base/` vs `desktop/`
- `base/`: would apply to a server, laptop, or wsl box too (users, locale, nix daemon, firewall, sshd)
- `desktop/`: any graphical machine, workstation or laptop (compositor, audio, font rendering, bluetooth)
- `dev/`: what writing code needs at system level, docker and the loader shim - not on the server, whose podman already answers to `docker`
- `server/`: only makes sense on a headless machine (wireguard hub, containers, smartd, backups)
- `wsl/`: nixos inside windows, the host imports the base files it needs by name and leaves out sshd, storage and the firewall - it is cut off from the fleet on purpose
- a host that is not a full member of the fleet, like `wsl`, picks base files by name instead of importing the layer
