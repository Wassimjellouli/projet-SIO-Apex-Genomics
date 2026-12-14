{ pkgs, ... }:

{
  systemd.services.sauvegarde-glpi = {
    description = "Sauvegarde des volumes Docker de GLPI";

    serviceConfig = {
      Type = "oneshot";
      User = "root";
      RuntimeDirectory = "sauvegarde-glpi";
      RuntimeDirectoryMode = "0700";
    };

    path = with pkgs; [
      docker
      coreutils
      gzip
      util-linux
    ];

    script = ''
      set -euo pipefail

      BACKUP_MOUNT="/mnt/sauvegarde"
      BACKUP_DIR="$BACKUP_MOUNT/glpi"

      GLPI_VOLUME="docker_haproxy_glpi_data"
      DB_VOLUME="docker_haproxy_db_data"

      GLPI_1="GLPI-S-LW-01"
      GLPI_2="GLPI-S-LW-02"
      DB_CONTAINER="docker_haproxy-db-1"

      exec 9>/run/sauvegarde-glpi/lock
      flock -n 9 || exit 0

      if ! mountpoint -q "$BACKUP_MOUNT"; then
        echo "ERREUR : $BACKUP_MOUNT n'est pas monté ; sauvegarde annulée." >&2
        exit 1
      fi

      mkdir -p "$BACKUP_DIR"

      ARCHIVE="$BACKUP_DIR/glpi-$(date +%F-%H%M%S).tar.gz"

      # Relance les conteneurs à la fin, même en cas d'erreur.
      trap 'docker start "$DB_CONTAINER" "$GLPI_1" "$GLPI_2" >/dev/null 2>&1 || true' EXIT

      docker stop "$GLPI_1" "$GLPI_2" "$DB_CONTAINER"

      docker run --rm \
        -v "$GLPI_VOLUME:/data/glpi:ro" \
        -v "$DB_VOLUME:/data/db:ro" \
        -v "$BACKUP_DIR:/backup" \
        alpine \
        sh -c 'tar czf "/backup/$1" -C /data glpi db' \
        sh "$(basename "$ARCHIVE")"

      gzip -t "$ARCHIVE"
      echo "Sauvegarde créée et vérifiée : $ARCHIVE"
    '';
  };

  systemd.timers.sauvegarde-glpi = {
    description = "Sauvegarde quotidienne de GLPI";
    wantedBy = [ "timers.target" ];

    timerConfig = {
      OnCalendar = "daily";
      Persistent = true;
      RandomizedDelaySec = "5m";
    };
  };
}
