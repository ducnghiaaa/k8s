#!/usr/bin/env bash
# Take an etcd snapshot, verify it, copy it off the node, keep the newest $KEEP.
set -euo pipefail
umask 077

DIR=/var/backups/etcd
REMOTE=etcdbackup@192.168.1.238
KEEP=24
PKI=/etc/kubernetes/pki/etcd
NAME="etcd-$(date +%F-%H%M%S).db"
SSH_OPTS=(-i /root/.ssh/etcd-backup -o BatchMode=yes -o ConnectTimeout=10)

install -d -m 700 "$DIR"
etcdctl --endpoints=https://127.0.0.1:2379 \
  --cacert="$PKI/ca.crt" \
  --cert="$PKI/healthcheck-client.crt" \
  --key="$PKI/healthcheck-client.key" \
  snapshot save "$DIR/$NAME"
etcdutl snapshot status "$DIR/$NAME" -w table

# Upload under a temporary name so a partial file never looks like a backup.
scp "${SSH_OPTS[@]}" "$DIR/$NAME" "$REMOTE:snapshots/$NAME.part"
ssh "${SSH_OPTS[@]}" "$REMOTE" "mv snapshots/$NAME.part snapshots/$NAME"

# Timestamped names sort chronologically; manual-* files are left alone.
PRUNE="sort -r | tail -n +$((KEEP + 1)) | xargs -r rm -f --"
ls -1 "$DIR"/etcd-*.db | eval "$PRUNE"
ssh "${SSH_OPTS[@]}" "$REMOTE" "ls -1 snapshots/etcd-*.db | $PRUNE"
