# Shared setup for pass-meta tests.
#
# setup_file (once per .bats file): an isolated GNUPGHOME with two keys.
# setup      (before each test):    a fresh password store with the
#                                   extensions installed and one entry.

REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"

common_setup_file() {
  export GNUPGHOME="$BATS_FILE_TMPDIR/gnupg"
  mkdir -m 700 "$GNUPGHOME"
  gpg --batch --quiet --passphrase '' --quick-gen-key test@example.com ed25519 cert,sign never 2>/dev/null
  gpg --batch --quiet --passphrase '' --quick-add-key "$(key_fpr test@example.com)" cv25519 encr never 2>/dev/null
  gpg --batch --quiet --passphrase '' --quick-gen-key other@example.com ed25519 cert,sign never 2>/dev/null
  gpg --batch --quiet --passphrase '' --quick-add-key "$(key_fpr other@example.com)" cv25519 encr never 2>/dev/null
}

common_teardown_file() {
  gpgconf --kill gpg-agent 2>/dev/null || true
}

common_setup() {
  load "$REPO_ROOT/tests/test_helper/bats-support/load"
  load "$REPO_ROOT/tests/test_helper/bats-assert/load"

  export PASSWORD_STORE_DIR="$BATS_TEST_TMPDIR/store"
  export PASSWORD_STORE_ENABLE_EXTENSIONS=true
  unset PASSWORD_STORE_META_START_DELIMITER PASSWORD_STORE_META_END_DELIMITER \
        PASSWORD_STORE_ATTACHMENTS_DIR PASSWORD_STORE_TOTP_KEY_IDENTIFIER

  # Folder for fake commands (xdg-open, xclip, ...) that shadow the real ones.
  export STUB_BIN="$BATS_TEST_TMPDIR/bin"
  mkdir -p "$STUB_BIN"
  export PATH="$STUB_BIN:$PATH"
  # The extensions must not depend on yq/jq any more.
  stub yq 'echo "yq must not be called" >&2; exit 99'
  stub jq 'echo "jq must not be called" >&2; exit 99'

  pass init test@example.com >/dev/null
  make -s -C "$REPO_ROOT" install EXTENSIONS_DIR="$PASSWORD_STORE_DIR/.extensions" >/dev/null

  pass insert -m Test/Service <<< "mypassword" >/dev/null
}

key_fpr() {
  gpg --batch --with-colons --list-keys "$1" | awk -F: '/^fpr/ { print $10; exit }'
}

# Print the long key ids an encrypted file is addressed to.
recipients_of() {
  gpg --batch --list-packets --pinentry-mode cancel "$1" 2>/dev/null \
    | awk '/^:pubkey enc packet:/ { print $NF }'
}

# stub NAME BODY: create a fake executable that wins over the real one.
stub() {
  printf '#!/bin/bash\n%s\n' "$2" > "$STUB_BIN/$1"
  chmod +x "$STUB_BIN/$1"
}
