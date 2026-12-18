{ config
, lib
, pkgs
, ...
}:
let
  # the my book, its own usb bridge so one failing enclosure leaves the other filesystem up
  backupMount = "/mnt/backup";
  localRepo = "${backupMount}/restic";

  # ext4 has no snapshots, a torn sqlite page costs the whole history, seconds of downtime cost nothing
  # moves together with paths below
  # immich and its postgres go down together, systemd orders the stop and the start by their dependencies
  stopUnits = [ "podman-actual" "podman-mealie" "podman-papra" "immich-server" "immich-machine-learning" "postgresql" ];

  # the same path containers.nix binds into the container, scanned paper is the one bulk that cannot be rescanned
  papraDocuments = "/mnt/data/media/papra/documents";
  # the same path immich.nix hands to the module, originals and nothing else recreates them
  immichLibrary = "/mnt/data/media/immich";

  systemctl = "${config.systemd.package}/bin/systemctl";
  restic = lib.getExe config.services.restic.backups.offsite.package;

  # one password for both repositories, the recovery key decrypts secrets/server.yaml, so no second copy anywhere
  passwordFile = config.sops.secrets."restic-password".path;

  # the hetzner storage box, sftp on port 23, logs in with the server's host key
  storageBox = "u737234@u737234.your-storagebox.de";
  offsiteOptions = [ "sftp.command='ssh ${storageBox} -p 23 -i /etc/ssh/ssh_host_ed25519_key -s sftp'" ];

  # sized by time-to-notice: a broken database shows on the next open, a missing document a year later
  # a snapshot only costs the blobs no newer one shares, so the long tail is cheap
  pruneOpts = [
    "--keep-daily 7"
    "--keep-weekly 4"
    "--keep-monthly 12"
    "--keep-yearly 3"
  ];

  # one json per job, read by the dashboard (modules/server/dashboard.nix) through caddy (modules/server/proxy.nix)
  statusDir = "/var/lib/backup-status";
  # ExecStopPost runs after success and failure alike, systemd hands it $SERVICE_RESULT and $EXIT_STATUS
  # a unit held back by RequiresMountsFor never runs, so nothing is written and the file just ages
  # temp file + mv, the dashboard never reads a half-written file
  writeStatus = job: pkgs.writeShellScript "backup-status-${job}" ''
    tmp=$(${pkgs.coreutils}/bin/mktemp ${statusDir}/.${job}.XXXXXX)
    printf '{"result":"%s","exit":"%s","finished":"%s"}\n' \
      "$SERVICE_RESULT" "$EXIT_STATUS" "$(${pkgs.coreutils}/bin/date -Is)" > "$tmp"
    ${pkgs.coreutils}/bin/chmod 0644 "$tmp"
    ${pkgs.coreutils}/bin/mv "$tmp" ${statusDir}/${job}.json
  '';
in
{
  sops.secrets."restic-password" = { };

  # the box's host key, from `ssh-keyscan -p 23`
  programs.ssh.knownHosts.storage-box = {
    hostNames = [ "[u737234.your-storagebox.de]:23" ];
    publicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIICf9svRenC/PLKIL9nk6K/pxQgoiFC41wTNvoIncOxs";
  };

  services.restic.backups = {
    # the my book, copy 2, the only job that reads the live files
    local = {
      inherit passwordFile pruneOpts;
      repository = localRepo;

      # service state, plus the two bulk dirs - the ingestion dir stays out, papra deletes from it once consumed
      # postgres is its stopped data dir, which restores onto the same major version only
      paths = [
        "/var/lib/actual"
        "/var/lib/mealie"
        "/var/lib/papra"
        papraDocuments
        "/var/lib/postgresql"
        immichLibrary
      ];

      # first run creates the repository, every later one finds it
      initialize = true;

      # preStart, units are down before restic reads a page
      backupPrepareCommand = "${systemctl} stop ${lib.concatStringsSep " " stopUnits}";
      # postStop, runs even when the backup fails - the smartd restart pins its daily check to this moment,
      # the one time the my book is awake (modules/server/smartd.nix)
      backupCleanupCommand = "${systemctl} start ${lib.concatStringsSep " " stopUnits}; ${systemctl} restart smartd";

      timerConfig = {
        OnCalendar = "03:00";
        # a box that was off at 03:00 catches up on the next boot
        Persistent = true;
      };

      # reads a random tenth of the blobs back after the prune, rot shows in the journal, not at the restore
      checkOpts = [ "--read-data-subset=10%" ];
    };

    # the hetzner storage box, copy 3
    # fed from the local repository, not from the live files, so the services stop once a night and not twice
    offsite = {
      inherit passwordFile pruneOpts;
      repository = "sftp:${storageBox}:restic";
      extraOptions = offsiteOptions;

      # no paths, so the module emits no backup command - the copy in preStart below is the transfer
      paths = [ ];
      initialize = true;

      # the local job triggers this one on success, a timer would race the local run on a late boot
      timerConfig = null;

      # 2% of the data read back each night
      checkOpts = [ "--read-data-subset=2%" ];
    };
  };

  systemd.services = {
    # both nofail: without the target restic inits a fresh repository into the bare mountpoint and reports success,
    # without a source it snapshots an empty bulk dir that retention then turns into the only copy
    restic-backups-local = {
      unitConfig.RequiresMountsFor = [ backupMount papraDocuments immichLibrary ];
      # chains the offsite copy to a finished local run, a failed one leaves the box as it was
      unitConfig.OnSuccess = [ "restic-backups-offsite.service" ];
      # appends to the module's own postStop, unit options merge by concatenation
      serviceConfig.ExecStopPost = [ (writeStatus "local") ];
    };

    restic-backups-offsite = {
      # the source repository lives on the nofail mount
      unitConfig.RequiresMountsFor = [ backupMount ];
      # copies every snapshot the box does not have yet
      preStart = lib.mkAfter ''
        ${restic}${lib.concatMapStrings (o: " -o ${o}") offsiteOptions} unlock
        ${restic}${lib.concatMapStrings (o: " -o ${o}") offsiteOptions} copy --from-repo ${localRepo} --from-password-file ${passwordFile}
      '';
      serviceConfig.ExecStopPost = [ (writeStatus "offsite") ];
    };
  };

  # world-readable, caddy serves it and the files hold nothing but a result and a timestamp
  systemd.tmpfiles.rules = [ "d ${statusDir} 0755 root root -" ];
}
