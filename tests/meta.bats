#!/usr/bin/env bats

load test_helper/common

setup_file()    { common_setup_file; }
teardown_file() { common_teardown_file; }
setup()         { common_setup; }

@test "append then read a key" {
  run pass append Test/Service username myuser
  assert_success

  run pass meta Test/Service username
  assert_success
  assert_output "myuser"
}

@test "otp key prints a 6-digit TOTP code" {
  pass append Test/Service otp JBSWY3DPEHPK3PXP

  run pass meta Test/Service otp
  assert_success
  assert_output --regexp '^[0-9]{6}$'
}

@test "file attachment is encrypted and opened" {
  echo "secret data" > "$BATS_TEST_TMPDIR/cert.txt"
  stub uname 'echo Linux'
  # shellcheck disable=SC2016 # $1 belongs to the stub, not to this shell
  stub xdg-open 'cat "$1"'

  run pass append Test/Service mycert "$BATS_TEST_TMPDIR/cert.txt" <<< "y"
  assert_success

  run pass meta Test/Service mycert <<< ""
  assert_success
  assert_output --partial "secret data"
}

@test "values with spaces and quotes round-trip" {
  run pass append Test/Service note 'hello "world" it'"'"'s me'
  assert_success

  run pass meta Test/Service note
  assert_output 'hello "world" it'"'"'s me'
}

@test "values that look like expressions are stored literally" {
  pass append Test/Service username myuser
  run pass append Test/Service note 'x" | .username="pwned'
  assert_success

  run pass meta Test/Service username
  assert_output "myuser"
  run pass meta Test/Service note
  assert_output 'x" | .username="pwned'
}

@test "keys with dashes work" {
  run pass append Test/Service api-key abc123
  assert_success

  run pass meta Test/Service api-key
  assert_success
  assert_output "abc123"
}

@test "keys may contain dots" {
  pass append Test/Service db.user admin
  pass append Test/Service db.host localhost

  run pass meta Test/Service db.user
  assert_output "admin"
  run pass meta Test/Service db.host
  assert_output "localhost"
}

@test "backslashes in the password and values are preserved" {
  pass insert -m Test/Backslash <<< 'p\tw\nrd' >/dev/null

  run pass append Test/Backslash path 'C:\new\temp'
  assert_success

  run pass meta Test/Backslash path
  assert_output 'C:\new\temp'
  run pass show Test/Backslash
  assert_line --index 0 'p\tw\nrd'
}

@test "meta on an entry without metadata fails" {
  run pass meta Test/Service username
  assert_failure
  assert_output --partial "username is not in the password file"
}

@test "meta reports decryption failures" {
  echo "not a gpg file" > "$PASSWORD_STORE_DIR/Test/Service.gpg"

  run pass meta Test/Service username
  assert_failure
  assert_output --partial "Decryption failed"
}

@test "meta without a key prints usage" {
  run pass meta Test/Service
  assert_success
  assert_output --partial "Usage:"
}

@test "meta on a missing entry fails" {
  run pass meta Nope/Missing username
  assert_failure
  assert_output --partial "Nope/Missing is not in the password store"
}

@test "meta rejects sneaky paths" {
  run pass meta ../outside username
  assert_failure
  assert_output --partial "sneaky path"
}

@test "meta --clip copies the value instead of printing it" {
  unset WAYLAND_DISPLAY
  export DISPLAY=":pass-meta-test" PASSWORD_STORE_CLIP_TIME=0
  clip_log="$BATS_TEST_TMPDIR/clipboard"
  stub xclip "[[ \$1 == -o ]] && exit 0; { cat; echo; } >> '$clip_log'"
  pass append Test/Service username myuser

  run pass meta --clip Test/Service username
  assert_success
  assert_output --partial "Copied username to clipboard"
  refute_output --partial "myuser"
  run head -1 "$clip_log"
  assert_output "myuser"
}

@test "custom TOTP key identifier" {
  export PASSWORD_STORE_TOTP_KEY_IDENTIFIER=totp
  pass append Test/Service totp JBSWY3DPEHPK3PXP
  pass append Test/Service otp plain-value

  run pass meta Test/Service totp
  assert_output --regexp '^[0-9]{6}$'
  run pass meta Test/Service otp
  assert_output "plain-value"
}

@test "metadata is stored as plain key: value lines" {
  pass append Test/Service email email@example.com
  pass append Test/Service test 1

  run pass show Test/Service
  assert_output "$(printf '%s\n' mypassword ⊥ 'email: email@example.com' 'test: 1' ⊤)"
}

@test "hand-written key: value lines are read" {
  pass insert -m Test/Hand <<< $'pw\n⊥\n# a comment\nuser:bob\n  url :  https://example.com/a:b  \n⊤' >/dev/null

  run pass meta Test/Hand user
  assert_output "bob"
  run pass meta Test/Hand url
  assert_output "https://example.com/a:b  "
}

@test "quotes in values are kept literally" {
  pass insert -m Test/Quotes <<< $'pw\n⊥\nname: "quoted"\n⊤' >/dev/null

  run pass meta Test/Quotes name
  assert_output '"quoted"'
}
